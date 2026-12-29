import Foundation

/// Local vocabulary that improves names, products, and acronyms in transcripts.
/// Manual terms stay under the user's control; seeded terms come from people and projects.
struct TermDictionary: Codable, Hashable, Sendable {
    var manualTerms: [String]
    var includePeopleAndProjects: Bool

    init(manualTerms: [String] = [], includePeopleAndProjects: Bool = true) {
        self.manualTerms = manualTerms
        self.includePeopleAndProjects = includePeopleAndProjects
    }
}

struct TermDictionaryStore {
    static let batchLimit = 1_000
    static let liveLimit = 100
    static let liveCharacterLimit = 1_000
    /// whisper.cpp accepts at most n_text_ctx/2 prompt tokens. 800 characters stays inside that budget.
    static let whisperPromptCharacterLimit = 800
    static let termCharacterLimit = 50
    static let termWordLimit = 5

    private let url: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(url: URL? = nil, fileManager: FileManager = .default) {
        if let url {
            self.url = url
        } else {
            let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL.applicationSupportDirectory
            self.url = support.appendingPathComponent("Quipu/term-dictionary.json")
        }
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }

    func load() -> TermDictionary {
        (try? Data(contentsOf: url)).flatMap { try? decoder.decode(TermDictionary.self, from: $0) } ?? TermDictionary()
    }

    func persist(_ dictionary: TermDictionary) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(dictionary).write(to: url, options: .atomic)
    }

    /// Loads people and projects from the same local stores the rest of Quipu uses.
    func seededKeyterms(live: Bool, participants: [String] = []) -> [String] {
        keyterms(
            dictionary: load(),
            people: OrganizationDirectoryStore().load().values.flatMap(\.people),
            projects: ProjectStore().load(),
            participants: participants,
            live: live
        )
    }

    /// Terms ready for a cloud provider. Live requests use the tighter ElevenLabs limits.
    func keyterms(
        dictionary: TermDictionary = TermDictionaryStore().load(),
        people: [OrganizationPerson] = [],
        projects: [MeetingProject] = [],
        participants: [String] = [],
        live: Bool
    ) -> [String] {
        var seen = Set<String>()
        var terms: [String] = []
        func append(_ raw: String) {
            guard let term = Self.normalized(raw), seen.insert(term.lowercased()).inserted else { return }
            terms.append(term)
        }
        dictionary.manualTerms.forEach(append)
        if dictionary.includePeopleAndProjects {
            people.map(\.name).forEach(append)
            projects.map(\.name).forEach(append)
            projects.compactMap(\.clientName).forEach(append)
            participants.forEach(append)
        }
        if live {
            var clipped: [String] = []
            var characters = 0
            for term in terms.prefix(Self.liveLimit) {
                if characters + term.count > Self.liveCharacterLimit { break }
                clipped.append(term)
                characters += term.count
            }
            return clipped
        }
        return Array(terms.prefix(Self.batchLimit))
    }

    /// Initial prompt for local Whisper. Empty when there is nothing useful to bias.
    func whisperPrompt(terms: [String], limit: Int = TermDictionaryStore.whisperPromptCharacterLimit) -> String? {
        var parts: [String] = []
        var used = "Glossary: ".count
        for term in terms {
            guard let normalized = Self.normalized(term) else { continue }
            let extra = (parts.isEmpty ? 0 : 2) + normalized.count
            if used + extra > limit { break }
            parts.append(normalized)
            used += extra
        }
        guard !parts.isEmpty else { return nil }
        return "Glossary: " + parts.joined(separator: ", ")
    }

    static func normalized(_ raw: String) -> String? {
        let term = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty, term.count <= termCharacterLimit else { return nil }
        let words = term.split(whereSeparator: \.isWhitespace)
        guard words.count <= termWordLimit else { return nil }
        let forbidden = CharacterSet(charactersIn: "<>{}[]\\")
        guard term.rangeOfCharacter(from: forbidden) == nil else { return nil }
        return term
    }
}
