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
            case .inactive: "Inactivo"
            case .requestingPermission: "Solicitando permiso"
            case .recording: "Grabando"
            case .muted: "Silenciado"
            case .unavailable: "Sin permiso"
            case .failed: "Error"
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
    func directory(for id: UUID) -> URL
}

protocol CalendarMeetingProvider: Sendable {
    func suggestedParticipants(near date: Date) async throws -> [String]
}
