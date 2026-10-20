import AVFoundation
import Foundation

struct AudioCaptureStatus: Sendable {
    enum SourceState: String, Sendable {
        case inactive
        case requestingPermission
        case recording
        case muted
        case unavailable
        case failed

        var label: String {
            switch self {
            case .inactive: String(localized: "Inactivo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .requestingPermission: String(localized: "Solicitando permiso", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .recording: String(localized: "Grabando", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .muted: String(localized: "Silenciado", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .unavailable: String(localized: "Sin permiso", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .failed: String(localized: "Error", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            }
        }
    }

    var microphone: SourceState = .inactive
    var systemAudio: SourceState = .inactive
}

protocol AudioCaptureService: AnyObject, Sendable {
    var levelHandler: (@Sendable (Float) -> Void)? { get set }
    /// Called (from any thread) at most once per recording when the source stops being written
    /// to disk, so a silent data loss can be surfaced while the meeting is still going on.
    var failureHandler: (@Sendable (String) -> Void)? { get set }
    /// Called on the capture thread with every buffer that is also written to disk (silence
    /// while muted), for consumers of the live signal such as real-time transcription. The
    /// buffer is only valid for the duration of the call, so it must be copied, not retained.
    var bufferHandler: (@Sendable (AVAudioPCMBuffer) -> Void)? { get set }
    func requestPermission() async -> Bool
    func startRecording(to url: URL) async throws
    func stopRecording() async
    func setMuted(_ muted: Bool) async
}

protocol TranscriptionService: Sendable {
    func transcribe(microphoneURL: URL?, systemAudioURL: URL?, duration: TimeInterval) async throws -> MeetingTranscript
}

protocol SpeakerDiarizationService: Sendable {
    func diarize(_ transcript: MeetingTranscript, systemAudioURL: URL?) async throws -> DiarizationResult
}

struct DiarizationResult: Sendable {
    var transcript: MeetingTranscript
    var status: SpeakerDiarizationStatus
    var detail: String
    var detectedSpeakerCount: Int?
}

protocol MeetingAnalysisService: Sendable {
    func analyze(
        session: MeetingSession,
        transcript: MeetingTranscript,
        template: ReportTemplate
    ) async throws -> MeetingReport
}

protocol MeetingRepository: Sendable {
    func sessions() async throws -> [MeetingSession]
    func create(_ session: MeetingSession) async throws -> URL
    func save(_ session: MeetingSession) async throws
    func delete(id: UUID) async throws
    func adopt(folder: URL) async throws -> MeetingSession?
    func directory(for id: UUID) -> URL
}

protocol CalendarMeetingProvider: Sendable {
    func suggestedParticipants(near date: Date) async throws -> [String]
}
