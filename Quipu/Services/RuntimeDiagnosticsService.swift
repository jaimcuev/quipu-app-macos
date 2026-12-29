import Foundation

struct LocalRuntimeStatus: Equatable, Sendable {
    enum AIProviderState: Equatable, Sendable {
        case checking
        case missing
        case loggedOut
        case unavailable(String)
        case ready
    }

    var whisperExecutablePath: String?
    var whisperModelPath: String?
    var whisperModelSize: Int64?
    var appleSpeechAvailable: Bool
    var appleSpeechLanguages: Set<String>
    struct ProviderDiagnostic: Equatable, Sendable {
        var executablePath: String?
        var state: AIProviderState
    }
    var analysisDiagnostics: [MeetingAnalysisProvider: ProviderDiagnostic]
    var pyannotePythonPath: String?
    var podmanInstalled: Bool

    static let checking = LocalRuntimeStatus(
        whisperExecutablePath: nil,
        whisperModelPath: nil,
        whisperModelSize: nil,
        appleSpeechAvailable: false,
        appleSpeechLanguages: [],
        analysisDiagnostics: [:],
        pyannotePythonPath: nil,
        podmanInstalled: false
    )

    var whisperReady: Bool {
        whisperExecutablePath != nil && whisperModelPath != nil && (whisperModelSize ?? 0) > 100_000_000
    }

    var appleSpeechReady: Bool { appleSpeechAvailable }

    func appleSpeechSupports(_ language: TranscriptionLanguage) -> Bool {
        appleSpeechAvailable && appleSpeechLanguages.contains(language.rawValue)
    }

    var diarizationReady: Bool {
        pyannotePythonPath != nil && ProviderCredentials.huggingFace.isConfigured()
    }

    func state(for provider: MeetingAnalysisProvider, configuration: CustomCLIConfiguration = .load()) -> AIProviderState {
        ProviderCatalog.analysisAdapter(for: provider).state(self, configuration)
    }
}

struct RuntimeDiagnosticsService: Sendable {
    static func commandEnvironment(
        for executableURL: URL,
        fileManager: FileManager = .default,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String: String] {
        var environment = LocalProcessSecurity.sanitizedEnvironment(environment)
        let home = fileManager.homeDirectoryForCurrentUser
        let existingPaths = environment["PATH"]?.split(separator: ":").map(String.init) ?? []
        let preferredPaths = [
            executableURL.deletingLastPathComponent().path,
            home.appendingPathComponent(".local/bin").path,
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin",
            "/usr/sbin",
            "/sbin"
        ]
        environment["HOME"] = home.path
        environment["USER"] = NSUserName()
        environment["LOGNAME"] = NSUserName()
        if environment["CODEX_HOME"]?.isEmpty != false {
            environment["CODEX_HOME"] = home.appendingPathComponent(".codex", isDirectory: true).path
        }
        environment["PATH"] = Array(NSOrderedSet(array: preferredPaths + existingPaths))
            .compactMap { $0 as? String }
            .joined(separator: ":")
        return environment
    }

    static func whisperExecutableURL(fileManager: FileManager = .default) -> URL? {
        let custom = UserDefaults.standard.string(forKey: "whisperExecutablePath")
        let paths = [custom, "/opt/homebrew/bin/whisper-cli", "/usr/local/bin/whisper-cli"]
            .compactMap { $0 }
        return paths.map(URL.init(fileURLWithPath:)).first {
            LocalProcessSecurity.isTrustedExecutable($0, fileManager: fileManager)
        }
    }

    static func whisperModelURL(fileManager: FileManager = .default) -> URL? {
        let custom = UserDefaults.standard.string(forKey: "whisperModelPath")
        let support = Self.applicationSupportDirectory(fileManager: fileManager)
        let paths = [
            custom,
            support.appendingPathComponent("Quipu/Models/ggml-small.bin").path,
            support.appendingPathComponent("Quipu/Models/ggml-base.bin").path
        ].compactMap { $0 }
        return paths.map(URL.init(fileURLWithPath:)).first {
            fileManager.fileExists(atPath: $0.path)
        }
    }

    static func codexExecutableURL(fileManager: FileManager = .default) -> URL? {
        let custom = UserDefaults.standard.string(forKey: "codexExecutablePath")
        let paths = [custom, "/opt/homebrew/bin/codex", "/usr/local/bin/codex"]
            .compactMap { $0 }
        return paths.map(URL.init(fileURLWithPath:)).first {
            LocalProcessSecurity.isTrustedExecutable($0, fileManager: fileManager)
        }
    }

