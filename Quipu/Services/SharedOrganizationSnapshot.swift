import Foundation

/// The only data eligible for the future shared space. Meeting IDs, transcripts, reports,
/// project context, and the per-device participant links are intentionally absent.
struct SharedOrganizationSnapshot: Codable, Equatable, Sendable {
    struct Project: Codable, Equatable, Identifiable, Sendable {
        var id: UUID
        var name: String
    }

    var organization: MeetingOrganization
    var projects: [Project]
    var directory: OrganizationDirectory

    init(organization: MeetingOrganization, projects: [MeetingProject], directory: OrganizationDirectory) {
        self.organization = organization
        // Projects and their membership are private to each device.
        self.projects = []
        var canonical = directory
        canonical.people = directory.people.map { person in
            var person = person
            person.projectIDs = nil
            return person
        }.sorted { $0.id.uuidString < $1.id.uuidString }
        canonical.customFields.sort { $0.id.uuidString < $1.id.uuidString }
        self.directory = canonical
    }
    /// Remove private project metadata from snapshots written by older releases.
    func withoutPrivateProjects() -> SharedOrganizationSnapshot {
        SharedOrganizationSnapshot(organization: organization, projects: [], directory: directory)
    }
}

/// A conflict is never resolved implicitly. Each side remains available for review.
struct SharedOrganizationConflict: Equatable, Sendable {
    var path: String
}

enum SharedOrganizationMerge {
    struct Result: Sendable {
        var snapshot: SharedOrganizationSnapshot?
        var conflicts: [SharedOrganizationConflict]
    }

    /// Uses the last acknowledged snapshot as the common base. Concurrent changes to separate
    /// records or fields can be combined; an ambiguous edit is always reported for review.
    static func merge(base: SharedOrganizationSnapshot, local: SharedOrganizationSnapshot, remote: SharedOrganizationSnapshot, preferLocalOnConflict: Bool? = nil) -> Result {
        var conflicts: [SharedOrganizationConflict] = []
        func field<T: Equatable>(_ name: String, _ base: T, _ local: T, _ remote: T) -> T {
            if local == remote { return local }
            if local == base { return remote }
            if remote == base { return local }
            if let preferLocalOnConflict { return preferLocalOnConflict ? local : remote }
            conflicts.append(SharedOrganizationConflict(path: name))
            return local
        }

        func records<T: Identifiable & Equatable>(
            _ name: String, _ base: [T], _ local: [T], _ remote: [T],
            mergeExisting: (String, T, T, T) -> T
        ) -> [T] where T.ID == UUID {
            // Duplicate IDs mean the snapshots cannot be safely compared.
            guard Set(base.map(\.id)).count == base.count,
                  Set(local.map(\.id)).count == local.count,
                  Set(remote.map(\.id)).count == remote.count else {
                conflicts.append(SharedOrganizationConflict(path: name))
                return local
            }
            let baseByID = Dictionary(uniqueKeysWithValues: base.map { ($0.id, $0) })
            let localByID = Dictionary(uniqueKeysWithValues: local.map { ($0.id, $0) })
            let remoteByID = Dictionary(uniqueKeysWithValues: remote.map { ($0.id, $0) })
            let ids = Set(baseByID.keys).union(localByID.keys).union(remoteByID.keys)
            return ids.sorted { $0.uuidString < $1.uuidString }.compactMap { id in
                let path = "\(name).\(id.uuidString)"
                let b = baseByID[id], l = localByID[id], r = remoteByID[id]
                if l == r { return l }
                if l == b { return r }
                if r == b { return l }
                if let b, let l, let r { return mergeExisting(path, b, l, r) }
                if let preferLocalOnConflict { return preferLocalOnConflict ? l : r }
                conflicts.append(SharedOrganizationConflict(path: path))
                return l
            }
        }

        guard base.organization.id == local.organization.id,
              base.organization.id == remote.organization.id,
              base.directory.id == base.organization.id,
              local.directory.id == local.organization.id,
              remote.directory.id == remote.organization.id else {
            return Result(snapshot: nil, conflicts: [SharedOrganizationConflict(path: "organization.id")])
        }
        var result = local
        result.organization.name = field("organization.name", base.organization.name, local.organization.name, remote.organization.name)
        result.projects = records("projects", base.projects, local.projects, remote.projects) { path, b, l, r in
            var merged = l
            merged.name = field("\(path).name", b.name, l.name, r.name)
            return merged
        }
        result.directory.people = records("people", base.directory.people, local.directory.people, remote.directory.people) { path, b, l, r in
            var merged = l
            merged.name = field("\(path).name", b.name, l.name, r.name)
            merged.role = field("\(path).role", b.role, l.role, r.role)
            merged.department = field("\(path).department", b.department, l.department, r.department)
            merged.email = field("\(path).email", b.email, l.email, r.email)
            merged.linkedinURL = field("\(path).linkedinURL", b.linkedinURL, l.linkedinURL, r.linkedinURL)
            merged.notes = field("\(path).notes", b.notes, l.notes, r.notes)
            merged.managerID = field("\(path).managerID", b.managerID, l.managerID, r.managerID)
            merged.projectIDs = field("\(path).projectIDs", b.projectIDs, l.projectIDs, r.projectIDs)
            // Each custom field is independent. Concurrent edits to different fields
            // should combine; edits or deletions of the same field need review.
            let ids = Set(b.customValues.keys).union(l.customValues.keys).union(r.customValues.keys)
            var values: [UUID: String] = [:]
            for id in ids {
                if let value = field("\(path).customValues.\(id.uuidString)", b.customValues[id], l.customValues[id], r.customValues[id]) {
                    values[id] = value
                }
            }
            merged.customValues = values
            return merged
        }
        result.directory.customFields = records("customFields", base.directory.customFields, local.directory.customFields, remote.directory.customFields) { path, b, l, r in
            var merged = l
            merged.name = field("\(path).name", b.name, l.name, r.name)
            return merged
        }
        // Independent manager edits can otherwise form a cycle once combined.
        let peopleByID = result.directory.people.reduce(into: [UUID: OrganizationPerson]()) { $0[$1.id] = $1 }
        for person in result.directory.people {
            var seen = Set<UUID>()
            var current: UUID? = person.id
            while let id = current {
                guard seen.insert(id).inserted, let node = peopleByID[id] else {
                    conflicts.append(SharedOrganizationConflict(path: "people.\(person.id.uuidString).managerID"))
                    break
                }
                current = node.managerID
            }
        }
        return Result(snapshot: conflicts.isEmpty ? result : nil, conflicts: conflicts)
    }
}
