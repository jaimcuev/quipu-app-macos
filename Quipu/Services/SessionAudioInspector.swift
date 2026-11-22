import AVFoundation
import Foundation

/// Inspects saved recordings and selects the usable tracks for a processing request.
struct SessionAudioInspector {
    enum Failure: LocalizedError {
        case noUsableAudio

        var errorDescription: String? {
            String(localized: "No se encontró ninguna pista de audio válida. Revisa los archivos de la sesión antes de reintentar.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }

    struct Selection {
        let microphone: URL?
        let systemAudio: URL?
    }

    func duration(at url: URL) async -> TimeInterval {
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration), duration.isNumeric else { return 0 }
        return max(0, duration.seconds)
    }

    func existingAudioURL(named fileName: String?, in folder: URL) -> URL? {
        guard let fileName else { return nil }
        let url = folder.appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func validate(in folder: URL, fileNames: [String?]) async -> [AudioFileValidation] {
        var results: [AudioFileValidation] = []
        for fileName in fileNames.compactMap({ $0 }) {
            let url = folder.appendingPathComponent(fileName)
            guard FileManager.default.fileExists(atPath: url.path) else {
                results.append(AudioFileValidation(fileName: fileName, status: .missing, duration: nil, byteCount: nil))
                continue
            }
            let byteCount = ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? NSNumber)?.int64Value
            guard (byteCount ?? 0) > 0 else {
                results.append(AudioFileValidation(fileName: fileName, status: .empty, duration: nil, byteCount: byteCount))
                continue
            }
            let duration = await duration(at: url)
            let status: AudioFileValidationStatus = duration > 0 ? .valid : .unreadable
            results.append(AudioFileValidation(fileName: fileName, status: status, duration: duration > 0 ? duration : nil, byteCount: byteCount))
        }
        return results
    }

    func select(session: MeetingSession, folder: URL, validations: [AudioFileValidation], mode: TranscriptSourceMode) throws -> Selection {
        func usable(_ fileName: String?) -> URL? {
            guard let fileName, validations.first(where: { $0.fileName == fileName })?.status.isUsable == true else { return nil }
            return folder.appendingPathComponent(fileName)
        }
        let microphone = mode == .systemOnly ? nil : usable(session.microphoneFileName)
        let systemAudio = mode == .microphoneOnly ? nil : usable(session.systemAudioFileName)
        guard microphone != nil || systemAudio != nil else { throw Failure.noUsableAudio }
        return Selection(microphone: microphone, systemAudio: systemAudio)
    }
}
