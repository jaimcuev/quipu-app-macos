import Foundation

struct MockTranscriptionService: TranscriptionService {
    func transcribe(microphoneURL: URL?, systemAudioURL: URL?, duration: TimeInterval) async throws -> MeetingTranscript {
        try await Task.sleep(for: .milliseconds(500))
        let end = max(5, duration)
        return MeetingTranscript(
            segments: [
                TranscriptSegment(
                    startTime: 0,
                    endTime: end,
                    speaker: "Tú",
                    text: "Transcripción simulada. Configura whisper.cpp para obtener el contenido real de esta reunión."
                )
            ],
            engine: "Mock local"
        )
    }
}

struct PassthroughDiarizationService: SpeakerDiarizationService {
    func diarize(_ transcript: MeetingTranscript, systemAudioURL: URL?) async throws -> DiarizationResult {
        DiarizationResult(
            transcript: transcript,
            status: .unavailable,
            detail: "No se configuró un motor de identificación de hablantes.",
            detectedSpeakerCount: nil
        )
    }
}

struct LocalWhisperTranscriptionService: TranscriptionService {
    enum LocalWhisperError: LocalizedError {
        case missingExecutable
        case missingModel
        case incompleteModel
        case noAudio
        case conversionFailed(String)
        case processFailed(String)
        case invalidOutput

        var errorDescription: String? {
            switch self {
            case .missingExecutable:
                "No se encontró whisper-cli. Instala whisper.cpp con Homebrew o configura su ubicación."
            case .missingModel:
                "No se encontró un modelo Whisper local en Application Support/Quipu/Models."
            case .incompleteModel:
                "El modelo Whisper todavía está incompleto. Espera a que termine la descarga."
            case .noAudio:
                "La sesión no contiene audio válido para transcribir."
            case .conversionFailed(let detail):
                "No se pudo preparar el audio para Whisper: \(detail)"
            case .processFailed(let detail):
                "whisper.cpp terminó con error: \(detail)"
            case .invalidOutput:
                "whisper.cpp no devolvió una transcripción JSON válida."
            }
        }
    }

    private struct WhisperOutput: Decodable {
        let transcription: [WhisperSegment]
    }

    private struct WhisperSegment: Decodable {
        struct Timestamps: Decodable {
            let from: String
            let to: String
        }
        let timestamps: Timestamps
        let text: String
    }

    /// Generous ceiling per audio source: whisper.cpp runs offline and its duration scales with
    /// meeting length, so this only guards against a genuinely hung/stuck process, not slow ones.
    private static let transcriptionTimeout: TimeInterval = 1_800

    private let preparation = AudioPreparationService()

    func transcribe(microphoneURL: URL?, systemAudioURL: URL?, duration: TimeInterval) async throws -> MeetingTranscript {
        try await runCancellable { token in
            try transcribeLocally(microphoneURL: microphoneURL, systemAudioURL: systemAudioURL, cancellationToken: token)
        }
    }

    private func transcribeLocally(microphoneURL: URL?, systemAudioURL: URL?, cancellationToken: ProcessCancellationToken) throws -> MeetingTranscript {
        guard let executableURL = RuntimeDiagnosticsService.whisperExecutableURL() else {
            throw LocalWhisperError.missingExecutable
        }
        guard let modelURL = RuntimeDiagnosticsService.whisperModelURL() else {
            throw LocalWhisperError.missingModel
        }
        let size = ((try? FileManager.default.attributesOfItem(atPath: modelURL.path)[.size]) as? NSNumber)?.int64Value ?? 0
        guard size > 100_000_000 else { throw LocalWhisperError.incompleteModel }
        let vadModelURL = RuntimeDiagnosticsService.whisperVADModelURL()

        let sources: [(URL?, String, String)] = [
            (microphoneURL, "Tú", "microphone"),
            (systemAudioURL, "Hablante 1", "system")
        ]
        var allSegments: [TranscriptSegment] = []
        var errors: [String] = []
        var processedSources = 0

        for (sourceURL, speaker, sourceName) in sources {
            guard let sourceURL, FileManager.default.fileExists(atPath: sourceURL.path) else { continue }
            do {
                let segments = try transcribeSource(
                    sourceURL,
                    speaker: speaker,
                    sourceName: sourceName,
                    executableURL: executableURL,
                    modelURL: modelURL,
                    vadModelURL: vadModelURL,
                    cancellationToken: cancellationToken
                )
                allSegments += segments
                processedSources += 1
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                errors.append(error.localizedDescription)
            }
        }

        guard processedSources > 0 else {
            if let first = errors.first { throw LocalWhisperError.processFailed(first) }
            throw LocalWhisperError.noAudio
        }
        return MeetingTranscript(
            segments: allSegments.sorted { lhs, rhs in
                if lhs.startTime == rhs.startTime { return lhs.speaker < rhs.speaker }
                return lhs.startTime < rhs.startTime
            },
            engine: "whisper.cpp · local"
        )
    }

