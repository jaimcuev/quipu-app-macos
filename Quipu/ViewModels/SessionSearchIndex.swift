import Foundation

/// Builds the normalized text used by the meeting library's search.
enum SessionSearchIndex {
    nonisolated static func build(_ sessions: [MeetingSession]) -> [UUID: String] {
        Dictionary(uniqueKeysWithValues: sessions.map { session in
            let text = ([session.title] + session.participants + [session.transcript?.plainText ?? ""])
                .joined(separator: "\n")
            return (session.id, normalize(text))
        })
    }

    nonisolated static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
