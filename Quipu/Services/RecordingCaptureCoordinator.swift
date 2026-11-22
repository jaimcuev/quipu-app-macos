import Foundation

/// Starts a capture source and persists its filename before another source is started.
struct RecordingCaptureCoordinator {
    struct PersistenceFailure: LocalizedError {
        let underlying: Error
        var errorDescription: String? { underlying.localizedDescription }
    }

    let repository: any MeetingRepository

    func start(_ capture: any AudioCaptureService, source: CaptureSource, folder: URL, session: inout MeetingSession) async throws {
        let name = source == .microphone ? "microphone.m4a" : "system-audio.m4a"
        do {
            try await capture.startRecording(to: folder.appendingPathComponent(name))
        } catch {
            await capture.stopRecording()
            throw error
        }
        if source == .microphone {
            session.microphoneFileName = name
            session.microphoneStartedAt = .now
        } else {
            session.systemAudioFileName = name
            session.systemAudioStartedAt = .now
        }
        do {
            try await repository.save(session)
        } catch {
            await capture.stopRecording()
            throw PersistenceFailure(underlying: error)
        }
    }
}
