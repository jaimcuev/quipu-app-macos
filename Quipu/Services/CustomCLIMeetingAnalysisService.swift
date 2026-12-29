import Foundation

struct CustomCLIConfiguration: Codable, Equatable, Sendable {
    var executablePath = ""
    /// One argument per line; spaces within an argument are preserved.
    var argumentsText = ""

    static let defaultsKey = "customCLIConfiguration"

    static func load(defaults: UserDefaults = .standard) -> Self {
        guard let data = defaults.data(forKey: defaultsKey),
              let configuration = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return configuration
    }

    var executableURL: URL {
        URL(fileURLWithPath: (executablePath.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).expandingTildeInPath)
    }

    var arguments: [String] {
        argumentsText.components(separatedBy: .newlines).filter { !$0.isEmpty }
    }

    var validationMessage: String? {
        let path = (executablePath.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).expandingTildeInPath
        guard path.hasPrefix("/") else { return String(localized: "Elige la ruta completa del ejecutable.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), !isDirectory.boolValue,
              FileManager.default.isExecutableFile(atPath: path) else {
            return String(localized: "No se encontró un archivo ejecutable en esa ruta.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
        guard LocalProcessSecurity.isTrustedExecutable(URL(fileURLWithPath: path)) else {
            return String(localized: "El ejecutable debe pertenecer a tu usuario o a root y no puede ser escribible por grupo u otros.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
        return nil
    }
}

/// A deliberately small adapter contract: prompt on stdin, a section-keyed JSON object on
/// stdout. Arguments go directly to Process; no shell expansion or command interpolation.
struct CustomCLIMeetingAnalysisService: MeetingAnalysisService {
    let configuration: CustomCLIConfiguration

    enum CLIError: LocalizedError {
        case configuration(String)
        case execution(String)
        case invalidResponse

        var errorDescription: String? {
            switch self {
            case .configuration(let detail): String(localized: "CLI personalizado: \(detail) Revisa Ajustes → IA generativa.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .execution(let detail): String(localized: "El CLI personalizado falló: \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .invalidResponse: String(localized: "El CLI personalizado debe devolver únicamente un objeto JSON con las secciones y tipos solicitados.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            }
        }
    }

    func analyze(session: MeetingSession, transcript: MeetingTranscript, template: ReportTemplate) async throws -> MeetingReport {
        try await runCancellable { token in
            if let message = configuration.validationMessage { throw CLIError.configuration(message) }
            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent("Quipu-CustomCLI-\(UUID().uuidString)", isDirectory: true)
            try LocalProcessSecurity.createPrivateDirectory(at: folder)
            defer { try? FileManager.default.removeItem(at: folder) }

            let schema = String(decoding: try ReportPromptKit.jsonSchemaData(for: template.sections), as: UTF8.self)
            let prompt = """
            \(ReportPromptKit.safetyPreamble)
            Template: \(template.name)
            <template_instructions>
            \(template.instructions)
            </template_instructions>
            Title: \(session.title)
            Declared participants: \(session.participants.joined(separator: ", "))
            Duration in seconds: \(Int(session.duration))
            Return only valid JSON, without Markdown, matching this schema:
            \(schema)
            <transcript>
            \(transcript.plainText)
            </transcript>
            \(ReportPromptKit.sessionContextBlocks(session))
            """
            let inputURL = folder.appendingPathComponent("prompt.txt")
            let outputURL = folder.appendingPathComponent("report.json")
            let errorURL = folder.appendingPathComponent("stderr.txt")
            try LocalProcessSecurity.writePrivate(Data(prompt.utf8), to: inputURL)
            try LocalProcessSecurity.createPrivateFile(at: outputURL)
            try LocalProcessSecurity.createPrivateFile(at: errorURL)
            let input = try FileHandle(forReadingFrom: inputURL)
            let output = try FileHandle(forWritingTo: outputURL)
            let errors = try FileHandle(forWritingTo: errorURL)
            defer {
                try? input.close()
                try? output.close()
                try? errors.close()
            }

            let process = Process()
            process.executableURL = configuration.executableURL
            process.arguments = configuration.arguments
            process.currentDirectoryURL = folder
            process.environment = RuntimeDiagnosticsService.commandEnvironment(for: configuration.executableURL)
            process.standardInput = input
            process.standardOutput = output
            process.standardError = errors
            do {
                try process.run()
                token.register(process)
                try process.waitUntilExit(timeout: CodexCLIMeetingAnalysisService.analysisTimeout)
            } catch {
                if token.wasCancelled { throw CancellationError() }
                throw CLIError.execution(error.localizedDescription)
            }
            if token.wasCancelled { throw CancellationError() }
            try output.synchronize()
            try errors.synchronize()
            guard process.terminationStatus == 0 else {
                let detail = (try? String(contentsOf: errorURL, encoding: .utf8)) ?? ""
                throw CLIError.execution(detail.isEmpty ? String(localized: "código \(process.terminationStatus)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : LocalProcessSecurity.redactSecrets(in: String(detail.suffix(2_000))))
            }
            let data = try Data(contentsOf: outputURL)
            guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  Set(object.keys) == Set(template.sections.map(\.key)),
                  template.sections.allSatisfy({ spec in
                      switch spec.kind {
                      case .text: object[spec.key] is String
                      case .list: object[spec.key] is [String]
                      }
                  }) else { throw CLIError.invalidResponse }
            return MeetingReport(
                title: session.title, date: session.startedAt, duration: session.duration,
                participants: session.participants,
                sections: ReportSectionContent.parse(from: object, specs: template.sections),
                engine: String(localized: "CLI personalizado · \(configuration.executableURL.lastPathComponent)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            )
        }
    }
}
