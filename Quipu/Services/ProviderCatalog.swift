import Foundation

/// The macOS composition root for provider implementations and readiness checks.
/// Persisted provider identifiers remain the existing enum raw values.
enum ProviderCatalog {
    struct TranscriptionAdapter {
        let id: TranscriptionProvider
        let credential: ProviderCredential?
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
            let executablePath: (LocalRuntimeStatus) -> String?
            let loginCommand: String
            let readyDescription: String
        }
        let id: MeetingAnalysisProvider
        let credential: ProviderCredential?
        let cliDiagnostics: CLIDiagnostics?
        let state: (LocalRuntimeStatus, CustomCLIConfiguration) -> LocalRuntimeStatus.AIProviderState
        let makeService: (CustomCLIConfiguration) -> any MeetingAnalysisService

        func service(configuration: CustomCLIConfiguration) -> any MeetingAnalysisService {
            NormalizedAnalysisService(providerID: id.rawValue, base: makeService(configuration))
        }
    }

    static let transcription: [TranscriptionAdapter] = [
        TranscriptionAdapter(
            id: .whisperLocal,
            credential: nil,
            isBatchReady: { $0.whisperReady },
            isLiveReady: { _ in false },
            makeBatch: { LocalWhisperTranscriptionService(language: $0) },
            makeLive: nil
        ),
        TranscriptionAdapter(
            id: .elevenLabs,
            credential: ProviderCredentials.elevenLabs,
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
        AnalysisAdapter(id: .codex, credential: nil, cliDiagnostics: .init(executablePath: { $0.codexExecutablePath }, loginCommand: "codex login", readyDescription: "Codex CLI"), state: { status, _ in status.codex }, makeService: { _ in CodexCLIMeetingAnalysisService() }),
        AnalysisAdapter(id: .claude, credential: nil, cliDiagnostics: .init(executablePath: { $0.claudeExecutablePath }, loginCommand: "claude auth login", readyDescription: "Claude CLI"), state: { status, _ in status.claude }, makeService: { _ in ClaudeCLIMeetingAnalysisService() }),
        AnalysisAdapter(id: .bob, credential: ProviderCredentials.bob, cliDiagnostics: .init(executablePath: { $0.bobExecutablePath }, loginCommand: "bob --accept-license", readyDescription: "IBM Bob CLI"), state: { status, _ in status.bob }, makeService: { _ in BobShellMeetingAnalysisService() }),
        AnalysisAdapter(id: .custom, credential: nil, cliDiagnostics: nil, state: { _, configuration in
            configuration.validationMessage.map { .unavailable($0) } ?? .ready
        }, makeService: { CustomCLIMeetingAnalysisService(configuration: $0) })
    ]

    static func transcriptionAdapter(for id: TranscriptionProvider) -> TranscriptionAdapter {
        if let adapter = transcription.first(where: { $0.id == id }) { return adapter }
        return TranscriptionAdapter(id: id, credential: nil, isBatchReady: { _ in false }, isLiveReady: { _ in false }, makeBatch: nil, makeLive: nil)
    }

    static func analysisAdapter(for id: MeetingAnalysisProvider) -> AnalysisAdapter {
        if let adapter = analysis.first(where: { $0.id == id }) { return adapter }
        return AnalysisAdapter(id: id, credential: nil, cliDiagnostics: nil, state: { _, _ in .missing }, makeService: { _ in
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
