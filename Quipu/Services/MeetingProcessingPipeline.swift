import Foundation

/// The transcribe → diarize → attribute-speakers chain, extracted from `AppModel` so this pure
/// transformation (audio URLs and prior speaker-activity events in, a finished transcript out)
/// can be reasoned about — and tested — independently of `AppModel`'s recording/session
/// persistence orchestration.
struct MeetingProcessingPipeline {
    let transcription: any TranscriptionService
    let diarization: any SpeakerDiarizationService
    var speakerAttribution = ActivityBasedSpeakerAttributionService()

    func run(
        microphoneURL: URL?,
        systemAudioURL: URL?,
        duration: TimeInterval,
        speakerActivity: [SpeakerActivityEvent],
        onStageChange: (ProcessingStage) -> Void
    ) async throws -> MeetingTranscript {
        var transcript = try await transcription.transcribe(
            microphoneURL: microphoneURL,
            systemAudioURL: systemAudioURL,
            duration: duration
        )
        onStageChange(.identifyingSpeakers)
        transcript = try await diarization.diarize(transcript, systemAudioURL: systemAudioURL)
        return speakerAttribution.apply(to: transcript, events: speakerActivity, sessionDuration: duration)
    }
}
