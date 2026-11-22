import Foundation

/// Coordinates saved audio validation, transcription, diarization and optional audio removal.
/// The caller owns presentation state and handles errors; the inout session retains progress.
@MainActor
struct SessionProcessingCoordinator {
    let repository: any MeetingRepository
    let transcription: any TranscriptionService
    let diarization: any SpeakerDiarizationService
    let audioInspector: SessionAudioInspector

    func run(
        session: inout MeetingSession,
        sourceMode: TranscriptSourceMode,
        pretranscribed: MeetingTranscript?,
        keepAudioByDefault: Bool,
        onStageChange: (ProcessingStage) -> Void
    ) async throws -> [String] {
        try await repository.save(session)
        let folder = repository.directory(for: session.id)
        let validations = await audioInspector.validate(in: folder, fileNames: [session.microphoneFileName, session.systemAudioFileName])
        session.audioValidations = validations
        let selected = try audioInspector.select(session: session, folder: folder, validations: validations, mode: sourceMode)
        try await repository.save(session)
        let result = try await MeetingProcessingPipeline(transcription: transcription, diarization: diarization).run(
            microphoneURL: selected.microphone,
            systemAudioURL: selected.systemAudio,
            duration: session.duration,
            microphoneStartOffset: session.microphoneStartedAt?.timeIntervalSince(session.startedAt) ?? 0,
            systemAudioStartOffset: session.systemAudioStartedAt?.timeIntervalSince(session.startedAt) ?? 0,
            sourceMode: sourceMode,
            speakerActivity: session.speakerActivity ?? [],
            pretranscribed: pretranscribed,
            onStageChange: onStageChange
        )
        session.transcript = result.transcript
        session.diarizationStatus = result.diarizationStatus
        session.diarizationDetail = result.diarizationDetail
        session.detectedSpeakerCount = result.detectedSpeakerCount
        session.status = .completed
        try await repository.save(session)
        guard !(session.recordingOptions?.keepAudioAfterProcessing ?? keepAudioByDefault) else { return [] }
        let failures = Self.removeOriginalAudio(from: &session, in: folder)
        try await repository.save(session)
        return failures
    }

    /// Delete every original track, including tracks excluded from transcription. Keep each
    /// reference until its file has actually been removed so failures can be retried.
    static func removeOriginalAudio(
        from session: inout MeetingSession,
        in folder: URL,
        remove: (URL) throws -> Void = { try FileManager.default.removeItem(at: $0) }
    ) -> [String] {
        var failures: [String] = []
        for isMicrophone in [true, false] {
            guard let name = isMicrophone ? session.microphoneFileName : session.systemAudioFileName else { continue }
            let url = folder.appendingPathComponent(name)
            do {
                do { try remove(url) }
                catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileNoSuchFileError { }
                if isMicrophone { session.microphoneFileName = nil } else { session.systemAudioFileName = nil }
            } catch { failures.append(name) }
        }
        return failures
    }
}
