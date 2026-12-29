import Foundation

/// Stable provider identifier. Unknown identifiers remain readable when a session is opened
/// by an older version of Quipu; availability is resolved by the macOS adapter catalog.
struct TranscriptionProvider: RawRepresentable, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    let rawValue: String
    init?(rawValue: String) { self.rawValue = rawValue }

    static let whisperLocal = Self(rawValue: "whisperLocal")!
    static let appleSpeech = Self(rawValue: "appleSpeech")!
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
            Description(id: .appleSpeech, vendorName: "Apple",
                        batchModelName: String(localized: "Apple", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                        liveModelName: String(localized: "Apple", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                        isCloud: false),
            Description(id: .whisperLocal, vendorName: "Whisper",
                        batchModelName: String(localized: "Whisper", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                        liveModelName: nil, isCloud: false),
            Description(id: .elevenLabs, vendorName: "ElevenLabs", batchModelName: "ElevenLabs",
                        liveModelName: "ElevenLabs", isCloud: true)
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

/// Recognition language saved with a recording. Unknown codes remain readable so a later
/// version can add languages without breaking sessions written by this one.
struct TranscriptionLanguage: RawRepresentable, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    let rawValue: String
    init?(rawValue: String) { self.rawValue = rawValue }

    static let automatic = Self(rawValue: "")!
    static let english = Self(rawValue: "en")!
    static let spanish = Self(rawValue: "es")!
    static let portuguese = Self(rawValue: "pt")!
    static let french = Self(rawValue: "fr")!
    static let german = Self(rawValue: "de")!
    static let italian = Self(rawValue: "it")!
    static let dutch = Self(rawValue: "nl")!
    static let catalan = Self(rawValue: "ca")!
    static let japanese = Self(rawValue: "ja")!
    static let korean = Self(rawValue: "ko")!
    static let chinese = Self(rawValue: "zh")!
    static let hindi = Self(rawValue: "hi")!
    static let arabic = Self(rawValue: "ar")!
    static let russian = Self(rawValue: "ru")!
    static let polish = Self(rawValue: "pl")!
    static let turkish = Self(rawValue: "tr")!
    static let swedish = Self(rawValue: "sv")!
    static let indonesian = Self(rawValue: "id")!

    static var allCases: [Self] {
        [.automatic, .english, .spanish, .portuguese, .french, .german, .italian, .dutch,
         .catalan, .japanese, .korean, .chinese, .hindi, .arabic, .russian, .polish,
         .turkish, .swedish, .indonesian]
    }

    var id: Self { self }

    var name: String {
        switch rawValue {
        case "": String(localized: "Detectar automáticamente", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "en": String(localized: "Inglés", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "es": String(localized: "Español", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "pt": String(localized: "Portugués", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "fr": String(localized: "Francés", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "de": String(localized: "Alemán", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "it": String(localized: "Italiano", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "nl": String(localized: "Neerlandés", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "ca": String(localized: "Catalán", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "ja": String(localized: "Japonés", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "ko": String(localized: "Coreano", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "zh": String(localized: "Chino", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "hi": String(localized: "Hindi", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "ar": String(localized: "Árabe", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "ru": String(localized: "Ruso", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "pl": String(localized: "Polaco", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "tr": String(localized: "Turco", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "sv": String(localized: "Sueco", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case "id": String(localized: "Indonesio", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        default: rawValue
        }
    }

    /// ISO 639-1 code to send to a provider, or `nil` to let it detect the language.
    var code: String? { rawValue.isEmpty ? nil : rawValue }

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.rawValue = try container.decode(String.self)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// A snapshot attached to a recording. Editing settings later cannot change this session.
struct RecordingOptions: Codable, Hashable, Sendable {
    var transcriptionProvider: TranscriptionProvider = .whisperLocal
    var liveTranscriptionProvider: TranscriptionProvider?
    var liveTranscriptFinalization: LiveTranscriptFinalization = .useLive
    var transcriptionLanguage: TranscriptionLanguage = .english
    var keepAudioAfterProcessing: Bool = true
}
