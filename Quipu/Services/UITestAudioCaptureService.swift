#if DEBUG
import AVFoundation
import Foundation

/// Deterministic silent audio for UI tests; never requests device permissions or uses a mic.
final class UITestAudioCaptureService: AudioCaptureService, @unchecked Sendable {
    var levelHandler: (@Sendable (Float) -> Void)?
    var failureHandler: (@Sendable (String) -> Void)?
    var bufferHandler: (@Sendable (AVAudioPCMBuffer) -> Void)?

    func requestPermission() async -> Bool { true }
    func startRecording(to url: URL) async throws {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1600) else {
            throw CocoaError(.fileWriteUnknown)
        }
        buffer.frameLength = 1600
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        try file.write(from: buffer)
        bufferHandler?(buffer)
        levelHandler?(0)
    }
    func stopRecording() async { }
    func setMuted(_ muted: Bool) async { }
}
#endif
