import Foundation

/// The macOS composition root for provider implementations and readiness checks.
/// Persisted provider identifiers remain the existing enum raw values.
enum ProviderCatalog {
    struct CredentialPresentation {
        let title: String
        let label: String
        let configuredDetail: String
        let placeholder: String
        let help: String
    }

    struct TranscriptionAdapter {
        let id: TranscriptionProvider
        let credential: ProviderCredential?
        let credentialPresentation: (() -> CredentialPresentation)?
        let isBatchReady: (LocalRuntimeStatus) -> Bool
        let isLiveReady: (LocalRuntimeStatus) -> Bool
        let makeBatch: ((TranscriptionLanguage) -> any TranscriptionService)?
        let makeLive: ((TranscriptionLanguage) throws -> any LiveTranscriptionService)?

        func batchService(language: TranscriptionLanguage) -> any TranscriptionService {
            NormalizedTranscriptionService(providerID: id.rawValue, base: makeBatch?(language) ?? UnavailableTranscriptionService(providerID: id.rawValue))
        }

        func liveService(language: TranscriptionLanguage) throws -> (any LiveTranscriptionService)? {
            guard let makeLive else { return nil }
            do { return try makeLive(language) }
            catch { throw ProviderFailure.classify(error, providerID: id.rawValue) }
        }
    }

    struct AnalysisAdapter {
        struct CLIDiagnostics {
            let locate: @Sendable (FileManager) -> URL?
            let arguments: [String]
            let validate: @Sendable (Data, Data, Int32) -> Bool
            let loginCommand: String
            let readyDescription: String
        }
        let id: MeetingAnalysisProvider
        let credential: ProviderCredential?
        let credentialPresentation: (() -> CredentialPresentation)?
        let cliDiagnostics: CLIDiagnostics?
        let stateOverride: ((LocalRuntimeStatus, CustomCLIConfiguration) -> LocalRuntimeStatus.AIProviderState)?
        let makeService: (CustomCLIConfiguration) -> any MeetingAnalysisService

        func state(_ status: LocalRuntimeStatus, _ configuration: CustomCLIConfiguration) -> LocalRuntimeStatus.AIProviderState {
            stateOverride?(status, configuration) ?? status.analysisDiagnostics[id]?.state ?? .checking
        }

        func service(configuration: CustomCLIConfiguration) -> any MeetingAnalysisService {
            NormalizedAnalysisService(providerID: id.rawValue, base: makeService(configuration))
        }
    }

