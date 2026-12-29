@preconcurrency import AVFoundation
import Accelerate
import CoreGraphics
import Foundation
@preconcurrency import ScreenCaptureKit

final class SystemAudioCaptureService: AudioCaptureService, @unchecked Sendable {
    var levelHandler: (@Sendable (Float) -> Void)?
    var failureHandler: (@Sendable (String) -> Void)?
    var bufferHandler: (@Sendable (AVAudioPCMBuffer) -> Void)?

    private var stream: SCStream?
    private var output: SystemAudioStreamOutput?

    func requestPermission() async -> Bool {
        CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess()
    }

    func startRecording(to url: URL) async throws {
        guard CGPreflightScreenCaptureAccess() else {
            throw CaptureError.screenRecordingDenied
        }

        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first else { throw CaptureError.displayUnavailable }
        let ownBundleID = Bundle.main.bundleIdentifier
        let excluded = content.applications.filter { $0.bundleIdentifier == ownBundleID }
        let filter = SCContentFilter(display: display, excludingApplications: excluded, exceptingWindows: [])

        let configuration = SCStreamConfiguration()
        configuration.width = 2
        configuration.height = 2
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        configuration.showsCursor = false
        configuration.capturesAudio = true
        configuration.sampleRate = 48_000
        configuration.channelCount = 2
        configuration.excludesCurrentProcessAudio = true

        let output = try SystemAudioStreamOutput(
            url: url,
            levelHandler: levelHandler,
            failureHandler: failureHandler,
            bufferHandler: bufferHandler
        )
        let stream = SCStream(filter: filter, configuration: configuration, delegate: output)
        try stream.addStreamOutput(output, type: .audio, sampleHandlerQueue: output.queue)
        self.output = output
        self.stream = stream
        try await stream.startCapture()
    }

    func stopRecording() async {
        if let stream {
            try? await stream.stopCapture()
        }
        await output?.finish()
        stream = nil
        output = nil
        levelHandler?(0)
    }

    func setMuted(_ muted: Bool) async {
        await output?.setMuted(muted)
        if muted { levelHandler?(0) }
    }
}

private final class SystemAudioStreamOutput: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "com.morph.Quipu.system-audio")

    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let levelHandler: (@Sendable (Float) -> Void)?
    private let failureHandler: (@Sendable (String) -> Void)?
    private let bufferHandler: (@Sendable (AVAudioPCMBuffer) -> Void)?
    private var hasReportedFailure = false
    private var started = false
    private var finished = false
    private var muted = false

    init(
        url: URL,
        levelHandler: (@Sendable (Float) -> Void)?,
        failureHandler: (@Sendable (String) -> Void)?,
        bufferHandler: (@Sendable (AVAudioPCMBuffer) -> Void)?
    ) throws {
        self.levelHandler = levelHandler
        self.failureHandler = failureHandler
        self.bufferHandler = bufferHandler
        self.writer = try AVAssetWriter(outputURL: url, fileType: .m4a)
        // Without fragments the moov atom is only written by `finishWriting`, so a crash or
        // force quit left an unreadable file. Fragmenting loses at most the last interval.
        writer.movieFragmentInterval = FragmentedAudioWriter.fragmentInterval
        self.input = AVAssetWriterInput(
            mediaType: .audio,
            outputSettings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 48_000,
                AVNumberOfChannelsKey: 2,
                AVEncoderBitRateKey: 192_000
            ]
        )
        input.expectsMediaDataInRealTime = true
        guard writer.canAdd(input) else { throw CaptureError.writerFailed(String(localized: "incompatible format", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) }
        writer.add(input)
        guard writer.startWriting() else {
            throw CaptureError.writerFailed(writer.error?.localizedDescription ?? String(localized: "unknown error", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, sampleBuffer.isValid, !finished else { return }
        if !started {
            writer.startSession(atSourceTime: sampleBuffer.presentationTimeStamp)
            started = true
        }
        if !muted && input.isReadyForMoreMediaData, !input.append(sampleBuffer), !hasReportedFailure {
            hasReportedFailure = true
            failureHandler?(CaptureError.writerFailed(writer.error?.localizedDescription ?? String(localized: "unknown error", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).localizedDescription)
        }
        forward(sampleBuffer)
        levelHandler?(muted ? 0 : Self.audioLevel(sampleBuffer))
    }

    /// Hands the live signal to `bufferHandler` as PCM, as silence while muted so a consumer's
    /// clock keeps matching the recorded file.
    private func forward(_ sampleBuffer: CMSampleBuffer) {
        guard let bufferHandler,
              let description = sampleBuffer.formatDescription,
              case let format = AVAudioFormat(cmAudioFormatDescription: description),
              case let frames = AVAudioFrameCount(sampleBuffer.numSamples), frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)
        else { return }
        buffer.frameLength = frames
        let audioBuffers = UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList)
        if muted {
            for audioBuffer in audioBuffers {
                if let data = audioBuffer.mData { memset(data, 0, Int(audioBuffer.mDataByteSize)) }
            }
        } else {
            guard CMSampleBufferCopyPCMDataIntoAudioBufferList(
                sampleBuffer,
                at: 0,
                frameCount: Int32(frames),
                into: buffer.mutableAudioBufferList
            ) == noErr else { return }
        }
        bufferHandler(buffer)
    }

    func stream(_ stream: SCStream, didStopWithError error: any Error) {
        // SCStreamDelegate callbacks aren't guaranteed to run on `queue`, but `started`/
        // `finished` are only safe to mutate there (the sample-buffer callback already runs on
        // `queue`) — dispatching here avoids a data race between the two.
        queue.async { [self] in finishOnQueue() }
    }

    func finish() async {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                finishOnQueue {
                    continuation.resume()
                }
            }
        }
    }

    func setMuted(_ muted: Bool) async {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                self.muted = muted
                continuation.resume()
            }
        }
    }

    private func finishOnQueue(completion: (@Sendable () -> Void)? = nil) {
        guard !finished else {
            completion?()
            return
        }
        finished = true
        input.markAsFinished()
        writer.finishWriting { completion?() }
    }

    private static func audioLevel(_ sampleBuffer: CMSampleBuffer) -> Float {
        guard let formatDescription = CMSampleBufferGetFormatDescription(sampleBuffer),
              let streamDescription = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription)?.pointee,
              streamDescription.mFormatID == kAudioFormatLinearPCM,
              streamDescription.mBitsPerChannel == 32,
              streamDescription.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer)
        else { return 0 }

        var byteCount = 0
        var dataPointer: UnsafeMutablePointer<Int8>?
        guard CMBlockBufferGetDataPointer(
            blockBuffer,
            atOffset: 0,
            lengthAtOffsetOut: nil,
            totalLengthOut: &byteCount,
            dataPointerOut: &dataPointer
        ) == noErr,
        let dataPointer,
        byteCount >= MemoryLayout<Float>.size
        else { return 0 }

        let samples = UnsafeRawPointer(dataPointer).assumingMemoryBound(to: Float.self)
        let sampleCount = byteCount / MemoryLayout<Float>.size
        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(sampleCount))
        return min(1, max(0, (20 * log10(max(rms, 0.000_001)) + 60) / 60))
    }
}
