import Foundation

/// Produces a preview only. Independent directories have no common ancestor, so matching
/// names or email addresses are suggestions and are never silently collapsed.
enum OrganizationJoinPlanner {
    struct Suggestion: Equatable {
        let localID: UUID
        let sharedID: UUID
        let reason: Reason
        enum Reason: Equatable { case email, name }
    }
    struct Preview {
        let local: OrganizationDirectory
        let shared: OrganizationDirectory
        let suggestions: [Suggestion]
    }

    private static func normalized(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    static func matchReason(_ person: OrganizationPerson, _ remote: OrganizationPerson) -> Suggestion.Reason? {
        let localEmail = normalized(person.email ?? "")
        let sharedEmail = normalized(remote.email ?? "")
        if !localEmail.isEmpty && localEmail == sharedEmail { return .email }
        if !normalized(person.name).isEmpty && normalized(person.name) == normalized(remote.name) { return .name }
        return nil
    }

    static func preview(local: OrganizationDirectory, shared: OrganizationDirectory) -> Preview {
        var suggestions: [Suggestion] = []
        for person in local.people {
            for remote in shared.people {
                if let reason = matchReason(person, remote) {
                    suggestions.append(Suggestion(localID: person.id, sharedID: remote.id, reason: reason))
                }
            }
        }
        return Preview(local: local, shared: shared, suggestions: suggestions)
    }
}

extension OrganizationJoinPlanner {
    enum JoinError: Error, Equatable {
        case invalidMatch
        case duplicateIdentity
        case conflictingField(String)
        case invalidManager
        case cyclicHierarchy
    }

    /// `matches` maps a local person to a shared person after an explicit user decision.
    /// The caller presents conflicting fields and supplies the explicitly chosen local values.
    static func join(local: OrganizationDirectory, shared: OrganizationDirectory,
                     matches: [UUID: UUID], fieldMatches: [UUID: UUID] = [:], preferLocalFields: [UUID: Set<String>] = [:], resolvedFields: [UUID: Set<String>] = [:]) throws -> OrganizationDirectory {
        let localIDs = Set(local.people.map(\.id))
        let sharedIDs = Set(shared.people.map(\.id))
        guard localIDs.count == local.people.count, sharedIDs.count == shared.people.count,
              Set(local.customFields.map(\.id)).count == local.customFields.count,
              Set(shared.customFields.map(\.id)).count == shared.customFields.count else { throw JoinError.duplicateIdentity }
        guard Set(matches.keys).isSubset(of: localIDs), Set(matches.values).isSubset(of: sharedIDs),
              Set(matches.values).count == matches.count else { throw JoinError.invalidMatch }
        guard localIDs.intersection(sharedIDs).allSatisfy({ matches[$0] == $0 }) else { throw JoinError.duplicateIdentity }
        let localFieldIDs = Set(local.customFields.map(\.id))
        let sharedFieldIDs = Set(shared.customFields.map(\.id))
        guard Set(fieldMatches.keys).isSubset(of: localFieldIDs), Set(fieldMatches.values).isSubset(of: sharedFieldIDs),
              Set(fieldMatches.values).count == fieldMatches.count,
              localFieldIDs.intersection(sharedFieldIDs).allSatisfy({ fieldMatches[$0] == nil || fieldMatches[$0] == $0 }),
              fieldMatches.allSatisfy({ !localFieldIDs.contains($0.value) || $0.key == $0.value }) else { throw JoinError.invalidMatch }
        var result = shared
        var fields = Dictionary(uniqueKeysWithValues: shared.customFields.map { ($0.id, $0) })
        for field in local.customFields {
            if let target = fieldMatches[field.id], target != field.id { continue }
            if let existing = fields[field.id], existing != field { throw JoinError.conflictingField("customFields") }
            fields[field.id] = field
        }
        result.customFields = fields.values.sorted { $0.id.uuidString < $1.id.uuidString }
        func value(_ a: String, _ b: String, _ path: String, localID: UUID) throws -> String {
            if a.isEmpty { return b }
            if b.isEmpty || a == b { return a }
            guard resolvedFields[localID]?.contains(path) == true else { throw JoinError.conflictingField(path) }
            return preferLocalFields[localID]?.contains(path) == true ? b : a
        }
        var byID = Dictionary(uniqueKeysWithValues: shared.people.map { ($0.id, $0) })
        for original in local.people {
            var person = original
            person.managerID = person.managerID.map { matches[$0] ?? $0 }
            var remappedValues: [UUID: String] = [:]
            for (id, entry) in person.customValues {
                let mapped = fieldMatches[id] ?? id
                guard remappedValues[mapped] == nil else { throw JoinError.invalidMatch }
                remappedValues[mapped] = entry
            }
            person.customValues = remappedValues
            guard let target = matches[person.id] else {
                byID[person.id] = person
                continue
            }
            guard var existing = byID[target] else { throw JoinError.invalidMatch }
            existing.name = try value(existing.name, person.name, "name", localID: person.id)
            existing.role = try value(existing.role, person.role, "role", localID: person.id)
            existing.department = try value(existing.department, person.department, "department", localID: person.id)
            let email = try value(existing.email ?? "", person.email ?? "", "email", localID: person.id)
            existing.email = email.isEmpty ? nil : email
            existing.linkedinURL = try value(existing.linkedinURL, person.linkedinURL, "linkedinURL", localID: person.id)
            existing.notes = try value(existing.notes, person.notes, "notes", localID: person.id)
            if let manager = person.managerID {
                if let other = existing.managerID, other != manager {
                    guard resolvedFields[person.id]?.contains("managerID") == true else { throw JoinError.conflictingField("managerID") }
                    if preferLocalFields[person.id]?.contains("managerID") == true { existing.managerID = manager }
                } else if existing.managerID == nil {
                    existing.managerID = manager
                }
            }
            existing.projectIDs = Array(Set((existing.projectIDs ?? []) + (person.projectIDs ?? []))).sorted { $0.uuidString < $1.uuidString }
            for (id, entry) in person.customValues {
                existing.customValues[id] = try value(existing.customValues[id] ?? "", entry, "customValues.\(id.uuidString)", localID: person.id)
            }
            byID[target] = existing
        }
        for person in byID.values {
            var visited = Set<UUID>()
            var current: UUID? = person.id
            while let id = current {
                guard visited.insert(id).inserted else { throw JoinError.cyclicHierarchy }
                guard let next = byID[id] else { throw JoinError.invalidManager }
                current = next.managerID
            }
        }
        result.people = byID.values.sorted { $0.id.uuidString < $1.id.uuidString }
        return result
    }
}

extension OrganizationJoinPlanner {
    struct LocalJoin {
        let projection: CloudOrganizationLocalProjection.Projection
        let participantLinks: [SessionParticipantPersonLink]
    }