    static let transcription: [TranscriptionAdapter] = [
        TranscriptionAdapter(
            id: .whisperLocal,
            credential: nil,
            credentialPresentation: nil,
            isBatchReady: { $0.whisperReady },
            isLiveReady: { _ in false },
            makeBatch: { LocalWhisperTranscriptionService(language: $0) },
            makeLive: nil
        ),
        TranscriptionAdapter(
            id: .appleSpeech,
            credential: nil,
            credentialPresentation: nil,
            isBatchReady: { $0.appleSpeechReady },
            isLiveReady: { $0.appleSpeechReady },
            makeBatch: { AppleSpeechTranscriptionService(language: $0) },
            makeLive: { AppleSpeechLiveTranscriptionService(language: $0) }
        ),
        TranscriptionAdapter(
            id: .elevenLabs,
            credential: ProviderCredentials.elevenLabs,
            credentialPresentation: {
                CredentialPresentation(
                    title: "ElevenLabs",
                    label: String(localized: "API key", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                    configuredDetail: String(localized: "Configurada · Necesaria para Scribe v3 y Scribe v3 Live", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                    placeholder: String(localized: "Pega tu API key de ElevenLabs", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                    help: String(localized: "Necesaria para transcribir con Scribe v3 (grabación) o Scribe v3 Live (en vivo). Se guarda de forma segura en el llavero de macOS.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                )
            },
            isBatchReady: { _ in ElevenLabsAPI.isConfigured },
            isLiveReady: { _ in ElevenLabsAPI.isConfigured },
            makeBatch: { ElevenLabsTranscriptionService(apiKey: ElevenLabsAPI.apiKey(), language: $0) },
            makeLive: { language in
                guard let apiKey = ElevenLabsAPI.apiKey() else { throw ElevenLabsAPI.Failure.missingAPIKey }
                return ElevenLabsRealtimeTranscriptionService(apiKey: apiKey, language: language)
            }
        )
    ]

    static let analysis: [AnalysisAdapter] = [
        AnalysisAdapter(id: .codex, credential: nil, credentialPresentation: nil, cliDiagnostics: .init(
            locate: { RuntimeDiagnosticsService.codexExecutableURL(fileManager: $0) },
            arguments: ["login", "status"], validate: { stdout, stderr, status in
                var combined = stdout
                combined.append(stderr)
                return RuntimeDiagnosticsService.codexLoginIsAuthenticated(output: combined, status: status)
            }, loginCommand: "codex login", readyDescription: "Codex CLI"), stateOverride: nil,
            makeService: { _ in CodexCLIMeetingAnalysisService() }),
        AnalysisAdapter(id: .claude, credential: nil, credentialPresentation: nil, cliDiagnostics: .init(
            locate: { RuntimeDiagnosticsService.claudeExecutableURL(fileManager: $0) },
            arguments: ["auth", "status"], validate: { data, _, status in
                guard status == 0, let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
                return object["loggedIn"] as? Bool == true
            }, loginCommand: "claude auth login", readyDescription: "Claude CLI"), stateOverride: nil,
            makeService: { _ in ClaudeCLIMeetingAnalysisService() }),
        AnalysisAdapter(id: .bob, credential: ProviderCredentials.bob, credentialPresentation: {
            CredentialPresentation(
                title: "IBM Bob CLI",
                label: String(localized: "API key", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                configuredDetail: String(localized: "Configurada · Necesaria para generar reportes con IBM Bob CLI", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                placeholder: String(localized: "Pega tu API key de IBM Bob CLI", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                help: String(localized: "Necesaria para generar reportes con IBM Bob CLI. Se guarda de forma segura en el llavero de macOS.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            )
        }, cliDiagnostics: .init(
            locate: { RuntimeDiagnosticsService.bobExecutableURL(fileManager: $0) },
            arguments: ["--version"], validate: { _, _, status in status == 0 },
            loginCommand: "bob --accept-license", readyDescription: "IBM Bob CLI"), stateOverride: nil,
            makeService: { _ in BobShellMeetingAnalysisService() }),
        AnalysisAdapter(id: .custom, credential: nil, credentialPresentation: nil, cliDiagnostics: nil, stateOverride: { _, configuration in
            configuration.validationMessage.map { .unavailable($0) } ?? .ready
        }, makeService: { CustomCLIMeetingAnalysisService(configuration: $0) })
    ]

    static func transcriptionAdapter(for id: TranscriptionProvider) -> TranscriptionAdapter {
        if let adapter = transcription.first(where: { $0.id == id }) { return adapter }
        return TranscriptionAdapter(id: id, credential: nil, credentialPresentation: nil, isBatchReady: { _ in false }, isLiveReady: { _ in false }, makeBatch: nil, makeLive: nil)
    }

    static func analysisAdapter(for id: MeetingAnalysisProvider) -> AnalysisAdapter {
        if let adapter = analysis.first(where: { $0.id == id }) { return adapter }
        return AnalysisAdapter(id: id, credential: nil, credentialPresentation: nil, cliDiagnostics: nil, stateOverride: { _, _ in .missing }, makeService: { _ in
            UnavailableAnalysisService(providerID: id.rawValue)
        })
    }
}

private struct UnavailableAnalysisService: MeetingAnalysisService {
    let providerID: String
    struct Failure: LocalizedError {
        let providerID: String
        var errorDescription: String? {
            String(localized: "El proveedor de IA \(providerID) no está disponible en esta versión de Quipu.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }
    func analyze(session: MeetingSession, transcript: MeetingTranscript, template: ReportTemplate) async throws -> MeetingReport {
        throw Failure(providerID: providerID)
    }
}

private struct UnavailableTranscriptionService: TranscriptionService {
    let providerID: String

    struct Failure: LocalizedError {
        let providerID: String
        var errorDescription: String? {
            String(localized: "El proveedor de transcripción \(providerID) no está disponible en esta versión de Quipu.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }

    func transcribe(microphoneURL: URL?, systemAudioURL: URL?, duration: TimeInterval) async throws -> MeetingTranscript {
        throw Failure(providerID: providerID)
    }
}
