import Foundation

/// A write-ahead journal makes updates to the separate local stores recoverable after a crash.
final class CloudOrganizationTransaction {
    private struct Journal: Codable {
        var organizations: [MeetingOrganization]
        var projects: [MeetingProject]
        var directories: [UUID: OrganizationDirectory]
        var states: [CloudOrganizationState]
        var participantLinks: [SessionParticipantPersonLink]?
    }
    private let url: URL
    private let organizations: OrganizationStore
    private let projects: ProjectStore
    private let directories: OrganizationDirectoryStore
    private let states: CloudOrganizationStateStore
    private let participantLinks: SessionParticipantLinkStore

    init(url: URL? = nil, organizations: OrganizationStore, projects: ProjectStore, directories: OrganizationDirectoryStore, states: CloudOrganizationStateStore, participantLinks: SessionParticipantLinkStore = SessionParticipantLinkStore()) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? URL.applicationSupportDirectory
        self.url = url ?? support.appendingPathComponent("Quipu/cloud-organization-transaction.json")
        self.organizations = organizations
        self.projects = projects
        self.directories = directories
        self.states = states
        self.participantLinks = participantLinks
    }

    func commit(_ projection: CloudOrganizationLocalProjection.Projection, states: [CloudOrganizationState], participantLinks: [SessionParticipantPersonLink]? = nil) throws {
        let journal = Journal(organizations: projection.organizations, projects: projection.projects, directories: projection.directories, states: states, participantLinks: participantLinks)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(journal).write(to: url, options: .atomic)
        try apply(journal)
    }

    func recover() throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try apply(JSONDecoder().decode(Journal.self, from: Data(contentsOf: url)))
    }

    private func apply(_ journal: Journal) throws {
        try organizations.persist(journal.organizations)
        try projects.persist(journal.projects)
        try directories.persist(journal.directories)
        try states.persist(journal.states)
        if let links = journal.participantLinks { try participantLinks.persist(links) }
        try FileManager.default.removeItem(at: url)
    }
}
