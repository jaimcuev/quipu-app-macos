@preconcurrency import AVFoundation
import Foundation

/// Encodes PCM buffers as mono AAC into a fragmented M4A. Uncompressed Float32 CAF used to cost
/// ~700 MB per recorded hour; AAC needs ~30 MB. AAC inside CAF or a plain M4A is unreadable
/// after a crash or force quit (the packet table / moov atom is only written on close), so the
/// file is fragmented: at most the last `fragmentInterval` seconds are lost if Quipu dies while
/// recording, keeping interrupted-session recovery meaningful.
///
/// Not thread-safe: callers serialize `append` and `finish` (see `MicrophoneCaptureService`).
final class FragmentedAudioWriter: @unchecked Sendable {
    static let fragmentInterval = CMTime(seconds: 2, preferredTimescale: 600)

    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let monoFormat: AVAudioFormat
    private let formatDescription: CMAudioFormatDescription
    private var monoBuffer: AVAudioPCMBuffer?
    private var framesWritten: AVAudioFramePosition = 0
    private var started = false
    private var finished = false

    init(url: URL, sourceFormat: AVAudioFormat) throws {
        guard let monoFormat = AVAudioFormat(standardFormatWithSampleRate: sourceFormat.sampleRate, channels: 1) else {
            throw CaptureError.writerFailed(String(localized: "incompatible microphone format", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        var description: CMAudioFormatDescription?
        guard CMAudioFormatDescriptionCreate(
            allocator: kCFAllocatorDefault,
            asbd: monoFormat.streamDescription,
            layoutSize: 0,
            layout: nil,
            magicCookieSize: 0,
            magicCookie: nil,
            extensions: nil,
            formatDescriptionOut: &description
        ) == noErr, let description else {
            throw CaptureError.writerFailed(String(localized: "could not describe the audio format", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }

        try? FileManager.default.removeItem(at: url)
        let writer = try AVAssetWriter(outputURL: url, fileType: .m4a)
        writer.movieFragmentInterval = Self.fragmentInterval
        guard let settings = Self.outputSettings(sampleRate: monoFormat.sampleRate, writer: writer) else {
            throw CaptureError.writerFailed(String(localized: "the AAC encoder does not accept \(Int(monoFormat.sampleRate)) Hz", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: settings)
        input.expectsMediaDataInRealTime = true
        guard writer.canAdd(input) else { throw CaptureError.writerFailed(String(localized: "incompatible format", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) }
        writer.add(input)
        guard writer.startWriting() else {
            throw CaptureError.writerFailed(writer.error?.localizedDescription ?? String(localized: "unknown error", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }

        self.writer = writer
        self.input = input
        self.monoFormat = monoFormat
        self.formatDescription = description
    }

    /// Appends `buffer`, positioned by the frames already written so the file timeline stays
    /// gapless. Throws once the writer has failed (e.g. disk full) so the caller can surface it.
    func append(_ buffer: AVAudioPCMBuffer) throws {
        guard !finished, buffer.frameLength > 0 else { return }
        if writer.status == .failed {
            throw CaptureError.writerFailed(writer.error?.localizedDescription ?? String(localized: "unknown error", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        if !started {
            writer.startSession(atSourceTime: .zero)
            started = true
        }

        let mono = try monoCopy(of: buffer)
        let timestamp = CMTime(value: framesWritten, timescale: CMTimeScale(monoFormat.sampleRate))
        framesWritten += AVAudioFramePosition(mono.frameLength)
        // A real-time input that is momentarily not ready drops this buffer, exactly as the
        // system-audio writer does. `framesWritten` still advances so later audio keeps its time.
        guard input.isReadyForMoreMediaData else { return }

        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: CMTimeScale(monoFormat.sampleRate)),
            presentationTimeStamp: timestamp,
            decodeTimeStamp: .invalid
        )
        var sampleBuffer: CMSampleBuffer?
        guard CMSampleBufferCreate(
            allocator: kCFAllocatorDefault,
            dataBuffer: nil,
            dataReady: false,
            makeDataReadyCallback: nil,
            refcon: nil,
            formatDescription: formatDescription,
            sampleCount: CMItemCount(mono.frameLength),
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleSizeEntryCount: 0,
            sampleSizeArray: nil,
            sampleBufferOut: &sampleBuffer
        ) == noErr, let sampleBuffer,
        CMSampleBufferSetDataBufferFromAudioBufferList(
            sampleBuffer,
            blockBufferAllocator: kCFAllocatorDefault,
            blockBufferMemoryAllocator: kCFAllocatorDefault,
            flags: 0,
            bufferList: mono.audioBufferList
        ) == noErr else {
            throw CaptureError.writerFailed(String(localized: "could not prepare microphone audio", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        guard input.append(sampleBuffer) else {
            throw CaptureError.writerFailed(writer.error?.localizedDescription ?? String(localized: "unknown error", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
    }

    func finish() async {
        guard !finished else { return }
        finished = true
        guard started, writer.status == .writing else {
            writer.cancelWriting()
            return
        }
        input.markAsFinished()
        await writer.finishWriting()
    }

    /// Speech only needs one channel; multi-channel interfaces are reduced to their first
    /// channel (the same one the level meter reads) instead of being encoded in full.
    private func monoCopy(of buffer: AVAudioPCMBuffer) throws -> AVAudioPCMBuffer {
        if buffer.format.channelCount == 1, buffer.format.commonFormat == .pcmFormatFloat32,
           !buffer.format.isInterleaved {
            return buffer
        }
        guard let source = buffer.floatChannelData else {
            throw CaptureError.writerFailed(String(localized: "incompatible microphone format", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        if monoBuffer == nil || monoBuffer!.frameCapacity < buffer.frameLength {
            monoBuffer = AVAudioPCMBuffer(pcmFormat: monoFormat, frameCapacity: buffer.frameLength)
        }
        guard let monoBuffer, let destination = monoBuffer.floatChannelData else {
            throw CaptureError.writerFailed(String(localized: "could not allocate audio memory", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        let stride = buffer.stride
        for frame in 0..<Int(buffer.frameLength) {
            destination[0][frame] = source[0][frame * stride]
        }
        monoBuffer.frameLength = buffer.frameLength
        return monoBuffer
    }

    private static func outputSettings(sampleRate: Double, writer: AVAssetWriter) -> [String: Any]? {
        let encoderRate = min(sampleRate, 48_000)
        let base: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: encoderRate,
            AVNumberOfChannelsKey: 1
        ]
        // Low-rate inputs (e.g. Bluetooth headsets at 16 kHz) cap the AAC bit rate below 64 kbps.
        for bitRate in [64_000, 48_000, 32_000, 24_000] {
            var settings = base
            settings[AVEncoderBitRateKey] = bitRate
            if writer.canApply(outputSettings: settings, forMediaType: .audio) { return settings }
        }
        return writer.canApply(outputSettings: base, forMediaType: .audio) ? base : nil
    }
}
