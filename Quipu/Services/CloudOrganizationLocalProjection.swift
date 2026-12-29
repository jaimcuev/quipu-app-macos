import Foundation

/// Computes local changes without touching the stores. Project records and membership
/// remain local, including data imported by older releases.
enum CloudOrganizationLocalProjection {
    enum Failure: LocalizedError {
        case invalidOrganization

        var errorDescription: String? {
            switch self {
            case .invalidOrganization: String(localized: "The shared organization is not valid.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            }
        }
    }

    struct Projection {
        var organizations: [MeetingOrganization]
        var projects: [MeetingProject]
        var directories: [UUID: OrganizationDirectory]
    }

    static func project(_ snapshot: SharedOrganizationSnapshot,
                        organizations: [MeetingOrganization],
                        projects: [MeetingProject],
                        directories: [UUID: OrganizationDirectory],
                        previouslySharedProjectIDs: Set<UUID>) throws -> Projection {
        let organizationID = snapshot.organization.id
        guard snapshot.directory.id == organizationID else { throw Failure.invalidOrganization }
        // Project membership and project records are owned by this device. Legacy
        // snapshots may contain project names; never import or delete them here.
        let updatedProjects = projects
        var updatedOrganizations = organizations
        if let index = updatedOrganizations.firstIndex(where: { $0.id == organizationID }) {
            updatedOrganizations[index] = snapshot.organization
        } else {
            updatedOrganizations.append(snapshot.organization)
        }
        var updatedDirectories = directories
        var directory = snapshot.directory
        let existingPeople = Dictionary((directories[organizationID]?.people ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for index in directory.people.indices {
            directory.people[index].projectIDs = existingPeople[directory.people[index].id]?.projectIDs
        }
        updatedDirectories[organizationID] = directory
        return Projection(organizations: updatedOrganizations, projects: updatedProjects, directories: updatedDirectories)
    }
}