    static func claudeExecutableURL(fileManager: FileManager = .default) -> URL? {
        let custom = UserDefaults.standard.string(forKey: "claudeExecutablePath")
        let home = fileManager.homeDirectoryForCurrentUser
        let paths = [
            custom,
            home.appendingPathComponent(".local/bin/claude").path,
            "/opt/homebrew/bin/claude",
            "/usr/local/bin/claude"
        ].compactMap { $0 }
        return paths.map(URL.init(fileURLWithPath:)).first {
            LocalProcessSecurity.isTrustedExecutable($0, fileManager: fileManager)
        }
    }

    static let bobAPIKeyAccount = ProviderCredentials.bob.account

    static func bobAPIKey(keychain: KeychainService = KeychainService()) -> String? {
        ProviderCredentials.bob.value(keychain: keychain)
    }

    static let hfTokenAccount = ProviderCredentials.huggingFace.account

    static func hfToken(keychain: KeychainService = KeychainService()) -> String? {
        ProviderCredentials.huggingFace.value(keychain: keychain)
    }

    /// python3 inside the venv Quipu creates at ~/Library/Application Support/Quipu/pyannote-venv
    /// to run pyannote.audio for local speaker diarization (see LocalPyannoteDiarizationService).
    static func pyannotePythonURL(fileManager: FileManager = .default) -> URL? {
        let support = Self.applicationSupportDirectory(fileManager: fileManager)
        let url = support.appendingPathComponent("Quipu/pyannote-venv/bin/python3")
        return LocalProcessSecurity.isTrustedExecutable(url, fileManager: fileManager) ? url : nil
    }

    /// Falls back to `~/Library/Application Support` if the system fails to resolve the
    /// directory (sandboxing edge case, corrupted container) instead of force-unwrapping and
    /// crashing the app on launch.
    private static func applicationSupportDirectory(fileManager: FileManager) -> URL {
        fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
    }

    static func bobExecutableURL(fileManager: FileManager = .default) -> URL? {
        let custom = UserDefaults.standard.string(forKey: "bobExecutablePath")
        let home = fileManager.homeDirectoryForCurrentUser
        let paths = [
            custom,
            home.appendingPathComponent(".local/bin/bob").path,
            "/opt/homebrew/bin/bob",
            "/usr/local/bin/bob"
        ].compactMap { $0 }
        if let match = paths.map(URL.init(fileURLWithPath:)).first(where: { LocalProcessSecurity.isTrustedExecutable($0, fileManager: fileManager) }) {
            return match
        }

        // Herramientas instaladas vía nvm/npm global viven en una ruta con la versión
        // de Node embebida (~/.nvm/versions/node/<version>/bin/bob), que no se puede
        // codificar de antemano. La app GUI tampoco hereda el PATH de la shell del
        // usuario, así que se busca en el PATH real y en los directorios de nvm.
        let nvmVersionsDir = home.appendingPathComponent(".nvm/versions/node", isDirectory: true)
        let nvmBinDirs = (try? fileManager.contentsOfDirectory(at: nvmVersionsDir, includingPropertiesForKeys: nil))
            .map { $0.map { $0.appendingPathComponent("bin", isDirectory: true) } } ?? []

        let pathDirs = (ProcessInfo.processInfo.environment["PATH"] ?? "")
            .split(separator: ":")
            .map { URL(fileURLWithPath: String($0), isDirectory: true) }

        return (nvmBinDirs + pathDirs)
            .map { $0.appendingPathComponent("bob") }
            .first { LocalProcessSecurity.isTrustedExecutable($0, fileManager: fileManager) }
    }

