import Foundation

/// A common classification for provider errors while preserving the adapter's user-facing detail.
struct ProviderFailure: LocalizedError {
    enum Category: Equatable {
        case configuration, authentication, rateLimit, network, timeout, invalidResponse, input, provider
    }
    let providerID: String
    let category: Category
    let detail: String
    var errorDescription: String? { detail }

    static func classify(_ error: Error, providerID: String) -> Error {
        if error is CancellationError { return error }
        if let error = error as? URLError, error.code == .cancelled { return CancellationError() }
        if let error = error as? ProviderFailure { return error }
        let category: Category
        if let failure = error as? ElevenLabsAPI.Failure {
            switch failure {
            case .missingAPIKey, .invalidAPIKey: category = .authentication
            case .http(let status, _) where status == 429: category = .rateLimit
            case .http(let status, _) where status == 401 || status == 403: category = .authentication
            case .http(let status, _) where status >= 500: category = .network
            case .http: category = .provider
            case .invalidResponse: category = .invalidResponse
            case .noAudio: category = .input
            }
        } else if let failure = error as? AppleSpeechError {
            switch failure {
            case .unavailable, .unsupportedLanguage, .modelUnavailable: category = .configuration
            case .noAudio, .conversionFailed: category = .input
            case .emptyTranscript: category = .invalidResponse
            }
        } else if let failure = error as? LocalWhisperTranscriptionService.LocalWhisperError {
            switch failure {
            case .missingExecutable, .missingModel, .incompleteModel: category = .configuration
            case .noAudio, .conversionFailed: category = .input
            case .invalidOutput: category = .invalidResponse
            case .processFailed: category = .provider
            }
        } else if let failure = error as? CustomCLIMeetingAnalysisService.CLIError {
            switch failure {
            case .configuration: category = .configuration
            case .invalidResponse: category = .invalidResponse
            case .execution: category = .provider
            }
        } else if let failure = error as? CodexCLIMeetingAnalysisService.CodexError {
            switch failure {
            case .missingExecutable: category = .configuration
            case .invalidResponse: category = .invalidResponse
            case .unavailable: category = .provider
            }
        } else if let failure = error as? ClaudeCLIMeetingAnalysisService.ClaudeError {
            switch failure {
            case .missingExecutable: category = .configuration
            case .invalidResponse: category = .invalidResponse
            case .unavailable: category = .provider
            }
        } else if let failure = error as? BobShellMeetingAnalysisService.BobError {
            switch failure {
            case .missingExecutable: category = .configuration
            case .missingAPIKey: category = .authentication
            case .invalidResponse: category = .invalidResponse
            case .unavailable: category = .provider
            }
        } else if error is ProcessTimeoutError {
            category = .timeout
        } else if let error = error as? URLError {
            category = error.code == .timedOut ? .timeout : .network
        } else {
            category = .provider
        }
        return ProviderFailure(providerID: providerID, category: category, detail: error.localizedDescription)
    }
}

struct NormalizedTranscriptionService: TranscriptionService {
    let providerID: String
    let base: any TranscriptionService
    func transcribe(microphoneURL: URL?, systemAudioURL: URL?, duration: TimeInterval) async throws -> MeetingTranscript {
        do { return try await base.transcribe(microphoneURL: microphoneURL, systemAudioURL: systemAudioURL, duration: duration) }
        catch { throw ProviderFailure.classify(error, providerID: providerID) }
    }
}

struct NormalizedAnalysisService: MeetingAnalysisService {
    let providerID: String
    let base: any MeetingAnalysisService
    func analyze(session: MeetingSession, transcript: MeetingTranscript, template: ReportTemplate) async throws -> MeetingReport {
        do { return try await base.analyze(session: session, transcript: transcript, template: template) }
        catch { throw ProviderFailure.classify(error, providerID: providerID) }
    }
}
