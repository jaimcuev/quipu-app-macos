import AVFoundation
import Accelerate
import Foundation

final class MicrophoneCaptureService: AudioCaptureService, @unchecked Sendable {
    var levelHandler: (@Sendable (Float) -> Void)?
    var failureHandler: (@Sendable (String) -> Void)?

    private let engine = AVAudioEngine()
    // `audioWriter` is written from the real-time audio tap callback (its own internal thread)
    // while `startRecording`/`stopRecording` set/clear it from the caller's context. Without
    // this lock those two could race (e.g. a write landing on a just-nilled file right as
    // `stopRecording` runs), risking a crash or a corrupted tail on the recording.
    private let audioFileLock = NSLock()
    private var audioWriter: FragmentedAudioWriter?
    private var hasReportedWriteFailure = false
    private let muteLock = NSLock()
    private var muted = false

    func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .audio)
        default:
            return false
        }
    }

    func startRecording(to url: URL) async throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw CaptureError.microphoneUnavailable
        }

        let writer = try FragmentedAudioWriter(url: url, sourceFormat: format)
        setAudioWriter(writer)
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1_024, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            let isMuted = self.isMuted
            if isMuted {
                for audioBuffer in UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList) {
                    if let data = audioBuffer.mData {
                        memset(data, 0, Int(audioBuffer.mDataByteSize))
                    }
                }
            }
            self.write(buffer)
            self.levelHandler?(isMuted ? 0 : Self.level(from: buffer))
        }
        engine.prepare()
        try engine.start()
    }

    func stopRecording() async {
        guard engine.isRunning else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        let writer = setAudioWriter(nil)
        await writer?.finish()
        levelHandler?(0)
    }

    func setMuted(_ muted: Bool) async {
        setMuteFlag(muted)
        if muted { levelHandler?(0) }
    }

    private func setMuteFlag(_ muted: Bool) {
        muteLock.lock()
        self.muted = muted
        muteLock.unlock()
    }

    private var isMuted: Bool {
        muteLock.lock()
        defer { muteLock.unlock() }
        return muted
    }

    @discardableResult
    private func setAudioWriter(_ writer: FragmentedAudioWriter?) -> FragmentedAudioWriter? {
        audioFileLock.lock()
        defer { audioFileLock.unlock() }
        let previous = audioWriter
        audioWriter = writer
        hasReportedWriteFailure = false
        return previous
    }

    /// A failed write (typically a full disk) used to be dropped with `try?`, silently losing
    /// the rest of the meeting. Report the first failure so the UI can warn while recording.
    private func write(_ buffer: AVAudioPCMBuffer) {
        audioFileLock.lock()
        defer { audioFileLock.unlock() }
        do {
            try audioWriter?.append(buffer)
        } catch {
            guard !hasReportedWriteFailure else { return }
            hasReportedWriteFailure = true
            failureHandler?(error.localizedDescription)
        }
    }

    private static func level(from buffer: AVAudioPCMBuffer) -> Float {
        guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { return 0 }
        let samples = channels[0]
        var rms: Float = 0
        vDSP_rmsqv(samples, 1, &rms, vDSP_Length(buffer.frameLength))
        return min(1, max(0, (20 * log10(max(rms, 0.000_001)) + 60) / 60))
    }
}

enum CaptureError: LocalizedError {
    case microphoneUnavailable
    case screenRecordingDenied
    case displayUnavailable
    case writerFailed(String)

    var errorDescription: String? {
        switch self {
        case .microphoneUnavailable:
            "No se encontró una entrada de micrófono disponible."
        case .screenRecordingDenied:
            "Quipu necesita permiso de grabación de pantalla para capturar el audio del sistema."
        case .displayUnavailable:
            "No se encontró una pantalla disponible para iniciar la captura."
        case .writerFailed(let reason):
            "No se pudo guardar el audio del sistema: \(reason)"
        }
    }
}
