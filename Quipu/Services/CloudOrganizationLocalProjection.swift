import Foundation

/// Computes local changes without touching the stores. Existing project-only metadata remains
/// local, and ambiguous project identities are rejected before any data is written.
enum CloudOrganizationLocalProjection {
    enum Failure: LocalizedError {
        case invalidOrganization
        case duplicateProjectID
        case projectBelongsToAnotherOrganization
        case projectNameConflict
        case removedProjectNeedsReview

        var errorDescription: String? {
            switch self {
            case .invalidOrganization: "La organización compartida no es válida."
            case .duplicateProjectID: "La organización contiene proyectos duplicados."
            case .projectBelongsToAnotherOrganization: "Un proyecto ya pertenece a otra organización en esta Mac."
            case .projectNameConflict: "Ya existe otro proyecto con el mismo nombre en esta Mac."
            case .removedProjectNeedsReview: "Un proyecto compartido fue eliminado y necesita revisión antes de sincronizar."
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
        let incomingIDs = snapshot.projects.map(\.id)
        guard Set(incomingIDs).count == incomingIDs.count else { throw Failure.duplicateProjectID }
        guard previouslySharedProjectIDs.isSubset(of: Set(incomingIDs)) else { throw Failure.removedProjectNeedsReview }

        var updatedProjects = projects
        for incoming in snapshot.projects {
            if let index = updatedProjects.firstIndex(where: { $0.id == incoming.id }) {
                guard !updatedProjects[index].isDefault, updatedProjects[index].organizationID == organizationID else {
                    throw Failure.projectBelongsToAnotherOrganization
                }
                updatedProjects[index].name = incoming.name
            } else {
                updatedProjects.append(MeetingProject(id: incoming.id, name: incoming.name, organizationID: organizationID))
            }
        }
        for index in updatedProjects.indices {
            for other in updatedProjects.indices where other > index {
                if updatedProjects[index].name.compare(updatedProjects[other].name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame {
                    throw Failure.projectNameConflict
                }
            }
        }
        var updatedOrganizations = organizations
        if let index = updatedOrganizations.firstIndex(where: { $0.id == organizationID }) {
            updatedOrganizations[index] = snapshot.organization
        } else {
            updatedOrganizations.append(snapshot.organization)
        }
        var updatedDirectories = directories
        updatedDirectories[organizationID] = snapshot.directory
        return Projection(organizations: updatedOrganizations, projects: updatedProjects, directories: updatedDirectories)
    }
}
