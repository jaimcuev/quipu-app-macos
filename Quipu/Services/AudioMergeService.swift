import AVFoundation
import Foundation

/// Produces a new, normalized WAV by appending audio files in chronological order. The inputs
/// are read-only; callers retain the original recordings and can always process them separately.
struct AudioMergeService: Sendable {
    enum MergeError: LocalizedError {
        case noSources

        var errorDescription: String? {
            switch self {
            case .noSources: String(localized: "No hay archivos de audio disponibles para unir.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            }
        }
    }

    private let preparation = AudioPreparationService()

    func merge(_ inputURLs: [URL], outputURL: URL) throws {
        guard !inputURLs.isEmpty else { throw MergeError.noSources }
        let folder = outputURL.deletingLastPathComponent()
        let temporaryURLs = inputURLs.map { _ in
            folder.appendingPathComponent("merge-\(UUID().uuidString).wav")
        }
        defer { temporaryURLs.forEach { try? FileManager.default.removeItem(at: $0) } }

        for (inputURL, temporaryURL) in zip(inputURLs, temporaryURLs) {
            try preparation.prepare(inputURL: inputURL, outputURL: temporaryURL)
        }

        let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
        let output = try AVAudioFile(forWriting: outputURL, settings: format.settings)
        for temporaryURL in temporaryURLs {
            let input = try AVAudioFile(forReading: temporaryURL)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: 4_096) else { continue }
            while input.framePosition < input.length {
                let remaining = input.length - input.framePosition
                try input.read(into: buffer, frameCount: AVAudioFrameCount(min(4_096, remaining)))
                guard buffer.frameLength > 0 else { break }
                try output.write(from: buffer)
            }
        }
    }
}
