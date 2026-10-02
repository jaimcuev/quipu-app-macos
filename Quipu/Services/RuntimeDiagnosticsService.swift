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
    var whisperVADModelPath: String? = nil
    var codexExecutablePath: String?
    var claudeExecutablePath: String?
    var bobExecutablePath: String?
    var pyannotePythonPath: String?
    var codex: AIProviderState
    var claude: AIProviderState
    var bob: AIProviderState
    var podmanInstalled: Bool

    static let checking = LocalRuntimeStatus(
        whisperExecutablePath: nil,
        whisperModelPath: nil,
        whisperModelSize: nil,
        codexExecutablePath: nil,
        claudeExecutablePath: nil,
        bobExecutablePath: nil,
        pyannotePythonPath: nil,
        codex: .checking,
        claude: .checking,
        bob: .checking,
        podmanInstalled: false
    )

    var whisperReady: Bool {
        whisperExecutablePath != nil && whisperModelPath != nil && (whisperModelSize ?? 0) > 100_000_000
    }

    var diarizationReady: Bool {
        pyannotePythonPath != nil && RuntimeDiagnosticsService.hfToken() != nil
    }

    func state(for provider: MeetingAnalysisProvider) -> AIProviderState {
        switch provider {
        case .codex: codex
        case .claude: claude
        case .bob: bob
        }
    }
}

struct RuntimeDiagnosticsService: Sendable {
    static func commandEnvironment(
        for executableURL: URL,
        fileManager: FileManager = .default
    ) -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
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
            fileManager.isExecutableFile(atPath: $0.path)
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

    /// Optional Silero voice-activity model (`ggml-silero-*.bin`). When present, whisper.cpp
    /// skips silent stretches, which are common on the microphone track of a call: transcription
    /// gets faster and Whisper stops inventing text over silence.
    static func whisperVADModelURL(fileManager: FileManager = .default) -> URL? {
        if let custom = UserDefaults.standard.string(forKey: "whisperVADModelPath"),
           fileManager.fileExists(atPath: custom) {
            return URL(fileURLWithPath: custom)
        }
        let models = Self.applicationSupportDirectory(fileManager: fileManager)
            .appendingPathComponent("Quipu/Models", isDirectory: true)
        let names = (try? fileManager.contentsOfDirectory(atPath: models.path)) ?? []
        return names
            .filter { $0.hasPrefix("ggml-silero") && $0.hasSuffix(".bin") }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .last
            .map { models.appendingPathComponent($0) }
    }

    static func codexExecutableURL(fileManager: FileManager = .default) -> URL? {
        let custom = UserDefaults.standard.string(forKey: "codexExecutablePath")
        let paths = [custom, "/opt/homebrew/bin/codex", "/usr/local/bin/codex"]
            .compactMap { $0 }
        return paths.map(URL.init(fileURLWithPath:)).first {
            fileManager.isExecutableFile(atPath: $0.path)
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
            fileManager.isExecutableFile(atPath: $0.path)
        }
    }

    static let bobAPIKeyAccount = "BOB_API_KEY"

    static func bobAPIKey(keychain: KeychainService = KeychainService()) -> String? {
        if let stored = keychain.string(forAccount: bobAPIKeyAccount), !stored.isEmpty {
            return stored
        }
        // Cuando Quipu se lanza desde una Terminal que ya exportó BOB_API_KEY (p. ej. en debug),
        // se respeta esa variable; una app GUI lanzada desde Finder no la tendrá y dependerá
        // del valor guardado en el Keychain vía Preferencias.
        let env = ProcessInfo.processInfo.environment[bobAPIKeyAccount]
        return (env?.isEmpty == false) ? env : nil
    }

    static let hfTokenAccount = "HF_TOKEN"

    static func hfToken(keychain: KeychainService = KeychainService()) -> String? {
        if let stored = keychain.string(forAccount: hfTokenAccount), !stored.isEmpty {
            return stored
        }
        let env = ProcessInfo.processInfo.environment[hfTokenAccount]
        return (env?.isEmpty == false) ? env : nil
    }

