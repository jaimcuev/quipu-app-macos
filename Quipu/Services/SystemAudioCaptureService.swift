@preconcurrency import AVFoundation
import CoreGraphics
import Foundation
@preconcurrency import ScreenCaptureKit

final class SystemAudioCaptureService: AudioCaptureService, @unchecked Sendable {
    var levelHandler: (@Sendable (Float) -> Void)?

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

        let output = try SystemAudioStreamOutput(url: url, levelHandler: levelHandler)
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
    private var started = false
    private var finished = false
    private var muted = false

    init(url: URL, levelHandler: (@Sendable (Float) -> Void)?) throws {
        self.levelHandler = levelHandler
        self.writer = try AVAssetWriter(outputURL: url, fileType: .m4a)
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
        guard writer.canAdd(input) else { throw CaptureError.writerFailed("formato no compatible") }
        writer.add(input)
        guard writer.startWriting() else {
            throw CaptureError.writerFailed(writer.error?.localizedDescription ?? "error desconocido")
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, sampleBuffer.isValid, !finished else { return }
        if !started {
            writer.startSession(atSourceTime: sampleBuffer.presentationTimeStamp)
            started = true
        }
        if !muted && input.isReadyForMoreMediaData {
            input.append(sampleBuffer)
        }
        levelHandler?(muted ? 0 : Self.audioLevel(sampleBuffer))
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
        var sum: Float = 0
        for index in 0 ..< sampleCount {
            let sample = samples[index]
            sum += sample * sample
        }
        let rms = sqrt(sum / Float(sampleCount))
        return min(1, max(0, (20 * log10(max(rms, 0.000_001)) + 60) / 60))
    }
}
