import Foundation

/// A speech-to-text vendor. Each one declares which modes it supports: transcribing the
/// recorded files after the meeting (batch), streaming while recording (live), or both.
enum TranscriptionProvider: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    case whisperLocal
    case elevenLabs

    var id: Self { self }

    /// Who receives the audio, for privacy notices.
    var vendorName: String {
        switch self {
        case .whisperLocal: "whisper.cpp"
        case .elevenLabs: "ElevenLabs"
        }
    }

    /// The vendor's official name for the model that transcribes recorded files.
    var batchModelName: String {
        switch self {
        case .whisperLocal: String(localized: "Whisper local (whisper.cpp)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .elevenLabs: "ElevenLabs Scribe v2"
        }
    }

    /// The vendor's official name for its streaming model, if it has one.
    var liveModelName: String? {
        switch self {
        case .whisperLocal: nil
        case .elevenLabs: "ElevenLabs Scribe v2 Realtime"
        }
    }

    var supportsBatch: Bool { true }

    var supportsLive: Bool { liveModelName != nil }

    /// Audio leaves this Mac. The UI states it wherever a recording is started or configured.
    var isCloud: Bool {
        switch self {
        case .whisperLocal: false
        case .elevenLabs: true
        }
    }

    static var batchProviders: [Self] { allCases.filter(\.supportsBatch) }
    static var liveProviders: [Self] { allCases.filter(\.supportsLive) }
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
    var transcriptionLanguage: TranscriptionLanguage = .spanish
    var keepAudioAfterProcessing: Bool = true
}
