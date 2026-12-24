import AVFoundation
import Foundation

/// Decides, buffer by buffer, whether a source carries speech. The noise floor follows the
/// quietest recent level (quickly down, slowly up), so a fan or a noisy room does not count
/// as speech while pauses between words keep the floor anchored during long monologues.
struct VoiceActivityDetector: Sendable {
    var noiseFloor: Float = -70
    /// Speech must be this far above the noise floor…
    var margin: Float = 10
    /// …and never quieter than this, so line noise on a silent track never opens the gate.
    var minimumLevel: Float = -50
    var floorRisePerSecond: Float = 4

    mutating func isVoice(level: Float, duration: TimeInterval) -> Bool {
        if level < noiseFloor {
            noiseFloor = max(level, -90)
        } else {
            noiseFloor += min(level - noiseFloor, floorRisePerSecond * Float(duration))
        }
        return level > max(minimumLevel, noiseFloor + margin)
    }

    /// RMS level of the first channel in dBFS (-120 for silence).
    static func level(of buffer: AVAudioPCMBuffer) -> Float {
        let count = Int(buffer.frameLength)
        guard count > 0 else { return -120 }
        var sum: Double = 0
        if let samples = buffer.floatChannelData?[0] {
            let stride = buffer.stride
            for index in 0 ..< count {
                let value = Double(samples[index * stride])
                sum += value * value
            }
        } else if let samples = buffer.int16ChannelData?[0] {
            let stride = buffer.stride
            for index in 0 ..< count {
                let value = Double(samples[index * stride]) / Double(Int16.max)
                sum += value * value
            }
        } else {
            return -120
        }
        let rms = (sum / Double(count)).squareRoot()
        return Float(20 * log10(max(rms, 1e-6)))
    }
}

/// Tells the user's voice from the call leaking into the microphone through the speakers.
/// It learns how loud that leak usually is relative to the call (`coupling`) and only accepts
/// microphone speech clearly above it. A sustained leak is learned quickly; genuine
/// double-talk is brief and barely moves the estimate. With headphones the coupling settles
/// very low and nothing is filtered.
struct EchoSuppressor: Sendable {
    var coupling: Float = -10
    var doubleTalkMargin: Float = 6

    mutating func isUserSpeech(microphoneLevel: Float, systemLevel: Float) -> Bool {
        let difference = microphoneLevel - systemLevel
        let isDoubleTalk = difference > coupling + doubleTalkMargin
        coupling += (difference - coupling) * (isDoubleTalk ? 0.002 : 0.02)
        return isDoubleTalk
    }
}

/// The call's current speech level, shared by the system-audio gate (writer) and the
/// microphone gate (reader), which run on different capture threads.
final class EchoReference: @unchecked Sendable {
    private let lock = NSLock()
    private var level: Float = -120
    private var activeUntil: TimeInterval = 0
    private static let holdTime: TimeInterval = 0.3

    func reportSystem(level: Float, isVoice: Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        lock.withLock {
            if isVoice {
                self.level = level
                activeUntil = now + Self.holdTime
            }
        }
    }

    /// The call's level if someone on it spoke within the last moment, else `nil`.
    var activeSystemLevel: Float? {
        let now = ProcessInfo.processInfo.systemUptime
        return lock.withLock { now < activeUntil ? level : nil }
    }
}

/// Maps times on a stream that skipped silences back to the source's own clock. Each run is
/// a stretch that was sent contiguously: `stream` is where it starts in what the provider
/// received, `source` where it starts in the recording.
struct StreamTimeline: Sendable {
    private(set) var runs: [(stream: TimeInterval, source: TimeInterval)] = []

    mutating func beginRun(stream: TimeInterval, source: TimeInterval) {
        runs.append((stream, source))
    }

    func sourceTime(for streamTime: TimeInterval) -> TimeInterval {
        guard let run = runs.last(where: { $0.stream <= streamTime + 0.000_1 }) else { return streamTime }
        return run.source + (streamTime - run.stream)
    }

    func mapping(_ segment: TranscriptSegment) -> TranscriptSegment {
        var mapped = segment
        mapped.startTime = sourceTime(for: segment.startTime)
        mapped.endTime = max(mapped.startTime, sourceTime(for: segment.endTime))
        return mapped
    }
}

/// Wraps any provider's live session so it only receives audio while its source has speech,
/// plus a short lead-in and tail. Providers bill per minute of audio received, so a meeting
/// costs roughly its speaking time per source instead of its full duration twice, while
/// overlapping speech is still sent from both sources.
final class VoiceGatedLiveTranscriptionSession: LiveTranscriptionSession, @unchecked Sendable {
    enum Role: Sendable {
        case microphone
        case systemAudio
    }

    static let preroll: TimeInterval = 0.3
    static let hangover: TimeInterval = 0.8
    private static let usageInterval: TimeInterval = 5

