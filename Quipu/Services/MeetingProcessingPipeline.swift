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
        sourceMode: TranscriptSourceMode = .bothDeduplicated,
        speakerActivity: [SpeakerActivityEvent],
        pretranscribed: MeetingTranscript? = nil,
        onStageChange: (ProcessingStage) -> Void
    ) async throws -> MeetingProcessingResult {
        // A transcript streamed while recording (same per-source labels and clocks as a batch
        // one) skips transcription but still gets the same alignment and cleanup.
        var transcript: MeetingTranscript
        if let pretranscribed {
            transcript = pretranscribed
        } else {
            transcript = try await transcription.transcribe(
                microphoneURL: microphoneURL,
                systemAudioURL: systemAudioURL,
                duration: duration
            )
        }
        transcript = applyingCaptureOffsets(
            to: transcript,
            microphoneStartOffset: microphoneStartOffset,
            systemAudioStartOffset: systemAudioStartOffset
        )
        if sourceMode == .bothDeduplicated {
            transcript = removingEchoedMicrophoneSegments(from: transcript)
        }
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
            if TranscriptSpeaker.isMicrophone(segment.speaker) {
                offset = microphoneStartOffset
            } else if TranscriptSpeaker.isGeneric(segment.speaker) {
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

    /// A nearby, substantially identical phrase on the system track is an acoustic echo of
    /// the call in a room microphone. Keep the system copy: it is normally clearer and is the
    /// one used for diarization. This intentionally only removes high-confidence matches so a
    /// person's distinct contribution is never discarded merely because it shares a few words.
    private func removingEchoedMicrophoneSegments(from transcript: MeetingTranscript) -> MeetingTranscript {
        let systemSegments = transcript.segments.filter { TranscriptSpeaker.isGeneric($0.speaker) }
        var cleaned = transcript
        cleaned.segments = transcript.segments.filter { microphoneSegment in
            guard TranscriptSpeaker.isMicrophone(microphoneSegment.speaker) else { return true }
            let words = normalizedWords(in: microphoneSegment.text)
            guard words.count >= 3 else { return true }
            return !systemSegments.contains { systemSegment in
                abs(systemSegment.startTime - microphoneSegment.startTime) <= 2.5 &&
                wordsAreEquivalent(words, normalizedWords(in: systemSegment.text))
            }
        }
        return cleaned
    }

    private func normalizedWords(in text: String) -> [String] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    private func wordsAreEquivalent(_ lhs: [String], _ rhs: [String]) -> Bool {
        let left = Set(lhs)
        let right = Set(rhs)
        let intersection = left.intersection(right).count
        let denominator = max(left.count, right.count)
        return denominator > 0 && Double(intersection) / Double(denominator) >= 0.8
    }
}

struct MeetingProcessingResult: Sendable {
    var transcript: MeetingTranscript
    var diarizationStatus: SpeakerDiarizationStatus
    var diarizationDetail: String
    var detectedSpeakerCount: Int?
}
