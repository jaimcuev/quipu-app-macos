import Foundation

/// Owns transcript editing and history; history is committed only after persistence succeeds.
@MainActor
final class TranscriptEditingCoordinator {
    enum Failure: LocalizedError {
        case emptySegment
        case busy
        var errorDescription: String? {
            switch self {
            case .emptySegment: String(localized: "El texto del segmento no puede estar vacío.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .busy: String(localized: "Espera a que termine de guardarse la edición actual.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            }
        }
    }

    private let repository: any MeetingRepository
    private var history = TranscriptEditHistory()
    private var isSaving = false
    init(repository: any MeetingRepository) { self.repository = repository }
    func canUndo(_ id: UUID) -> Bool { history.canUndo(id) }
    func canRedo(_ id: UUID) -> Bool { history.canRedo(id) }
    func remove(_ id: UUID) { history.remove(id) }

    func edit(session: MeetingSession, segmentID: UUID, text: String) async throws -> Bool {
        guard !isSaving else { throw Failure.busy }
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw Failure.emptySegment }
        guard var transcript = session.transcript,
              let index = transcript.segments.firstIndex(where: { $0.id == segmentID }),
              transcript.segments[index].text != text else { return false }
        var nextHistory = history
        nextHistory.recordEdit(previous: transcript.segments, for: session.id)
        transcript.segments[index].text = text
        try await persist(session: session, transcript: transcript, history: nextHistory)
        return true
    }

    func undo(session: MeetingSession) async throws -> Bool {
        guard !isSaving else { throw Failure.busy }
        guard var transcript = session.transcript else { return false }
        var nextHistory = history
        guard let previous = nextHistory.undo(current: transcript.segments, for: session.id) else { return false }
        transcript.segments = previous
        try await persist(session: session, transcript: transcript, history: nextHistory)
        return true
    }

    func redo(session: MeetingSession) async throws -> Bool {
        guard !isSaving else { throw Failure.busy }
        guard var transcript = session.transcript else { return false }
        var nextHistory = history
        guard let next = nextHistory.redo(current: transcript.segments, for: session.id) else { return false }
        transcript.segments = next
        try await persist(session: session, transcript: transcript, history: nextHistory)
        return true
    }

    private func persist(session: MeetingSession, transcript: MeetingTranscript, history: TranscriptEditHistory) async throws {
        isSaving = true
        defer { isSaving = false }
        var updated = session
        updated.transcript = transcript
        try await repository.save(updated)
        self.history = history
    }
}