    /// Reassign local projects and participant links in the same journaled transaction as
    /// the directories. Session and project IDs themselves never change.
    static func localJoin(localID: UUID, shared: SharedOrganizationSnapshot,
                          organizations: [MeetingOrganization], projects: [MeetingProject],
                          directories: [UUID: OrganizationDirectory], links: [SessionParticipantPersonLink],
                          matches: [UUID: UUID], fieldMatches: [UUID: UUID] = [:], preferLocalFields: [UUID: Set<String>], resolvedFields: [UUID: Set<String>] = [:]) throws -> LocalJoin {
        let remoteID = shared.organization.id
        guard organizations.contains(where: { $0.id == localID }),
              (localID == remoteID || !organizations.contains(where: { $0.id == remoteID })), shared.directory.id == remoteID else {
            throw JoinError.invalidMatch
        }
        let local = directories[localID] ?? OrganizationDirectory(id: localID)
        // Session links are keyed by person ID rather than organization. If another local
        // directory reuses a remapped ID, rewriting those links would be ambiguous.
        let remappedIDs = Set(matches.filter { $0.key != $0.value }.map(\.key))
        guard !directories.contains(where: { id, directory in
            id != localID && directory.people.contains(where: { remappedIDs.contains($0.id) })
        }) else { throw JoinError.duplicateIdentity }
        let directory = try join(local: local, shared: shared.directory, matches: matches, fieldMatches: fieldMatches, preferLocalFields: preferLocalFields, resolvedFields: resolvedFields)
        var updatedOrganizations = organizations.filter { $0.id != localID }
        updatedOrganizations.append(shared.organization)
        var updatedProjects = projects
        for index in updatedProjects.indices where updatedProjects[index].organizationID == localID {
            updatedProjects[index].organizationID = remoteID
        }
        var updatedDirectories = directories
        updatedDirectories.removeValue(forKey: localID)
        updatedDirectories[remoteID] = directory
        var updatedLinks = links
        for index in updatedLinks.indices {
            updatedLinks[index].personID = matches[updatedLinks[index].personID] ?? updatedLinks[index].personID
        }
        return LocalJoin(projection: .init(organizations: updatedOrganizations, projects: updatedProjects, directories: updatedDirectories), participantLinks: updatedLinks)
    }
}
