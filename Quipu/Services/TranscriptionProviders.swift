import AVFoundation
import Foundation

// MARK: - Live transcription

enum LiveTranscriptionState: Equatable, Sendable {
    case connecting
    case live
    case reconnecting(attempt: Int)
    case failed(String)
    case finished

    var label: String {
        switch self {
        case .connecting: String(localized: "Conectando…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .live: String(localized: "En vivo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .reconnecting(let attempt): String(localized: "Reconectando (intento \(attempt))…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .failed(let message): String(localized: "Detenida: \(message)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .finished: String(localized: "Finalizada", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }
}

enum LiveTranscriptEvent: Sendable {
    /// Provisional text for the phrase being spoken; replaced by the next partial or commit.
    case partial(String)
    case committed(TranscriptSegment)
    case stateChanged(LiveTranscriptionState)
    /// Seconds of audio sent to the provider (what it bills) out of the seconds captured.
    case usage(sent: TimeInterval, captured: TimeInterval)
}

struct LiveTranscriptionOutcome: Sendable {
    /// Times are seconds on the source's own audio clock (zero = first buffer appended).
    var segments: [TranscriptSegment]
    /// False when audio was dropped or never transcribed (a connection that could not be
    /// re-established, an unrecoverable provider error). The transcript then has gaps and
    /// should not be used as the final one.
    var isComplete: Bool
    var failure: String?
}

/// Starts a streaming transcription per audio source. Kept separate from
/// `TranscriptionService` because providers differ in which of the two modes they offer.
protocol LiveTranscriptionService: Sendable {
    var engineName: String { get }
    func makeSession(
        speaker: String,
        eventHandler: @escaping @Sendable (LiveTranscriptEvent) -> Void
    ) -> any LiveTranscriptionSession
    func makeSession(
        speaker: String,
        diarize: Bool,
        eventHandler: @escaping @Sendable (LiveTranscriptEvent) -> Void
    ) -> any LiveTranscriptionSession
}

extension LiveTranscriptionService {
    func makeSession(
        speaker: String,
        diarize: Bool,
        eventHandler: @escaping @Sendable (LiveTranscriptEvent) -> Void
    ) -> any LiveTranscriptionSession {
        makeSession(speaker: speaker, eventHandler: eventHandler)
    }
}

protocol LiveTranscriptionSession: AnyObject, Sendable {
    func start()
    /// Called on the capture thread. Must copy what it needs and return quickly.
    func append(_ buffer: AVAudioPCMBuffer)
    /// The speaker paused: transcribe what was sent so far instead of waiting for more audio
    /// (none may come for a while when silence is not streamed).
    func commitPendingSpeech()
    /// Flushes pending audio, waits briefly for the last committed text and closes.
    func finish() async -> LiveTranscriptionOutcome
    func cancel()
}

// MARK: - Audio conversion

/// Converts capture buffers of any format to 16-bit little-endian mono PCM at `sampleRate`,
/// the format streaming speech-to-text APIs expect. Keeps resampler state between calls, so
/// each instance must be fed by a single capture thread.
final class PCM16StreamConverter {
    let sampleRate: Double
    private let outputFormat: AVAudioFormat
    private var converter: AVAudioConverter?
    private var inputFormat: AVAudioFormat?

    init(sampleRate: Double = 16_000) {
        self.sampleRate = sampleRate
        self.outputFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: sampleRate,
            channels: 1,
            interleaved: true
        )!
    }

    func convert(_ buffer: AVAudioPCMBuffer) -> Data? {
        guard buffer.frameLength > 0 else { return nil }
        if inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: outputFormat)
            converter?.downmix = true
            inputFormat = buffer.format
        }
        guard let converter else { return nil }
        let ratio = sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return nil }

        var consumed = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, inputStatus in
            if consumed {
                // `.noDataNow` (not `.endOfStream`) keeps the resampler primed for the next call.
                inputStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            inputStatus.pointee = .haveData
            return buffer
        }
        guard status != .error, output.frameLength > 0, let samples = output.int16ChannelData else { return nil }
        return Data(bytes: samples[0], count: Int(output.frameLength) * MemoryLayout<Int16>.size)
    }
}
