import Combine
import Foundation

enum CaptureSource: Sendable {
    case microphone
    case systemAudio
}

struct AudioLevels: Equatable, Sendable {
    var microphone: Float = 0
    var systemAudio: Float = 0
}

/// Only views displaying meters should observe this object, never the whole window.
@MainActor
final class RecordingAudioLevels: ObservableObject {
    @Published private(set) var value = AudioLevels()

    func update(_ value: AudioLevels) {
        if self.value != value { self.value = value }
    }
}

/// Audio callbacks retain only the latest levels and audible timestamps. No per-buffer
/// tasks or UI notifications; short audible bursts survive between UI refreshes.
final class AudioLevelMonitor: @unchecked Sendable {
    struct Snapshot: Sendable {
        var levels = AudioLevels()
        var microphoneLastAudibleAt: Date?
        var systemAudioLastAudibleAt: Date?
    }

    private let lock = NSLock()
    private var state = Snapshot()
    static let audibleThreshold: Float = 0.02

    func record(_ value: Float, from source: CaptureSource, at date: Date = .now) {
        lock.lock()
        defer { lock.unlock() }
        switch source {
        case .microphone:
            state.levels.microphone = value
            if value >= Self.audibleThreshold { state.microphoneLastAudibleAt = date }
        case .systemAudio:
            state.levels.systemAudio = value
            if value >= Self.audibleThreshold { state.systemAudioLastAudibleAt = date }
        }
    }

    func snapshot() -> Snapshot {
        lock.lock()
        defer { lock.unlock() }
        return state
    }

    func reset(_ source: CaptureSource? = nil) {
        lock.lock()
        defer { lock.unlock() }
        switch source {
        case .microphone:
            state.levels.microphone = 0
            state.microphoneLastAudibleAt = nil
        case .systemAudio:
            state.levels.systemAudio = 0
            state.systemAudioLastAudibleAt = nil
        case nil:
            state = Snapshot()
        }
    }
}
