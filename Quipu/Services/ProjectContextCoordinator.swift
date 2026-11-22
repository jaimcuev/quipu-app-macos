import Foundation

/// Builds project context from original transcripts and persists a new version.
struct ProjectContextCoordinator {
    struct Request {
        let project: MeetingProject
        let sourceSessions: [MeetingSession]
        let transcript: MeetingTranscript
        let template: ReportTemplate
        let session: MeetingSession
    }

    enum Failure: LocalizedError {
        case noTranscripts
        var errorDescription: String? {
            String(localized: "This project does not have any transcribed meetings to build its context yet.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }

    let store: ProjectContextStore

    func prepare(project: MeetingProject, sessions: [MeetingSession]) throws -> Request {
        let sources = sessions.filter { ($0.projectID ?? MeetingProject.defaultID) == project.id && $0.transcript != nil }
            .sorted { $0.startedAt < $1.startedAt }
        guard !sources.isEmpty else { throw Failure.noTranscripts }
        let transcript = Self.transcript(from: sources)
        let template = ReportTemplate(
            name: "Living context · \(project.name)",
            instructions: "Summarize the current project state from all included meetings. " +
                "Deduplicate repeated information, prioritize the latest explicit changes, " +
                "and do not present inferences as facts. Keep each item concise and useful as project memory.",
            sections: project.contextSections
        )
        let session = MeetingSession(
            projectID: project.id, title: "Project context: \(project.name)", startedAt: .now,
            duration: sources.reduce(0) { $0 + $1.duration },
            participants: Array(Set(sources.flatMap(\.participants))).sorted(), status: .completed, transcript: transcript
        )
        return Request(project: project, sourceSessions: sources, transcript: transcript, template: template, session: session)
    }

    func generate(_ request: Request, history: [UUID: [ProjectContextDocument]], service: any MeetingAnalysisService) async throws -> [UUID: [ProjectContextDocument]] {
        let report = try await service.analyze(session: request.session, transcript: request.transcript, template: request.template)
        let document = ProjectContextDocument(projectID: request.project.id, report: report, updatedAt: .now, sourceSessionIDs: request.sourceSessions.map(\.id))
        var updated = history
        updated[request.project.id, default: []].insert(document, at: 0)
        try store.persist(updated)
        return updated
    }

    private static func transcript(from sessions: [MeetingSession]) -> MeetingTranscript {
        var offset: TimeInterval = 0
        var segments: [TranscriptSegment] = []
        for session in sessions {
            let label = String(localized: "Llamada: \(session.title) · \(session.startedAt.appFormatted(date: .abbreviated, time: .omitted))", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            segments.append(TranscriptSegment(startTime: offset, endTime: offset, speaker: "System", text: label))
            let source = session.transcript?.segments ?? []
            segments += source.map { TranscriptSegment(startTime: offset + $0.startTime, endTime: offset + $0.endTime, speaker: $0.speaker, text: $0.text) }
            offset += max(session.duration, source.last?.endTime ?? 0) + 1
        }
        return MeetingTranscript(segments: segments, engine: String(localized: "Contexto de proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
    }
}