    private func transcribeSource(
        _ sourceURL: URL,
        speaker: String,
        sourceName: String,
        executableURL: URL,
        modelURL: URL,
        vadModelURL: URL?,
        cancellationToken: ProcessCancellationToken
    ) throws -> [TranscriptSegment] {
        let folder = sourceURL.deletingLastPathComponent()
        let inputURL = folder.appendingPathComponent("whisper-\(sourceName)-input.wav")
        let outputBase = folder.appendingPathComponent("whisper-\(sourceName)-output")
        let jsonURL = outputBase.appendingPathExtension("json")
        let logURL = folder.appendingPathComponent("whisper-\(sourceName).log")
        defer {
            try? FileManager.default.removeItem(at: inputURL)
            try? FileManager.default.removeItem(at: jsonURL)
            try? FileManager.default.removeItem(at: logURL)
        }

        do {
            try preparation.prepare(inputURL: sourceURL, outputURL: inputURL)
        } catch {
            throw LocalWhisperError.conversionFailed(error.localizedDescription)
        }

        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        let logHandle = try FileHandle(forWritingTo: logURL)
        defer { try? logHandle.close() }

        let process = Process()
        process.executableURL = executableURL
        process.arguments = Self.arguments(
            modelURL: modelURL,
            inputURL: inputURL,
            outputBase: outputBase,
            vadModelURL: vadModelURL
        )
        process.standardOutput = logHandle
        process.standardError = logHandle
        try process.run()
        cancellationToken.register(process)
        try process.waitUntilExit(timeout: Self.transcriptionTimeout)
        if cancellationToken.wasCancelled { throw CancellationError() }

        guard process.terminationStatus == 0 else {
            try? logHandle.synchronize()
            let message = (try? String(contentsOf: logURL, encoding: .utf8)) ?? "código \(process.terminationStatus)"
            throw LocalWhisperError.processFailed(String(message.suffix(2_000)))
        }
        guard let data = try? Data(contentsOf: jsonURL),
              let output = try? JSONDecoder().decode(WhisperOutput.self, from: data) else {
            throw LocalWhisperError.invalidOutput
        }
        return output.transcription.compactMap { segment in
            let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return TranscriptSegment(
                startTime: Self.seconds(from: segment.timestamps.from),
                endTime: Self.seconds(from: segment.timestamps.to),
                speaker: speaker,
                text: text
            )
        }
    }

    static func arguments(modelURL: URL, inputURL: URL, outputBase: URL, vadModelURL: URL?) -> [String] {
        var arguments = [
            "-m", modelURL.path,
            "-f", inputURL.path,
            "-l", "es",
            "-oj",
            "-of", outputBase.path,
            "-np",
            "-t", String(max(2, ProcessInfo.processInfo.activeProcessorCount - 2))
        ]
        // whisper.cpp maps VAD-trimmed timestamps back onto the original timeline, so segment
        // times stay aligned with the recording and with the other source.
        if let vadModelURL {
            arguments += ["--vad", "-vm", vadModelURL.path]
        }
        return arguments
    }

    private static func seconds(from timestamp: String) -> TimeInterval {
        let normalized = timestamp.replacingOccurrences(of: ",", with: ".")
        let parts = normalized.split(separator: ":").compactMap { Double($0) }
        guard parts.count == 3 else { return 0 }
        return parts[0] * 3_600 + parts[1] * 60 + parts[2]
    }
}

struct CodexCLIMeetingAnalysisService: MeetingAnalysisService {
    enum CodexError: LocalizedError {
        case missingExecutable
        case unavailable(String)
        case invalidResponse

        var errorDescription: String? {
            switch self {
            case .missingExecutable:
                "No se encontró Codex CLI."
            case .unavailable(let detail):
                "Codex CLI no pudo generar el reporte: \(detail)"
            case .invalidResponse:
                "Codex CLI devolvió un reporte con formato no válido."
            }
        }
    }

    static let model = "gpt-5.6-luna"
    static let reasoningEffort = "low"
    static let analysisTimeout: TimeInterval = 600

    func analyze(
        session: MeetingSession,
        transcript: MeetingTranscript,
        template: ReportTemplate
    ) async throws -> MeetingReport {
        try await runCancellable { token in
            try analyzeSynchronously(session: session, transcript: transcript, template: template, cancellationToken: token)
        }
    }

