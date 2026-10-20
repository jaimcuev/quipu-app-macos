import AVFoundation
import Foundation

struct AudioPreparationService: Sendable {
    enum PreparationError: LocalizedError {
        case noFrames
        case renderingFailed

        var errorDescription: String? {
            switch self {
            case .noFrames: String(localized: "El archivo de audio está vacío.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .renderingFailed: String(localized: "No se pudo convertir el audio al formato requerido por Whisper.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            }
        }
    }

    /// Converts any AVFoundation-readable source into 16 kHz mono PCM WAV.
    func prepare(inputURL: URL, outputURL: URL) throws {
        let inputFile = try AVAudioFile(forReading: inputURL)
        guard inputFile.length > 0 else { throw PreparationError.noFrames }

        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: inputFile.processingFormat)

        guard let renderingFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 16_000,
            channels: 1,
            interleaved: false
        ) else { throw PreparationError.renderingFailed }

        try engine.enableManualRenderingMode(
            .offline,
            format: renderingFormat,
            maximumFrameCount: 4_096
        )

        let wavSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        let outputFile = try AVAudioFile(
            forWriting: outputURL,
            settings: wavSettings,
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: engine.manualRenderingFormat,
            frameCapacity: engine.manualRenderingMaximumFrameCount
        ) else { throw PreparationError.renderingFailed }

        let expectedFrames = AVAudioFramePosition(
            ceil(Double(inputFile.length) * 16_000 / inputFile.processingFormat.sampleRate)
        )
        player.scheduleFile(inputFile, at: nil)
        try engine.start()
        player.play()

        var consecutiveEmptyRenders = 0
        while engine.manualRenderingSampleTime < expectedFrames {
            let remaining = expectedFrames - engine.manualRenderingSampleTime
            let frames = AVAudioFrameCount(min(Int64(engine.manualRenderingMaximumFrameCount), remaining))
            let status = try engine.renderOffline(frames, to: buffer)
            switch status {
            case .success:
                consecutiveEmptyRenders = 0
                try outputFile.write(from: buffer)
            case .insufficientDataFromInputNode, .cannotDoInCurrentContext:
                consecutiveEmptyRenders += 1
                if consecutiveEmptyRenders > 100 { throw PreparationError.renderingFailed }
            case .error:
                throw PreparationError.renderingFailed
            @unknown default:
                throw PreparationError.renderingFailed
            }
        }

        player.stop()
        engine.stop()
        engine.disableManualRenderingMode()
    }
}