    func check(analysisAdapters: [ProviderCatalog.AnalysisAdapter] = ProviderCatalog.analysis) async -> LocalRuntimeStatus {
        let fileManager = FileManager.default
        let executable = Self.whisperExecutableURL(fileManager: fileManager)
        let model = Self.whisperModelURL(fileManager: fileManager)
        let pyannotePython = Self.pyannotePythonURL(fileManager: fileManager)
        let modelSize = model.flatMap { url -> Int64? in
            guard let attributes = try? fileManager.attributesOfItem(atPath: url.path) else { return nil }
            return (attributes[.size] as? NSNumber)?.int64Value
        }
        let podmanPaths = ["/opt/homebrew/bin/podman", "/usr/local/bin/podman"]
        let podmanInstalled = podmanPaths.contains { fileManager.isExecutableFile(atPath: $0) }
        let appleSpeechAvailable = AppleSpeechSupport.isAvailable
        let appleSpeechLanguages = await AppleSpeechSupport.supportedLanguageCodes()

        let diagnostics = await withTaskGroup(of: (MeetingAnalysisProvider, LocalRuntimeStatus.ProviderDiagnostic).self) { group in
            for adapter in analysisAdapters {
                guard let probe = adapter.cliDiagnostics else { continue }
                let executable = probe.locate(fileManager)
                let id = adapter.id
                let arguments = probe.arguments
                let validate = probe.validate
                group.addTask {
                    let state = await Self.providerState(executableURL: executable, arguments: arguments, outputValidator: validate)
                    return (id, LocalRuntimeStatus.ProviderDiagnostic(executablePath: executable?.path, state: state))
                }
            }
            var result: [MeetingAnalysisProvider: LocalRuntimeStatus.ProviderDiagnostic] = [:]
            for await (id, diagnostic) in group { result[id] = diagnostic }
            return result
        }

        return LocalRuntimeStatus(
            whisperExecutablePath: executable?.path,
            whisperModelPath: model?.path,
            whisperModelSize: modelSize,
            appleSpeechAvailable: appleSpeechAvailable,
            appleSpeechLanguages: appleSpeechLanguages,
            analysisDiagnostics: diagnostics,
            pyannotePythonPath: pyannotePython?.path,
            podmanInstalled: podmanInstalled
        )
    }

    static func codexLoginIsAuthenticated(output: Data, status: Int32) -> Bool {
        let message = String(decoding: output, as: UTF8.self).lowercased()
        if message.contains("not logged") || message.contains("logged out") {
            return false
        }
        return status == 0 || message.contains("logged in using")
    }

    private static func providerState(
        executableURL: URL?,
        arguments: [String],
        outputValidator: @escaping @Sendable (Data, Data, Int32) -> Bool
    ) async -> LocalRuntimeStatus.AIProviderState {
        guard let executableURL else { return .missing }
        return await Task.detached(priority: .utility) {
            // Output is captured via temp files rather than Pipe: reading a Pipe only
            // after waitUntilExit() can deadlock forever if the CLI writes more than the
            // OS pipe buffer (~64 KB) before exiting, since it blocks on write while we
            // block on exit.
            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent("Quipu-Runtime-\(UUID().uuidString)", isDirectory: true)
            do {
                try LocalProcessSecurity.createPrivateDirectory(at: folder)
            } catch {
                return .unavailable(error.localizedDescription)
            }
            defer { try? FileManager.default.removeItem(at: folder) }

            let outputURL = folder.appendingPathComponent("stdout.log")
            let errorURL = folder.appendingPathComponent("stderr.log")
            try? LocalProcessSecurity.createPrivateFile(at: outputURL)
            try? LocalProcessSecurity.createPrivateFile(at: errorURL)
            guard let outputHandle = try? FileHandle(forWritingTo: outputURL),
                  let errorHandle = try? FileHandle(forWritingTo: errorURL) else {
                return .unavailable(String(localized: "Could not prepare CLI output capture.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
            }
            defer {
                try? outputHandle.close()
                try? errorHandle.close()
            }

            let process = Process()
            process.executableURL = executableURL
            process.arguments = arguments
            process.environment = Self.commandEnvironment(for: executableURL)
            process.standardOutput = outputHandle
            process.standardError = errorHandle
            do {
                try process.run()
                try process.waitUntilExit(timeout: 15)
            } catch {
                return .unavailable(error.localizedDescription)
            }

            try? outputHandle.synchronize()
            try? errorHandle.synchronize()
            let outputData = (try? Data(contentsOf: outputURL)) ?? Data()
            let errorData = (try? Data(contentsOf: errorURL)) ?? Data()

            if outputValidator(outputData, errorData, process.terminationStatus) {
                return .ready
            }
            var combined = outputData
            combined.append(errorData)
            let detail = String(decoding: combined, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let normalized = detail.lowercased()
            if process.terminationStatus == 0 || normalized.contains("not logged") || normalized.contains("logged out") {
                return .loggedOut
            }
            return .unavailable(detail.isEmpty ? String(localized: "The CLI exited with status \(process.terminationStatus).", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : detail)
        }.value
    }
}