    private func analyzeSynchronously(
        session: MeetingSession,
        transcript: MeetingTranscript,
        template: ReportTemplate,
        cancellationToken: ProcessCancellationToken
    ) throws -> MeetingReport {
        guard let executableURL = RuntimeDiagnosticsService.codexExecutableURL() else {
            throw CodexError.missingExecutable
        }

        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("Quipu-Codex-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let schemaURL = folder.appendingPathComponent("report-schema.json")
        let outputURL = folder.appendingPathComponent("report.json")
        let logURL = folder.appendingPathComponent("codex.log")
        try Self.schemaData(for: template.sections).write(to: schemaURL, options: .atomic)
        FileManager.default.createFile(atPath: logURL.path, contents: nil)

        let logHandle = try FileHandle(forWritingTo: logURL)
        defer { try? logHandle.close() }
        let input = Pipe()
        let process = Process()
        process.executableURL = executableURL
        process.environment = RuntimeDiagnosticsService.commandEnvironment(for: executableURL)
        process.arguments = [
            "exec",
            "--model", Self.model,
            "--config", "model_reasoning_effort=\"\(Self.reasoningEffort)\"",
            "--sandbox", "read-only",
            "--skip-git-repo-check",
            "--ephemeral",
            "--ignore-user-config",
            "--ignore-rules",
            "--color", "never",
            "--output-schema", schemaURL.path,
            "--output-last-message", outputURL.path,
            "--cd", folder.path,
            "-"
        ]
        process.standardInput = input
        process.standardOutput = logHandle
        process.standardError = logHandle

        do {
            try process.run()
            cancellationToken.register(process)
            input.fileHandleForWriting.write(Data(Self.prompt(session: session, transcript: transcript, template: template).utf8))
            try input.fileHandleForWriting.close()
            try process.waitUntilExit(timeout: Self.analysisTimeout)
        } catch {
            if cancellationToken.wasCancelled { throw CancellationError() }
            throw CodexError.unavailable(error.localizedDescription)
        }
        if cancellationToken.wasCancelled { throw CancellationError() }

        guard process.terminationStatus == 0 else {
            try? logHandle.synchronize()
            let log = (try? String(contentsOf: logURL, encoding: .utf8)) ?? "código \(process.terminationStatus)"
            throw CodexError.unavailable(String(log.suffix(2_000)))
        }
        guard let data = try? Data(contentsOf: outputURL),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CodexError.invalidResponse
        }

        return MeetingReport(
            title: session.title,
            date: session.startedAt,
            duration: session.duration,
            participants: session.participants,
            sections: ReportSectionContent.parse(from: object, specs: template.sections),
            engine: "Codex CLI · \(Self.model) · \(Self.reasoningEffort)"
        )
    }

    private static func prompt(
        session: MeetingSession,
        transcript: MeetingTranscript,
        template: ReportTemplate
    ) -> String {
        """
        \(ReportPromptKit.safetyPreamble)

        Plantilla: \(template.name)
        <instrucciones_plantilla>
        \(template.instructions)
        </instrucciones_plantilla>

        Genera exactamente estas secciones: \(Self.sectionsDescription(template.sections)).

        Título: \(session.title)
        Participantes declarados: \(session.participants.joined(separator: ", "))
        Duración en segundos: \(Int(session.duration))

        <transcripcion>
        \(transcript.plainText)
        </transcripcion>
        """
    }

    static func sectionsDescription(_ sections: [ReportSectionSpec]) -> String {
        ReportPromptKit.sectionsDescription(sections)
    }

    private static func schemaData(for sections: [ReportSectionSpec]) throws -> Data {
        try ReportPromptKit.jsonSchemaData(for: sections, pretty: true)
    }
}

struct BobShellMeetingAnalysisService: MeetingAnalysisService {
    enum BobError: LocalizedError {
        case missingExecutable
        case missingAPIKey
        case unavailable(String)
        case invalidResponse

        var errorDescription: String? {
            switch self {
            case .missingExecutable:
                "No se encontró IBM Bob CLI (bobshell)."
            case .missingAPIKey:
                "Falta configurar la API key de IBM Bob CLI. Agrégala en Preferencias → General."
            case .unavailable(let detail):
                "IBM Bob CLI no pudo generar el reporte: \(detail)"
            case .invalidResponse:
                "IBM Bob CLI devolvió un reporte con formato no válido."
            }
        }
    }

    private struct Envelope: Decodable {
        let lastMessage: String?

