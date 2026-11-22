import Foundation

/// Owns persisted library mutations; callers handle UI selection and refresh.
struct SessionLibraryCoordinator {
    enum Failure: LocalizedError {
        case emptyTitle
        var errorDescription: String? {
            String(localized: "El título de la llamada no puede estar vacío.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }
    let repository: any MeetingRepository

    func delete(_ session: MeetingSession) async throws { try await repository.delete(id: session.id) }

    func move(_ session: MeetingSession, to project: MeetingProject) async throws -> Bool {
        guard session.projectID != project.id else { return false }
        var updated = session
        updated.projectID = project.id
        try await repository.save(updated)
        return true
    }

    func rename(_ session: MeetingSession, to title: String) async throws -> Bool {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw Failure.emptyTitle }
        guard title != session.title else { return false }
        var updated = session
        updated.title = title
        try await repository.save(updated)
        return true
    }

    func renameSpeakers(_ session: MeetingSession, mapping: [String: String]) async throws -> Bool {
        guard var transcript = session.transcript, !mapping.isEmpty else { return false }
        transcript.segments = transcript.segments.map { segment in
            var updated = segment
            if let name = mapping[segment.speaker] { updated.speaker = name }
            return updated
        }
        var updated = session
        updated.transcript = transcript
        try await repository.save(updated)
        return true
    }

    func deleteReport(_ record: MeetingReportRecord, from session: MeetingSession) async throws {
        var updated = session
        updated.removeReport(id: record.id)
        try await repository.save(updated)
    }
}
