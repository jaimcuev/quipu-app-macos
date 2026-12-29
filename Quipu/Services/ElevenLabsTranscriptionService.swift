import Foundation

enum ElevenLabsAPI {
    static let apiKeyAccount = ProviderCredentials.elevenLabs.account

    static var isConfigured: Bool {
        ProviderCredentials.elevenLabs.isConfigured()
    }

    /// The key saved in Settings, or the environment variable when Quipu is launched from a
    /// terminal that exports it (for development).
    static func apiKey(keychain: KeychainService = KeychainService()) -> String? {
        ProviderCredentials.elevenLabs.value(keychain: keychain)
    }

    enum Failure: LocalizedError {
        case missingAPIKey
        case invalidAPIKey
        case http(status: Int, detail: String)
        case invalidResponse
        case noAudio

        var errorDescription: String? {
            switch self {
            case .missingAPIKey:
                String(localized: "Falta la API key de ElevenLabs. Agrégala en Ajustes → Transcripción.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .invalidAPIKey:
                String(localized: "ElevenLabs rechazó la API key. Revísala en Ajustes → Transcripción.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .http(let status, let detail):
                String(localized: "ElevenLabs respondió con error \(status): \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .invalidResponse:
                String(localized: "ElevenLabs devolvió una respuesta que Quipu no pudo interpretar.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .noAudio:
                String(localized: "La sesión no contiene audio válido para transcribir.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            }
        }
    }

    /// Error bodies come as `{"detail": {"message": …}}`, `{"detail": "…"}` or a 422 list.
    static func errorDetail(from data: Data) -> String {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return String(decoding: data.prefix(500), as: UTF8.self)
        }
        if let detail = object["detail"] as? [String: Any] {
            return (detail["message"] as? String) ?? (detail["status"] as? String) ?? "\(detail)"
        }
        if let detail = object["detail"] as? String { return detail }
        if let detail = object["detail"] as? [[String: Any]] {
            return detail.compactMap { $0["msg"] as? String }.joined(separator: "; ")
        }
        return (object["message"] as? String) ?? (object["error"] as? String) ?? "error desconocido"
    }
}

/// One token of a Scribe transcript, shared by the file and the realtime APIs.
struct ScribeWord: Decodable, Sendable, Equatable {
    var text: String
    var start: Double?
    var end: Double?
    /// `word`, `spacing` or `audio_event`; realtime messages may omit it.
    var type: String?
    var speakerID: String?

    enum CodingKeys: String, CodingKey {
        case text, start, end, type
        case speakerID = "speaker_id"
    }
}

/// Groups Scribe's word list into transcript segments the way the rest of Quipu expects them:
/// one speaker per segment, split on long pauses and, in long monologues, at sentence ends.
enum ScribeSegmentBuilder {
    static let pauseThreshold: TimeInterval = 1.2
    static let softMaxDuration: TimeInterval = 20
    static let hardMaxDuration: TimeInterval = 40

    static func segments(
        from words: [ScribeWord],
        offset: TimeInterval = 0,
        speakerName: (String?) -> String
    ) -> [TranscriptSegment] {
        var result: [TranscriptSegment] = []
        var text = ""
        var start: TimeInterval?
        var end: TimeInterval = 0
        var speaker = ""

        func flush() {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if let start, !trimmed.isEmpty {
                result.append(TranscriptSegment(
                    startTime: offset + start,
                    endTime: offset + max(start, end),
                    speaker: speaker,
                    text: trimmed
                ))
            }
            text = ""
            start = nil
        }

        for word in words {
            if word.type == "spacing" {
                if start != nil { text += word.text }
                continue
            }
            let wordStart = word.start ?? end
            let wordEnd = word.end ?? wordStart
            let wordSpeaker = speakerName(word.speakerID)
            if let segmentStart = start {
                let duration = wordEnd - segmentStart
                let endsSentence = text.trimmingCharacters(in: .whitespaces).last.map { ".?!…".contains($0) } ?? false
                if wordSpeaker != speaker ||
                    wordStart - end > pauseThreshold ||
                    duration > hardMaxDuration ||
                    (duration > softMaxDuration && endsSentence) {
                    flush()
                }
            }
            if start == nil {
                start = wordStart
                speaker = wordSpeaker
            } else if !text.isEmpty, !text.hasSuffix(" "), word.type == "audio_event" {
                text += " "
            }
            text += word.text
            end = max(end, wordEnd)
        }
        flush()
        return result
    }

    /// `speaker_0`, `speaker_1`… → `Speaker 1`, `Speaker 2`… in order of appearance, the
    /// labels speaker identification and the speaker manager already understand.
    static func speakerNamer(defaultSpeaker: String, diarized: Bool) -> (String?) -> String {
        guard diarized else { return { _ in defaultSpeaker } }
        var names: [String: String] = [:]
        return { id in
            guard let id else { return defaultSpeaker }
            if let name = names[id] { return name }
            let name = TranscriptSpeaker.generic(names.count + 1)
            names[id] = name
            return name
        }
    }
}

/// Batch transcription of the recorded files with ElevenLabs Scribe v3. Each source is
/// uploaded separately so the microphone stays "You" and the system audio is diarized.
struct ElevenLabsTranscriptionService: TranscriptionService {
    var apiKey: String?
    var language: TranscriptionLanguage
    var keyterms: [String] = TermDictionaryStore().seededKeyterms(live: false)
    var endpoint = URL(string: "https://api.elevenlabs.io/v1/speech-to-text")!
    static let model = "scribe_v3"

    private struct Response: Decodable {
        var words: [ScribeWord]
    }

    func transcribe(microphoneURL: URL?, systemAudioURL: URL?, duration: TimeInterval) async throws -> MeetingTranscript {
        guard let apiKey, !apiKey.isEmpty else { throw ElevenLabsAPI.Failure.missingAPIKey }
        let sources: [(URL?, String, Bool)] = [
            (microphoneURL, TranscriptSpeaker.microphone, false),
            (systemAudioURL, TranscriptSpeaker.generic(1), true)
        ]
        var segments: [TranscriptSegment] = []
        var processed = 0
        for (url, speaker, diarize) in sources {
            guard let url, FileManager.default.fileExists(atPath: url.path) else { continue }
            let words = try await transcribe(fileURL: url, apiKey: apiKey, diarize: diarize)
            segments += ScribeSegmentBuilder.segments(
                from: words,
                speakerName: ScribeSegmentBuilder.speakerNamer(defaultSpeaker: speaker, diarized: diarize)
            )
            processed += 1
        }
        guard processed > 0 else { throw ElevenLabsAPI.Failure.noAudio }
        return MeetingTranscript(
            segments: segments.sorted { lhs, rhs in
                if lhs.startTime == rhs.startTime { return lhs.speaker < rhs.speaker }
                return lhs.startTime < rhs.startTime
            },
            engine: TranscriptionProvider.elevenLabs.batchModelName
        )
    }

    private func transcribe(fileURL: URL, apiKey: String, diarize: Bool) async throws -> [ScribeWord] {
        var fields = [
            ("model_id", Self.model),
            ("timestamps_granularity", "word"),
            ("tag_audio_events", "false"),
            ("diarize", diarize ? "true" : "false")
        ]
        if let code = language.code { fields.append(("language_code", code)) }
        let terms = keyterms.isEmpty ? TermDictionaryStore().seededKeyterms(live: false) : keyterms
        for term in terms { fields.append(("keyterms", term)) }

        let boundary = "QuipuBoundary-\(UUID().uuidString)"
        let bodyURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("quipu-elevenlabs-\(UUID().uuidString).multipart")
        defer { try? FileManager.default.removeItem(at: bodyURL) }
        // Recordings can be hundreds of megabytes; stream the body to disk instead of memory.
        try await Task.detached(priority: .userInitiated) {
            try Self.writeMultipartBody(to: bodyURL, boundary: boundary, fields: fields, fileURL: fileURL)
            try LocalProcessSecurity.restrictExistingFile(at: bodyURL)
        }.value

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 1_800
        request.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        let (data, response) = try await URLSession.shared.upload(for: request, fromFile: bodyURL)
        guard let http = response as? HTTPURLResponse else { throw ElevenLabsAPI.Failure.invalidResponse }
        guard http.statusCode == 200 else {
            if http.statusCode == 401 { throw ElevenLabsAPI.Failure.invalidAPIKey }
            throw ElevenLabsAPI.Failure.http(status: http.statusCode, detail: ElevenLabsAPI.errorDetail(from: data))
        }
        guard let decoded = try? JSONDecoder().decode(Response.self, from: data) else {
            throw ElevenLabsAPI.Failure.invalidResponse
        }
        return decoded.words
    }

    private static func writeMultipartBody(
        to bodyURL: URL,
        boundary: String,
        fields: [(String, String)],
        fileURL: URL
    ) throws {
        try LocalProcessSecurity.createPrivateFile(at: bodyURL)
        let output = try FileHandle(forWritingTo: bodyURL)
        defer { try? output.close() }
        var header = ""
        for (name, value) in fields {
            header += "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n"
        }
        header += "--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(fileURL.lastPathComponent)\"\r\n"
        header += "Content-Type: application/octet-stream\r\n\r\n"
        try output.write(contentsOf: Data(header.utf8))

        let input = try FileHandle(forReadingFrom: fileURL)
        defer { try? input.close() }
        while let chunk = try input.read(upToCount: 1 << 20), !chunk.isEmpty {
            try output.write(contentsOf: chunk)
        }
        try output.write(contentsOf: Data("\r\n--\(boundary)--\r\n".utf8))
    }
}
