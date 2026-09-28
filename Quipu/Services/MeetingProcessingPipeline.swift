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
        microphoneStartOffset: TimeInterval,
        systemAudioStartOffset: TimeInterval,
        speakerActivity: [SpeakerActivityEvent],
        onStageChange: (ProcessingStage) -> Void
    ) async throws -> MeetingProcessingResult {
        var transcript = try await transcription.transcribe(
            microphoneURL: microphoneURL,
            systemAudioURL: systemAudioURL,
            duration: duration
        )
        transcript = applyingCaptureOffsets(
            to: transcript,
            microphoneStartOffset: microphoneStartOffset,
            systemAudioStartOffset: systemAudioStartOffset
        )
        onStageChange(.identifyingSpeakers)
        let diarizationResult = try await diarization.diarize(transcript, systemAudioURL: systemAudioURL)
        return MeetingProcessingResult(
            transcript: speakerAttribution.apply(
                to: diarizationResult.transcript,
                events: speakerActivity,
                sessionDuration: duration
            ),
            diarizationStatus: diarizationResult.status,
            diarizationDetail: diarizationResult.detail,
            detectedSpeakerCount: diarizationResult.detectedSpeakerCount
        )
    }

    /// Whisper reports time relative to each input file. Quipu writes microphone and system
    /// audio independently, so their zero points differ by the recorder setup time. Shift the
    /// source-labelled segments onto the meeting clock before any speaker attribution. This
    /// corrects deterministic startup skew; it intentionally does not claim to correct clock
    /// drift inside very long recordings.
    private func applyingCaptureOffsets(
        to transcript: MeetingTranscript,
        microphoneStartOffset: TimeInterval,
        systemAudioStartOffset: TimeInterval
    ) -> MeetingTranscript {
        guard microphoneStartOffset != 0 || systemAudioStartOffset != 0 else { return transcript }
        var aligned = transcript
        aligned.segments = transcript.segments.map { segment in
            let offset: TimeInterval
            if segment.speaker == "Tú" {
                offset = microphoneStartOffset
            } else if segment.speaker.localizedCaseInsensitiveContains("Hablante") {
                offset = systemAudioStartOffset
            } else {
                offset = 0
            }
            guard offset != 0 else { return segment }
            var shifted = segment
            shifted.startTime = max(0, shifted.startTime + offset)
            shifted.endTime = max(shifted.startTime, shifted.endTime + offset)
            return shifted
        }
        return aligned
    }
}

struct MeetingProcessingResult: Sendable {
    var transcript: MeetingTranscript
    var diarizationStatus: SpeakerDiarizationStatus
    var diarizationDetail: String
    var detectedSpeakerCount: Int?
}
