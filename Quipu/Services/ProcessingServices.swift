import AVFoundation
import Accelerate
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
                    speaker: TranscriptSpeaker.microphone,
                    text: String(localized: "Simulated transcription. Configure whisper.cpp to get this meeting's real content.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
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
            detail: String(localized: "No speaker identification engine is configured.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
            detectedSpeakerCount: nil
        )
    }
}

struct LocalWhisperTranscriptionService: TranscriptionService {
    var language: TranscriptionLanguage = .english
    var executableURL: URL?
    var modelURL: URL?
    var terms: [String] = TermDictionaryStore().seededKeyterms(live: false)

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
                String(localized: "No se encontró whisper-cli. Instala whisper.cpp con Homebrew o configura su ubicación.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .missingModel:
                String(localized: "No se encontró un modelo Whisper local en Application Support/Quipu/Models.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .incompleteModel:
                String(localized: "El modelo Whisper todavía está incompleto. Espera a que termine la descarga.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .noAudio:
                String(localized: "La sesión no contiene audio válido para transcribir.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .conversionFailed(let detail):
                String(localized: "No se pudo preparar el audio para Whisper: \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .processFailed(let detail):
                String(localized: "whisper.cpp terminó con error: \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .invalidOutput:
                String(localized: "whisper.cpp no devolvió una transcripción JSON válida.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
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
        guard let executableURL = executableURL ?? RuntimeDiagnosticsService.whisperExecutableURL() else {
            throw LocalWhisperError.missingExecutable
        }
        guard let modelURL = modelURL ?? RuntimeDiagnosticsService.whisperModelURL() else {
            throw LocalWhisperError.missingModel
        }
        let size = ((try? FileManager.default.attributesOfItem(atPath: modelURL.path)[.size]) as? NSNumber)?.int64Value ?? 0
        guard size > 100_000_000 else { throw LocalWhisperError.incompleteModel }

        let sources: [(URL?, String, String)] = [
            (microphoneURL, TranscriptSpeaker.microphone, "microphone"),
            (systemAudioURL, TranscriptSpeaker.generic(1), "system")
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
            try LocalProcessSecurity.restrictExistingFile(at: inputURL)
        } catch {
            throw LocalWhisperError.conversionFailed(error.localizedDescription)
        }

        try LocalProcessSecurity.createPrivateFile(at: logURL)
        let logHandle = try FileHandle(forWritingTo: logURL)
        defer { try? logHandle.close() }

        let process = Process()
        process.executableURL = executableURL
        process.environment = RuntimeDiagnosticsService.commandEnvironment(for: executableURL)
        process.arguments = Self.cliArguments(
            modelPath: modelURL.path,
            inputPath: inputURL.path,
            language: language.code ?? "auto",
            outputBase: outputBase.path,
            threads: String(max(2, ProcessInfo.processInfo.activeProcessorCount - 2)),
            prompt: TermDictionaryStore().whisperPrompt(terms: terms)
        )
        process.standardOutput = logHandle
        process.standardError = logHandle
        try process.run()
        cancellationToken.register(process)
        try process.waitUntilExit(timeout: Self.transcriptionTimeout)
        if cancellationToken.wasCancelled { throw CancellationError() }

        guard process.terminationStatus == 0 else {
            try? logHandle.synchronize()
            let message = (try? String(contentsOf: logURL, encoding: .utf8)) ?? String(localized: "exit status \(process.terminationStatus)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            throw LocalWhisperError.processFailed(LocalProcessSecurity.redactSecrets(in: String(message.suffix(2_000))))
        }
        guard let data = try? Data(contentsOf: jsonURL),
              let output = try? JSONDecoder().decode(WhisperOutput.self, from: data) else {
            throw LocalWhisperError.invalidOutput
        }
        let audio = try? AVAudioFile(forReading: inputURL)
        return output.transcription.compactMap { segment in
            let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, !Self.isNonSpeechAnnotation(text) else { return nil }
            let startTime = Self.seconds(from: segment.timestamps.from)
            let endTime = Self.seconds(from: segment.timestamps.to)
            if let audio, Self.isSilent(audio, from: startTime, to: endTime) { return nil }
            return TranscriptSegment(startTime: startTime, endTime: endTime, speaker: speaker, text: text)
        }
    }

    /// -55 dBFS. Measured on real recordings: silence sits near -73 dBFS and the quietest
    /// real phrase at -34 dBFS.
    private static let silenceRMS: Float = 0.001_8

    /// Over silence (nobody talking on the call yet, a muted source) Whisper invents plausible
    /// phrases such as "Suscríbete y dale like", which would reach the report as if spoken.
    /// A segment that cannot be read is kept: losing speech is worse than keeping a doubt.
    static func isSilent(_ audio: AVAudioFile, from startTime: TimeInterval, to endTime: TimeInterval) -> Bool {
        let format = audio.processingFormat
        let start = AVAudioFramePosition(startTime * format.sampleRate)
        let end = min(AVAudioFramePosition(endTime * format.sampleRate), audio.length)
        guard start >= 0, end > start,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(end - start))
        else { return false }
        audio.framePosition = start
        guard (try? audio.read(into: buffer, frameCount: buffer.frameCapacity)) != nil,
              buffer.frameLength > 0,
              let samples = buffer.floatChannelData?[0]
        else { return false }
        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(buffer.frameLength))
        return rms < silenceRMS
    }

    /// Whisper labels noise, music or a TV in the background with bracketed annotations
    /// ("[MÚSICA]", "[Ponente de la tele]", "(Risas)"), often hundreds of times in a row. They
    /// carry no conversation and were sent to the report generator as if they were speech.
    /// Segments with any words outside the annotations are kept untouched.
    static func isNonSpeechAnnotation(_ text: String) -> Bool {
        let remainder = text
            .replacingOccurrences(of: #"\[[^\]]*\]|\([^)]*\)|[♪♫]"#, with: "", options: .regularExpression)
        return !remainder.unicodeScalars.contains { CharacterSet.alphanumerics.contains($0) }
    }

    private static func seconds(from timestamp: String) -> TimeInterval {
        let normalized = timestamp.replacingOccurrences(of: ",", with: ".")
        let parts = normalized.split(separator: ":").compactMap { Double($0) }
        guard parts.count == 3 else { return 0 }
        return parts[0] * 3_600 + parts[1] * 60 + parts[2]
    }

    /// whisper-cli flags used for every local transcription. The glossary prompt is optional.
    static func cliArguments(
        modelPath: String,
        inputPath: String,
        language: String,
        outputBase: String,
        threads: String,
        prompt: String?
    ) -> [String] {
        var arguments = [
            "-m", modelPath,
            "-f", inputPath,
            "-l", language,
            "-oj",
            "-of", outputBase,
            "-np",
            // Without this Whisper feeds its previous output back in as a prompt: one "[Música]"
            // over a silent stretch (waiting for a call to start) then repeated for the rest of
            // the file, and a 40-minute meeting came back as eight seconds of transcript.
            "-mc", "0",
            "-t", threads
        ]
        if let prompt, !prompt.isEmpty {
            arguments += ["--prompt", prompt, "--carry-initial-prompt"]
        }
        return arguments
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
                String(localized: "No se encontró Codex CLI.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .unavailable(let detail):
                String(localized: "Codex CLI no pudo generar el reporte: \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .invalidResponse:
                String(localized: "Codex CLI devolvió un reporte con formato no válido.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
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
        try LocalProcessSecurity.createPrivateDirectory(at: folder)
        defer { try? FileManager.default.removeItem(at: folder) }

        let schemaURL = folder.appendingPathComponent("report-schema.json")
        let outputURL = folder.appendingPathComponent("report.json")
        let logURL = folder.appendingPathComponent("codex.log")
        try LocalProcessSecurity.writePrivate(Self.schemaData(for: template.sections), to: schemaURL)
        try LocalProcessSecurity.createPrivateFile(at: logURL)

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
            let log = (try? String(contentsOf: logURL, encoding: .utf8)) ?? String(localized: "exit status \(process.terminationStatus)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            throw CodexError.unavailable(LocalProcessSecurity.redactSecrets(in: String(log.suffix(2_000))))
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

        Template: \(template.name)
        <template_instructions>
        \(template.instructions)
        </template_instructions>

        Generate exactly these sections: \(Self.sectionsDescription(template.sections)).

        Title: \(session.title)
        Declared participants: \(session.participants.joined(separator: ", "))
        Duration in seconds: \(Int(session.duration))

        <transcript>
        \(transcript.plainText)
        </transcript>
        \(ReportPromptKit.sessionContextBlocks(session))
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
                String(localized: "No se encontró IBM Bob CLI (bobshell).", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .missingAPIKey:
                String(localized: "Falta configurar la API key de IBM Bob CLI. Agrégala en Ajustes → IA generativa.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .unavailable(let detail):
                String(localized: "IBM Bob CLI no pudo generar el reporte: \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .invalidResponse:
                String(localized: "IBM Bob CLI devolvió un reporte con formato no válido.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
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
        try LocalProcessSecurity.createPrivateDirectory(at: folder)
        defer { try? FileManager.default.removeItem(at: folder) }

        let outputURL = folder.appendingPathComponent("report-envelope.json")
        let logURL = folder.appendingPathComponent("bob.log")
        try LocalProcessSecurity.createPrivateFile(at: outputURL)
        try LocalProcessSecurity.createPrivateFile(at: logURL)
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
            let log = (try? String(contentsOf: logURL, encoding: .utf8)) ?? String(localized: "exit status \(process.terminationStatus)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            throw BobError.unavailable(LocalProcessSecurity.redactSecrets(in: String(log.suffix(2_000))))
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

        Reply ONLY with a valid JSON object (no additional text or code fences) containing exactly these keys:
        \(ReportPromptKit.sectionsDescription(template.sections)).

        Template: \(template.name)
        <template_instructions>
        \(template.instructions)
        </template_instructions>

        Title: \(session.title)
        Declared participants: \(session.participants.joined(separator: ", "))
        Duration in seconds: \(Int(session.duration))

        <transcript>
        \(transcript.plainText)
        </transcript>
        \(ReportPromptKit.sessionContextBlocks(session))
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
                String(localized: "No se encontró Claude CLI.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .unavailable(let detail):
                String(localized: "Claude CLI no pudo generar el reporte: \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .invalidResponse:
                String(localized: "Claude CLI devolvió un reporte con formato no válido.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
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
        try LocalProcessSecurity.createPrivateDirectory(at: folder)
        defer { try? FileManager.default.removeItem(at: folder) }

        let outputURL = folder.appendingPathComponent("report-envelope.json")
        let logURL = folder.appendingPathComponent("claude.log")
        try LocalProcessSecurity.createPrivateFile(at: outputURL)
        try LocalProcessSecurity.createPrivateFile(at: logURL)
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
            "--mcp-config", "{\"mcpServers\":{}}",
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
            let log = (try? String(contentsOf: logURL, encoding: .utf8)) ?? String(localized: "exit status \(process.terminationStatus)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            throw ClaudeError.unavailable(LocalProcessSecurity.redactSecrets(in: String(log.suffix(2_000))))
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

        Template: \(template.name)
        <template_instructions>
        \(template.instructions)
        </template_instructions>

        Generate exactly these sections: \(ReportPromptKit.sectionsDescription(template.sections)).

        Title: \(session.title)
        Declared participants: \(session.participants.joined(separator: ", "))
        Duration in seconds: \(Int(session.duration))

        <transcript>
        \(transcript.plainText)
        </transcript>
        \(ReportPromptKit.sessionContextBlocks(session))
        """
    }

    private static func schemaData(for sections: [ReportSectionSpec]) throws -> Data {
        try ReportPromptKit.jsonSchemaData(for: sections)
    }
}
