import Foundation

struct ActivityBasedSpeakerAttributionService: Sendable {
    func apply(
        to transcript: MeetingTranscript,
        events: [SpeakerActivityEvent],
        sessionDuration: TimeInterval
    ) -> MeetingTranscript {
        let ordered = events
            .filter { $0.confidence >= 0.5 }
            .sorted { $0.timestamp < $1.timestamp }
        guard !ordered.isEmpty else { return transcript }

        var updated = transcript
        updated.segments = transcript.segments.map { segment in
            guard segment.speaker.localizedCaseInsensitiveContains("Hablante") else { return segment }
            guard let speaker = bestSpeaker(
                for: segment,
                events: ordered,
                sessionDuration: sessionDuration
            ) else { return segment }
            var attributed = segment
            attributed.speaker = speaker
            return attributed
        }
        return updated
    }

    private func bestSpeaker(
        for segment: TranscriptSegment,
        events: [SpeakerActivityEvent],
        sessionDuration: TimeInterval
    ) -> String? {
        let segmentDuration = max(0.1, segment.endTime - segment.startTime)
        var overlapBySpeaker: [String: TimeInterval] = [:]

        for (index, event) in events.enumerated() where event.speakers.count == 1 {
            let intervalStart = max(0, event.timestamp)
            let nextTimestamp = index + 1 < events.count ? events[index + 1].timestamp : sessionDuration
            let intervalEnd = max(intervalStart, nextTimestamp)
            let overlap = max(0, min(segment.endTime, intervalEnd) - max(segment.startTime, intervalStart))
            guard overlap > 0, let speaker = event.speakers.first else { continue }
            overlapBySpeaker[speaker, default: 0] += overlap * event.confidence
        }

        guard let best = overlapBySpeaker.max(by: { $0.value < $1.value }),
              best.value / segmentDuration >= 0.35
        else { return nil }

        let total = overlapBySpeaker.values.reduce(0, +)
        guard total > 0, best.value / total >= 0.6 else { return nil }
        return best.key
    }
}