        enum CodingKeys: String, CodingKey {
            case lastMessage = "last_message"
        }
    }

    func analyze(
        session: MeetingSession,
        transcript: MeetingTranscript,
        template: ReportTemplate
    ) async throws -> MeetingReport {
        try await runCancellable { token in
            try analyzeSynchronously(session: session, transcript: transcript, template: template, cancellationToken: token)
        }
    }

    private func analyzeSynchronously(
        session: MeetingSession,
        transcript: MeetingTranscript,
        template: ReportTemplate,
        cancellationToken: ProcessCancellationToken
    ) throws -> MeetingReport {
        guard let executableURL = RuntimeDiagnosticsService.bobExecutableURL() else {
            throw BobError.missingExecutable
        }
        guard let apiKey = RuntimeDiagnosticsService.bobAPIKey() else {
            throw BobError.missingAPIKey
        }

        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("Quipu-Bob-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let outputURL = folder.appendingPathComponent("report-envelope.json")
        let logURL = folder.appendingPathComponent("bob.log")
        FileManager.default.createFile(atPath: outputURL.path, contents: nil)
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        let outputHandle = try FileHandle(forWritingTo: outputURL)
        let logHandle = try FileHandle(forWritingTo: logURL)
        defer {
            try? outputHandle.close()
            try? logHandle.close()
        }

        let input = Pipe()
        let process = Process()
        process.executableURL = executableURL
        var environment = RuntimeDiagnosticsService.commandEnvironment(for: executableURL)
        environment["BOB_API_KEY"] = apiKey
        process.environment = environment
        process.currentDirectoryURL = folder
        process.arguments = [
            "run",
            "--format", "json",
            "--disable-mcp",
            "--disable-subagents",
            "--trust",
            "--accept-license"
        ]
        process.standardInput = input
        process.standardOutput = outputHandle
        process.standardError = logHandle

        do {
            try process.run()
            cancellationToken.register(process)
            input.fileHandleForWriting.write(Data(Self.prompt(session: session, transcript: transcript, template: template).utf8))
            try input.fileHandleForWriting.close()
            try process.waitUntilExit(timeout: CodexCLIMeetingAnalysisService.analysisTimeout)
        } catch {
            if cancellationToken.wasCancelled { throw CancellationError() }
            throw BobError.unavailable(error.localizedDescription)
        }
        if cancellationToken.wasCancelled { throw CancellationError() }

        guard process.terminationStatus == 0 else {
            try? logHandle.synchronize()
            let log = (try? String(contentsOf: logURL, encoding: .utf8)) ?? "código \(process.terminationStatus)"
            throw BobError.unavailable(String(log.suffix(2_000)))
        }
        try? outputHandle.synchronize()
        guard let data = try? Data(contentsOf: outputURL),
              let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              let message = envelope.lastMessage,
              let object = Self.extractObject(from: message) else {
            throw BobError.invalidResponse
        }

        return MeetingReport(
            title: session.title,
            date: session.startedAt,
            duration: session.duration,
            participants: session.participants,
            sections: ReportSectionContent.parse(from: object, specs: template.sections),
            engine: "IBM Bob CLI"
        )
    }

    private static func extractObject(from message: String) -> [String: Any]? {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let start = trimmed.firstIndex(of: "{"), let end = trimmed.lastIndex(of: "}") else { return nil }
        let jsonSlice = trimmed[start...end]
        guard let data = jsonSlice.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private static func prompt(
        session: MeetingSession,
        transcript: MeetingTranscript,
        template: ReportTemplate
    ) -> String {
        """
        \(ReportPromptKit.safetyPreamble)

        Responde ÚNICAMENTE con un objeto JSON válido (sin texto adicional, sin bloques de código) con exactamente estas claves:
        \(template.sections.map { "\($0.key) (\($0.kind == .text ? "string" : "string[]"))" }.joined(separator: ", ")).

        Plantilla: \(template.name)
        <instrucciones_plantilla>
        \(template.instructions)
        </instrucciones_plantilla>

        Título: \(session.title)
        Participantes declarados: \(session.participants.joined(separator: ", "))
        Duración en segundos: \(Int(session.duration))

        <transcripcion>
        \(transcript.plainText)
        </transcripcion>
        """
    }
}

struct ClaudeCLIMeetingAnalysisService: MeetingAnalysisService {
    enum ClaudeError: LocalizedError {
        case missingExecutable
        case unavailable(String)
        case invalidResponse

        var errorDescription: String? {
            switch self {
            case .missingExecutable:
                "No se encontró Claude CLI."
            case .unavailable(let detail):
                "Claude CLI no pudo generar el reporte: \(detail)"
            case .invalidResponse:
                "Claude CLI devolvió un reporte con formato no válido."
            }
        }
    }

    static let reasoningEffort = "low"

    func analyze(
        session: MeetingSession,
        transcript: MeetingTranscript,
        template: ReportTemplate
    ) async throws -> MeetingReport {
        try await runCancellable { token in
            try analyzeSynchronously(session: session, transcript: transcript, template: template, cancellationToken: token)
        }
    }

    private func analyzeSynchronously(
        session: MeetingSession,
        transcript: MeetingTranscript,
        template: ReportTemplate,
        cancellationToken: ProcessCancellationToken
    ) throws -> MeetingReport {
        guard let executableURL = RuntimeDiagnosticsService.claudeExecutableURL() else {
            throw ClaudeError.missingExecutable
        }

        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("Quipu-Claude-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let outputURL = folder.appendingPathComponent("report-envelope.json")
        let logURL = folder.appendingPathComponent("claude.log")
        FileManager.default.createFile(atPath: outputURL.path, contents: nil)
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        let outputHandle = try FileHandle(forWritingTo: outputURL)
        let logHandle = try FileHandle(forWritingTo: logURL)
        defer {
            try? outputHandle.close()
            try? logHandle.close()
        }

        let schema = String(decoding: try Self.schemaData(for: template.sections), as: UTF8.self)
        let input = Pipe()
        let process = Process()
        process.executableURL = executableURL
        process.environment = RuntimeDiagnosticsService.commandEnvironment(for: executableURL)
        process.currentDirectoryURL = folder
        process.arguments = [
            "--print",
            "--effort", Self.reasoningEffort,
            "--output-format", "json",
            "--json-schema", schema,
            "--no-session-persistence",
            "--safe-mode",
            "--strict-mcp-config",
            "--mcp-config", "{}",
            "--tools", "",
            "--permission-mode", "dontAsk",
            "--permission-prompts", "none"
        ]
        process.standardInput = input
        process.standardOutput = outputHandle
        process.standardError = logHandle

        do {
            try process.run()
            cancellationToken.register(process)
            input.fileHandleForWriting.write(Data(Self.prompt(session: session, transcript: transcript, template: template).utf8))
            try input.fileHandleForWriting.close()
            try process.waitUntilExit(timeout: CodexCLIMeetingAnalysisService.analysisTimeout)
        } catch {
            if cancellationToken.wasCancelled { throw CancellationError() }
            throw ClaudeError.unavailable(error.localizedDescription)
        }
        if cancellationToken.wasCancelled { throw CancellationError() }

        guard process.terminationStatus == 0 else {
            try? logHandle.synchronize()
            let log = (try? String(contentsOf: logURL, encoding: .utf8)) ?? "código \(process.terminationStatus)"
            throw ClaudeError.unavailable(String(log.suffix(2_000)))
        }
        try? outputHandle.synchronize()
        guard let data = try? Data(contentsOf: outputURL) else { throw ClaudeError.invalidResponse }

        let object: [String: Any]?
        if let envelope = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           envelope["is_error"] as? Bool != true {
            if let structured = envelope["structured_output"] as? [String: Any] {
                object = structured
            } else if let result = envelope["result"] as? String,
                      let resultData = result.data(using: .utf8) {
                object = try? JSONSerialization.jsonObject(with: resultData) as? [String: Any]
            } else {
                object = nil
            }
        } else {
            object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        }
        guard let object else { throw ClaudeError.invalidResponse }

        return MeetingReport(
            title: session.title,
            date: session.startedAt,
            duration: session.duration,
            participants: session.participants,
            sections: ReportSectionContent.parse(from: object, specs: template.sections),
            engine: "Claude CLI · esfuerzo \(Self.reasoningEffort)"
        )
    }

    private static func prompt(
        session: MeetingSession,
        transcript: MeetingTranscript,
        template: ReportTemplate
    ) -> String {
        """
        \(ReportPromptKit.safetyPreamble)

        Plantilla: \(template.name)
        <instrucciones_plantilla>
        \(template.instructions)
        </instrucciones_plantilla>

        Genera exactamente estas secciones: \(ReportPromptKit.sectionsDescription(template.sections)).

        Título: \(session.title)
        Participantes declarados: \(session.participants.joined(separator: ", "))
        Duración en segundos: \(Int(session.duration))

        <transcripcion>
        \(transcript.plainText)
        </transcripcion>
        """
    }

    private static func schemaData(for sections: [ReportSectionSpec]) throws -> Data {
        try ReportPromptKit.jsonSchemaData(for: sections)
    }
}
