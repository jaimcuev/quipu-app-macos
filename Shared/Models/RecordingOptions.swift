import Foundation

/// Stable provider identifier. Unknown identifiers remain readable when a session is opened
/// by an older version of Quipu; availability is resolved by the macOS adapter catalog.
struct TranscriptionProvider: RawRepresentable, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    let rawValue: String
    init?(rawValue: String) { self.rawValue = rawValue }

    static let whisperLocal = Self(rawValue: "whisperLocal")!
    static let elevenLabs = Self(rawValue: "elevenLabs")!
    static func unavailable(_ id: String) -> Self { Self(rawValue: id)! }

    struct Description {
        let id: TranscriptionProvider
        let vendorName: String
        let batchModelName: String?
        let liveModelName: String?
        let isCloud: Bool
    }

    /// A single shared declaration drives provider labels, privacy notices, and mode pickers.
    /// Batch and live are independent capabilities: either model name may be absent.
    static var descriptions: [Description] {
        [
            Description(id: .whisperLocal, vendorName: "whisper.cpp",
                        batchModelName: String(localized: "Whisper local (whisper.cpp)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                        liveModelName: nil, isCloud: false),
            Description(id: .elevenLabs, vendorName: "ElevenLabs", batchModelName: "ElevenLabs Scribe v2",
                        liveModelName: "ElevenLabs Scribe v2 Realtime", isCloud: true)
        ]
    }

    static var allCases: [Self] { descriptions.map(\.id) }
    private var description: Description? { Self.descriptions.first { $0.id == self } }
    var id: Self { self }
    var vendorName: String { description?.vendorName ?? rawValue }
    var batchModelName: String { description?.batchModelName ?? rawValue }
    var liveModelName: String? { description?.liveModelName }
    var supportsBatch: Bool { description?.batchModelName != nil }
    var supportsLive: Bool { description?.liveModelName != nil }
    /// Treat unknown providers conservatively when displaying privacy information.
    var isCloud: Bool { description?.isCloud ?? true }
    static var batchProviders: [Self] { allCases.filter(\.supportsBatch) }
    static var liveProviders: [Self] { allCases.filter(\.supportsLive) }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        self = Self(rawValue: try container.decode(String.self))!
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// What happens to the live transcript when a recording stops.
enum LiveTranscriptFinalization: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    /// Keep the streamed transcript; only echo cleanup and speaker identification run.
    case useLive
    /// Transcribe the recorded files again with the batch provider, which is usually more
    /// accurate. The live transcript was only a preview.
    case reprocess

    var id: Self { self }

    var name: String {
        switch self {
        case .useLive: String(localized: "Usar la transcripción en vivo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .reprocess: String(localized: "Volver a transcribir con el motor final", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }
}

enum TranscriptionLanguage: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case spanish = "es"
    case english = "en"
    case automatic = ""

    var id: Self { self }

    var name: String {
        switch self {
        case .spanish: String(localized: "Español", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .english: String(localized: "Inglés", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .automatic: String(localized: "Detectar automáticamente", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }

    /// ISO 639-1 code to send to a provider, or `nil` to let it detect the language.
    var code: String? { rawValue.isEmpty ? nil : rawValue }
}

/// A snapshot attached to a recording. Editing settings later cannot change this session.
struct RecordingOptions: Codable, Hashable, Sendable {
    var transcriptionProvider: TranscriptionProvider = .whisperLocal
    var liveTranscriptionProvider: TranscriptionProvider?
    var liveTranscriptFinalization: LiveTranscriptFinalization = .useLive
    var transcriptionLanguage: TranscriptionLanguage = .english
    var keepAudioAfterProcessing: Bool = true
}