    /// python3 inside the venv Quipu creates at ~/Library/Application Support/Quipu/pyannote-venv
    /// to run pyannote.audio for local speaker diarization (see LocalPyannoteDiarizationService).
    static func pyannotePythonURL(fileManager: FileManager = .default) -> URL? {
        let support = Self.applicationSupportDirectory(fileManager: fileManager)
        let url = support.appendingPathComponent("Quipu/pyannote-venv/bin/python3")
        return fileManager.isExecutableFile(atPath: url.path) ? url : nil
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
        if let match = paths.map(URL.init(fileURLWithPath:)).first(where: { fileManager.isExecutableFile(atPath: $0.path) }) {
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
            .first { fileManager.isExecutableFile(atPath: $0.path) }
    }

    func check() async -> LocalRuntimeStatus {
        let fileManager = FileManager.default
        let executable = Self.whisperExecutableURL(fileManager: fileManager)
        let model = Self.whisperModelURL(fileManager: fileManager)
        let codexExecutable = Self.codexExecutableURL(fileManager: fileManager)
        let claudeExecutable = Self.claudeExecutableURL(fileManager: fileManager)
        let bobExecutable = Self.bobExecutableURL(fileManager: fileManager)
        let pyannotePython = Self.pyannotePythonURL(fileManager: fileManager)
        let modelSize = model.flatMap { url -> Int64? in
            guard let attributes = try? fileManager.attributesOfItem(atPath: url.path) else { return nil }
            return (attributes[.size] as? NSNumber)?.int64Value
        }
        let podmanPaths = ["/opt/homebrew/bin/podman", "/usr/local/bin/podman"]
        let podmanInstalled = podmanPaths.contains { fileManager.isExecutableFile(atPath: $0) }

        async let codex = Self.providerState(
            executableURL: codexExecutable,
            arguments: ["login", "status"],
            outputValidator: { standardOutput, standardError, status in
                var combined = standardOutput
                combined.append(standardError)
                return Self.codexLoginIsAuthenticated(output: combined, status: status)
            }
        )
        async let claude = Self.providerState(
            executableURL: claudeExecutable,
            arguments: ["auth", "status"],
            outputValidator: { data, _, status in
                guard status == 0,
                      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
                return object["loggedIn"] as? Bool == true
            }
        )
        async let bob = Self.providerState(
            executableURL: bobExecutable,
            arguments: ["--version"],
            outputValidator: { _, _, status in status == 0 }
        )

        return LocalRuntimeStatus(
            whisperExecutablePath: executable?.path,
            whisperModelPath: model?.path,
            whisperModelSize: modelSize,
            whisperVADModelPath: Self.whisperVADModelURL(fileManager: fileManager)?.path,
            codexExecutablePath: codexExecutable?.path,
            claudeExecutablePath: claudeExecutable?.path,
            bobExecutablePath: bobExecutable?.path,
            pyannotePythonPath: pyannotePython?.path,
            codex: await codex,
            claude: await claude,
            bob: await bob,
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
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            } catch {
                return .unavailable(error.localizedDescription)
            }
            defer { try? FileManager.default.removeItem(at: folder) }

            let outputURL = folder.appendingPathComponent("stdout.log")
            let errorURL = folder.appendingPathComponent("stderr.log")
            FileManager.default.createFile(atPath: outputURL.path, contents: nil)
            FileManager.default.createFile(atPath: errorURL.path, contents: nil)
            guard let outputHandle = try? FileHandle(forWritingTo: outputURL),
                  let errorHandle = try? FileHandle(forWritingTo: errorURL) else {
                return .unavailable("No se pudo preparar la captura de salida del CLI.")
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
            return .unavailable(detail.isEmpty ? "El CLI terminó con código \(process.terminationStatus)." : detail)
        }.value
    }
}
