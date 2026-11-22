import Combine
import Foundation

/// A question about the meeting asked while it is being recorded. Answers are deliberately
/// not saved: they are about that moment, and the transcript and reports cover the meeting.
struct LiveQuestion: Identifiable, Equatable {
    enum State: Equatable {
        case pending
        case answered(String)
        case failed(String)
    }

    let id = UUID()
    let question: String
    let askedAt: TimeInterval
    var state: State = .pending
}

/// The transcript streamed while recording, kept out of `AppModel` for the same reason as
/// `RecordingElapsedTimer`: it changes several times per second and only the live panel shows it.
@MainActor
final class LiveTranscriptFeed: ObservableObject {
    @Published private(set) var engine: String?
    @Published private(set) var segments: [TranscriptSegment] = []
    @Published private(set) var microphonePartial = ""
    @Published private(set) var systemAudioPartial = ""
    @Published private(set) var microphoneState: LiveTranscriptionState?
    @Published private(set) var systemAudioState: LiveTranscriptionState?
    @Published private(set) var microphoneUsage: (sent: TimeInterval, captured: TimeInterval) = (0, 0)
    @Published private(set) var systemAudioUsage: (sent: TimeInterval, captured: TimeInterval) = (0, 0)
    @Published private(set) var questions: [LiveQuestion] = []

    var isActive: Bool { engine != nil }
    /// Audio billed so far across both sources.
    var sentSeconds: TimeInterval { microphoneUsage.sent + systemAudioUsage.sent }
    var capturedSeconds: TimeInterval { max(microphoneUsage.captured, systemAudioUsage.captured) }

    func begin(engine: String) {
        reset()
        self.engine = engine
    }

    func reset() {
        engine = nil
        segments = []
        microphonePartial = ""
        systemAudioPartial = ""
        microphoneState = nil
        systemAudioState = nil
        microphoneUsage = (0, 0)
        systemAudioUsage = (0, 0)
        questions = []
    }

    func add(_ question: LiveQuestion) {
        questions.append(question)
    }

    func resolve(_ id: UUID, as state: LiveQuestion.State) {
        guard let index = questions.firstIndex(where: { $0.id == id }) else { return }
        questions[index].state = state
    }

    func handle(_ event: LiveTranscriptEvent, from source: CaptureSource) {
        guard isActive else { return }
        switch event {
        case .partial(let text):
            switch source {
            case .microphone: microphonePartial = text
            case .systemAudio: systemAudioPartial = text
            }
        case .committed(let segment):
            // Sources commit independently; keep the merged list in time order.
            let index = segments.lastIndex { $0.startTime <= segment.startTime }.map { $0 + 1 } ?? 0
            segments.insert(segment, at: index)
        case .stateChanged(let state):
            switch source {
            case .microphone: microphoneState = state
            case .systemAudio: systemAudioState = state
            }
        case .usage(let sent, let captured):
            switch source {
            case .microphone: microphoneUsage = (sent, captured)
            case .systemAudio: systemAudioUsage = (sent, captured)
            }
        }
    }
}

