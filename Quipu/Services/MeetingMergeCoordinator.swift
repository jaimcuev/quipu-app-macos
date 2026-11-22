import Foundation

/// Creates a new merged session while leaving both source sessions untouched.
struct MeetingMergeCoordinator {
    struct Request: Sendable {
        var session: MeetingSession
        let microphoneURLs: [URL]
        let systemURLs: [URL]
    }

    let repository: any MeetingRepository
    let inspector: SessionAudioInspector
    let mergeService: AudioMergeService

    func prepare(_ first: MeetingSession, _ second: MeetingSession, selectedProjectID: UUID?) -> Request? {
        let parts = [first, second].sorted { $0.startedAt < $1.startedAt }
        let folders = parts.map { repository.directory(for: $0.id) }
        let microphoneURLs = zip(parts, folders).compactMap { session, folder in
            inspector.existingAudioURL(named: session.microphoneFileName, in: folder)
        }
        let systemURLs = zip(parts, folders).compactMap { session, folder in
            inspector.existingAudioURL(named: session.systemAudioFileName, in: folder)
        }
        guard !microphoneURLs.isEmpty || !systemURLs.isEmpty else { return nil }
        let session = MeetingSession(
            projectID: first.projectID ?? selectedProjectID ?? MeetingProject.defaultID,
            title: String(localized: "\(parts[0].title) + \(parts[1].title)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
            startedAt: parts[0].startedAt, duration: parts.reduce(0) { $0 + $1.duration },
            participants: Array(Set(parts.flatMap(\.participants))).sorted(), status: .readyToProcess,
            recordingParts: parts.map { RecordingPart(id: $0.id, title: $0.title, duration: $0.duration) }
        )
        return Request(session: session, microphoneURLs: microphoneURLs, systemURLs: systemURLs)
    }

    func merge(_ request: Request) async throws -> MeetingSession {
        var merged = request.session
        let folder = try await repository.create(merged)
        let service = mergeService
        if !request.microphoneURLs.isEmpty {
            let name = "merged-microphone.wav"
            try await Task.detached(priority: .userInitiated) {
                try service.merge(request.microphoneURLs, outputURL: folder.appendingPathComponent(name))
            }.value
            merged.microphoneFileName = name
        }
        if !request.systemURLs.isEmpty {
            let name = "merged-system-audio.wav"
            try await Task.detached(priority: .userInitiated) {
                try service.merge(request.systemURLs, outputURL: folder.appendingPathComponent(name))
            }.value
            merged.systemAudioFileName = name
        }
        merged.audioValidations = await inspector.validate(in: folder, fileNames: [merged.microphoneFileName, merged.systemAudioFileName])
        try await repository.save(merged)
        return merged
    }
}