    private let role: Role
    private let echo: EchoReference
    private let eventHandler: @Sendable (LiveTranscriptEvent) -> Void
    private var inner: (any LiveTranscriptionSession)?

    // Touched only on the capture thread.
    private var detector = VoiceActivityDetector()
    private var suppressor = EchoSuppressor()
    private var prerollBuffers: [AVAudioPCMBuffer] = []
    private var prerollDuration: TimeInterval = 0
    private var isOpen = false
    private var lastVoiceEnd: TimeInterval = 0
    private var sourceClock: TimeInterval = 0
    private var lastUsageReport: TimeInterval = 0

    // Shared with the provider's callback threads.
    private let lock = NSLock()
    private var timeline = StreamTimeline()
    private var streamClock: TimeInterval = 0

    init(
        service: any LiveTranscriptionService,
        speaker: String,
        role: Role,
        echo: EchoReference,
        eventHandler: @escaping @Sendable (LiveTranscriptEvent) -> Void
    ) {
        self.role = role
        self.echo = echo
        self.eventHandler = eventHandler
        inner = service.makeSession(speaker: speaker, diarize: role == .systemAudio) { [weak self] event in
            self?.forward(event)
        }
    }

    func start() { inner?.start() }
    func cancel() { inner?.cancel() }
    func commitPendingSpeech() { inner?.commitPendingSpeech() }

    func append(_ buffer: AVAudioPCMBuffer) {
        guard let inner, buffer.frameLength > 0, buffer.format.sampleRate > 0 else { return }
        let duration = Double(buffer.frameLength) / buffer.format.sampleRate
        let level = VoiceActivityDetector.level(of: buffer)
        var isVoice = detector.isVoice(level: level, duration: duration)
        switch role {
        case .systemAudio:
            echo.reportSystem(level: level, isVoice: isVoice)
        case .microphone:
            if isVoice, let systemLevel = echo.activeSystemLevel {
                isVoice = suppressor.isUserSpeech(microphoneLevel: level, systemLevel: systemLevel)
            }
        }
        let bufferEnd = sourceClock + duration
        if isVoice { lastVoiceEnd = bufferEnd }

        if isOpen {
            send(buffer, duration: duration, to: inner)
            if bufferEnd - lastVoiceEnd > Self.hangover {
                isOpen = false
                inner.commitPendingSpeech()
            }
        } else if isVoice {
            isOpen = true
            lock.withLock { timeline.beginRun(stream: streamClock, source: sourceClock - prerollDuration) }
            for earlier in prerollBuffers {
                send(earlier, duration: Double(earlier.frameLength) / earlier.format.sampleRate, to: inner)
            }
            prerollBuffers.removeAll()
            prerollDuration = 0
            send(buffer, duration: duration, to: inner)
        } else if let copy = buffer.copied() {
            prerollBuffers.append(copy)
            prerollDuration += duration
            while prerollDuration > Self.preroll + 0.001, let first = prerollBuffers.first {
                prerollDuration -= Double(first.frameLength) / first.format.sampleRate
                prerollBuffers.removeFirst()
            }
        }
        sourceClock = bufferEnd
        if sourceClock - lastUsageReport >= Self.usageInterval {
            lastUsageReport = sourceClock
            eventHandler(.usage(sent: lock.withLock { streamClock }, captured: sourceClock))
        }
    }

    func finish() async -> LiveTranscriptionOutcome {
        guard let inner else { return LiveTranscriptionOutcome(segments: [], isComplete: false, failure: nil) }
        var outcome = await inner.finish()
        let (timeline, sent) = lock.withLock { (self.timeline, streamClock) }
        outcome.segments = outcome.segments.map(timeline.mapping)
        // `sourceClock` is no longer written once the capture has stopped.
        eventHandler(.usage(sent: sent, captured: sourceClock))
        return outcome
    }

    private func send(_ buffer: AVAudioPCMBuffer, duration: TimeInterval, to inner: any LiveTranscriptionSession) {
        inner.append(buffer)
        lock.withLock { streamClock += duration }
    }

    private func forward(_ event: LiveTranscriptEvent) {
        if case .committed(let segment) = event {
            let mapped = lock.withLock { timeline.mapping(segment) }
            eventHandler(.committed(mapped))
        } else {
            eventHandler(event)
        }
    }
}

private extension AVAudioPCMBuffer {
    /// Capture callbacks reuse their buffers, so anything kept past the call must be copied.
    func copied() -> AVAudioPCMBuffer? {
        guard let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameLength) else { return nil }
        copy.frameLength = frameLength
        let source = UnsafeMutableAudioBufferListPointer(mutableAudioBufferList)
        let destination = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        for (from, to) in zip(source, destination) {
            guard let fromData = from.mData, let toData = to.mData else { continue }
            memcpy(toData, fromData, Int(min(from.mDataByteSize, to.mDataByteSize)))
        }
        return copy
    }
}
