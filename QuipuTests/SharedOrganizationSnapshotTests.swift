import Foundation
import Testing
@testable import Quipu

struct SharedOrganizationSnapshotTests {
    @Test func sharedSnapshotExcludesPrivateProjectContext() throws {
        let organization = MeetingOrganization(name: "Example")
        let project = MeetingProject(name: "Project", clientName: "Private client note", organizationID: organization.id)
        let snapshot = SharedOrganizationSnapshot(organization: organization, projects: [project], directory: OrganizationDirectory(id: organization.id))
        let encoded = String(decoding: try JSONEncoder().encode(snapshot), as: UTF8.self)
        #expect(!encoded.contains("Private client note"))
        #expect(!encoded.contains("contextSections"))
        #expect(!encoded.contains("session"))
    }

    @Test func mergePreservesIndependentChangesAndReportsConcurrentEdits() {
        let organization = MeetingOrganization(name: "Example")
        let base = SharedOrganizationSnapshot(organization: organization, projects: [], directory: OrganizationDirectory(id: organization.id))
        var local = base
        local.organization.name = "Renamed"
        var remote = base
        remote.directory.people = [OrganizationPerson(name: "Ana")]
        let combined = SharedOrganizationMerge.merge(base: base, local: local, remote: remote)
        #expect(combined.snapshot?.organization.name == "Renamed")
        #expect(combined.snapshot?.directory.people.first?.name == "Ana")
        remote.organization.name = "Other name"
        let conflict = SharedOrganizationMerge.merge(base: base, local: local, remote: remote)
        #expect(conflict.snapshot == nil)
        #expect(conflict.conflicts.map(\.path) == ["organization.name"])
    }

    @Test func mergesSeparatePersonFieldsAndDetectsDeleteVersusEdit() {
        let organization = MeetingOrganization(name: "Example")
        let person = OrganizationPerson(name: "Ana")
        let base = SharedOrganizationSnapshot(organization: organization, projects: [], directory: OrganizationDirectory(id: organization.id, people: [person]))
        var local = base
        var remote = base
        local.directory.people[0].role = "Director"
        remote.directory.people[0].email = "ana@example.com"
        let merged = SharedOrganizationMerge.merge(base: base, local: local, remote: remote)
        #expect(merged.snapshot?.directory.people.first?.role == "Director")
        #expect(merged.snapshot?.directory.people.first?.email == "ana@example.com")
        remote.directory.people = []
        let conflict = SharedOrganizationMerge.merge(base: base, local: local, remote: remote)
        #expect(conflict.snapshot == nil)
        #expect(conflict.conflicts.map(\.path) == ["people.\(person.id.uuidString)"])
        var deleted = base
        deleted.directory.people = []
        let accepted = SharedOrganizationMerge.merge(base: base, local: deleted, remote: base)
        #expect(accepted.snapshot?.directory.people.isEmpty == true)
        #expect(CloudOrganizationSyncPlanner.plan(base: base, local: deleted, remote: base) == .upload(deleted))
    }

    @Test func synchronizationStateRoundTripsAndCorruptionDoesNotLookEmpty() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("state.json")
        let store = CloudOrganizationStateStore(url: url)
        #expect(try store.load().isEmpty)
        let organization = MeetingOrganization(name: "Example")
        let snapshot = SharedOrganizationSnapshot(organization: organization, projects: [], directory: OrganizationDirectory(id: organization.id))
        let state = CloudOrganizationState(organizationID: organization.id, recordName: "organization", zoneName: "zone", ownerName: "owner", isSharedDatabase: true, acknowledgedSnapshot: snapshot)
        try store.persist([state])
        #expect(try store.load() == [state])
        try Data("invalid".utf8).write(to: url)
        #expect(throws: (any Error).self) { try store.load() }
    }

    @Test func syncPlanDistinguishesUploadDownloadAndConflict() {
        let organization = MeetingOrganization(name: "Example")
        let base = SharedOrganizationSnapshot(organization: organization, projects: [], directory: OrganizationDirectory(id: organization.id))
        var local = base
        local.organization.name = "Local"
        var remote = base
        #expect(CloudOrganizationSyncPlanner.plan(base: base, local: base, remote: base) == .unchanged)
        #expect(CloudOrganizationSyncPlanner.plan(base: base, local: local, remote: base) == .upload(local))
        #expect(CloudOrganizationSyncPlanner.plan(base: base, local: base, remote: local) == .download(local))
        remote.organization.name = "Remote"
        #expect(CloudOrganizationSyncPlanner.plan(base: base, local: local, remote: remote) == .conflict([SharedOrganizationConflict(path: "organization.name")]))
    }

    @Test func sharedProjectionKeepsProjectsAndMembershipLocal() throws {
        let organization = MeetingOrganization(name: "Example")
        let project = MeetingProject(name: "Private project", organizationID: organization.id)
        let person = OrganizationPerson(name: "Ana", projectIDs: [project.id])
        let directory = OrganizationDirectory(id: organization.id, people: [person])
        let snapshot = SharedOrganizationSnapshot(organization: organization, projects: [project], directory: directory)
        let payload = try CloudOrganizationTransport.encodePayload(snapshot)
        let text = String(decoding: payload, as: UTF8.self)
        #expect(!text.contains("Private project"))
        #expect(!text.contains(project.id.uuidString))
        #expect(throws: (any Error).self) { try JSONDecoder().decode(SharedOrganizationSnapshot.self, from: payload) }
        let decoded = try CloudOrganizationTransport.decodePayload(payload)
        let projection = try CloudOrganizationLocalProjection.project(decoded, organizations: [organization], projects: [.default, project], directories: [organization.id: directory], previouslySharedProjectIDs: [project.id])
        #expect(projection.projects.contains(project))
        #expect(projection.directories[organization.id]?.people.first?.projectIDs == [project.id])
    }

    @Test func legacyPayloadIsReadWithoutImportingPrivateProjects() throws {
        let organization = MeetingOrganization(name: "Example")
        let project = MeetingProject(name: "Private project", organizationID: organization.id)
        var legacy = SharedOrganizationSnapshot(organization: organization, projects: [], directory: OrganizationDirectory(id: organization.id))
        legacy.projects = [.init(id: project.id, name: project.name)]
        let data = try JSONEncoder().encode(legacy)
        #expect(CloudOrganizationTransport.payloadNeedsMigration(data))
        #expect(try CloudOrganizationTransport.decodePayload(data).projects.isEmpty)
    }

    @Test func concurrentManagerChangesCannotCreateCycle() {
        let organization = MeetingOrganization(name: "Example")
        let first = OrganizationPerson(name: "Ana")
        let second = OrganizationPerson(name: "Luis")
        let base = SharedOrganizationSnapshot(organization: organization, projects: [], directory: OrganizationDirectory(id: organization.id, people: [first, second]))
        var local = base
        var remote = base
        local.directory.people[local.directory.people.firstIndex { $0.id == first.id }!].managerID = second.id
        remote.directory.people[remote.directory.people.firstIndex { $0.id == second.id }!].managerID = first.id
        let result = SharedOrganizationMerge.merge(base: base, local: local, remote: remote)
        #expect(result.snapshot == nil)
        #expect(!result.conflicts.isEmpty)
    }

    @Test func localTransactionPersistsAllStores() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let organizations = OrganizationStore(url: root.appendingPathComponent("organizations.json"))
        let projects = ProjectStore(url: root.appendingPathComponent("projects.json"))
        let directories = OrganizationDirectoryStore(url: root.appendingPathComponent("directories.json"))
        let states = CloudOrganizationStateStore(url: root.appendingPathComponent("states.json"))
        let journal = root.appendingPathComponent("journal.json")
        let transaction = CloudOrganizationTransaction(url: journal, organizations: organizations, projects: projects, directories: directories, states: states)
        let organization = MeetingOrganization(name: "Example")
        let directory = OrganizationDirectory(id: organization.id)
        let projection = CloudOrganizationLocalProjection.Projection(organizations: [organization], projects: [.default], directories: [organization.id: directory])
        try transaction.commit(projection, states: [])
        #expect(organizations.load() == [organization])
        #expect(directories.load()[organization.id] == directory)
        #expect(!FileManager.default.fileExists(atPath: journal.path))
        try transaction.recover()
    }

    @Test func interruptedLocalTransactionCanBeReplayed() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let blockedPath = root.appendingPathComponent("blocked")
        try FileManager.default.createDirectory(at: blockedPath, withIntermediateDirectories: true)
        let organizations = OrganizationStore(url: root.appendingPathComponent("organizations.json"))
        let projects = ProjectStore(url: root.appendingPathComponent("projects.json"))
        let directories = OrganizationDirectoryStore(url: root.appendingPathComponent("directories.json"))
        let states = CloudOrganizationStateStore(url: blockedPath)
        let journal = root.appendingPathComponent("journal.json")
        let transaction = CloudOrganizationTransaction(url: journal, organizations: organizations, projects: projects, directories: directories, states: states)
        let organization = MeetingOrganization(name: "Example")
        let projection = CloudOrganizationLocalProjection.Projection(organizations: [organization], projects: [.default], directories: [organization.id: OrganizationDirectory(id: organization.id)])
        #expect(throws: (any Error).self) { try transaction.commit(projection, states: []) }
        #expect(FileManager.default.fileExists(atPath: journal.path))
        try FileManager.default.removeItem(at: blockedPath)
        try transaction.recover()
        #expect(organizations.load() == [organization])
        #expect(try states.load().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: journal.path))
    }
}

extension SharedOrganizationSnapshotTests {
    @Test func migrationKeepsLocalMembershipAndUsesAFormatOldClientsCannotRead() throws {
        let organization = MeetingOrganization(name: "BCP")
        let localProject = MeetingProject(name: "Confidential", organizationID: organization.id)
        let person = OrganizationPerson(name: "Ana", projectIDs: [localProject.id])
        let localDirectory = OrganizationDirectory(id: organization.id, people: [person])
        var old = SharedOrganizationSnapshot(organization: organization, projects: [], directory: localDirectory)
        old.projects = [.init(id: localProject.id, name: localProject.name)]
        old.directory.people[0].projectIDs = [localProject.id]
        let oldData = try JSONEncoder().encode(old)
        let decoded = try CloudOrganizationTransport.decodePayload(oldData)
        let result = try CloudOrganizationLocalProjection.project(decoded, organizations: [organization],
            projects: [.default, localProject], directories: [organization.id: localDirectory], previouslySharedProjectIDs: [localProject.id])
        #expect(result.directories[organization.id]?.people.first?.projectIDs == [localProject.id])
        let newData = try CloudOrganizationTransport.encodePayload(decoded)
        #expect(!CloudOrganizationTransport.payloadNeedsMigration(newData))
        #expect(throws: (any Error).self) { try JSONDecoder().decode(SharedOrganizationSnapshot.self, from: newData) }
        let string = String(decoding: newData, as: UTF8.self)
        #expect(!string.contains(localProject.name))
        #expect(!string.contains(localProject.id.uuidString))
    }
}

extension SharedOrganizationSnapshotTests {
    @Test func incomingPayloadRejectsDuplicatePeopleAndInvalidHierarchy() throws {
        let organization = MeetingOrganization(name: "Example")
        let person = OrganizationPerson(name: "Ana")
        var snapshot = SharedOrganizationSnapshot(organization: organization, projects: [], directory: OrganizationDirectory(id: organization.id, people: [person, person]))
        let duplicate = try JSONEncoder().encode(snapshot)
        #expect(throws: (any Error).self) { try CloudOrganizationTransport.decodePayload(duplicate) }
        snapshot.directory.people = [person]
        snapshot.directory.people[0].managerID = person.id
        let cyclic = try JSONEncoder().encode(snapshot)
        #expect(throws: (any Error).self) { try CloudOrganizationTransport.decodePayload(cyclic) }
    }
}

extension SharedOrganizationSnapshotTests {
    @Test func legacyBaseAndIndependentChangesMergeWithoutUploadingProjects() throws {
        let organization = MeetingOrganization(name: "BCP")
        let project = MeetingProject(name: "Private project", organizationID: organization.id)
        let original = OrganizationPerson(name: "Original", projectIDs: [project.id])
        var legacy = SharedOrganizationSnapshot(organization: organization, projects: [], directory: OrganizationDirectory(id: organization.id, people: [original]))
        legacy.projects = [.init(id: project.id, name: project.name)]
        legacy.directory.people[0].projectIDs = [project.id]
        let base = legacy.withoutPrivateProjects()
        var local = base
        let localPerson = OrganizationPerson(name: "Local")
        local.directory.people.append(localPerson)
        var remote = base
        let remotePerson = OrganizationPerson(name: "Remote")
        remote.directory.people.append(remotePerson)
        guard case .upload(let merged) = CloudOrganizationSyncPlanner.plan(base: base, local: local, remote: remote) else {
            Issue.record("Independent additions must merge")
            return
        }
        #expect(Set(merged.directory.people.map(\.id)) == [original.id, localPerson.id, remotePerson.id])
        let encoded = try CloudOrganizationTransport.encodePayload(merged)
        let payload = String(decoding: encoded, as: UTF8.self)
        #expect(!payload.contains(project.name))
        #expect(!payload.contains(project.id.uuidString))
    }
}

extension SharedOrganizationSnapshotTests {
    @Test func legacyInvitationDoesNotConflictWithAnExistingProjectName() throws {
        let localOrganization = MeetingOrganization(name: "Other")
        let sharedOrganization = MeetingOrganization(name: "BCP")
        let localProject = MeetingProject(name: "CAIP", organizationID: localOrganization.id)
        var legacy = SharedOrganizationSnapshot(organization: sharedOrganization, projects: [], directory: OrganizationDirectory(id: sharedOrganization.id))
        legacy.projects = [.init(id: UUID(), name: "CAIP")]
        let incoming = try CloudOrganizationTransport.decodePayload(JSONEncoder().encode(legacy))
        let projection = try CloudOrganizationLocalProjection.project(incoming,
            organizations: [localOrganization], projects: [.default, localProject], directories: [:], previouslySharedProjectIDs: [])
        #expect(projection.projects == [.default, localProject])
        #expect(projection.organizations.contains(sharedOrganization))
    }
}

extension SharedOrganizationSnapshotTests {
    @Test func versionedPayloadContainingProjectsStillRequiresCleanup() throws {
        let organization = MeetingOrganization(name: "Example")
        let project = MeetingProject(name: "Private", organizationID: organization.id)
        var snapshot = SharedOrganizationSnapshot(organization: organization, projects: [], directory: OrganizationDirectory(id: organization.id))
        snapshot.projects = [.init(id: project.id, name: project.name)]
        let payload = try JSONEncoder().encode(CloudOrganizationTransport.Envelope(formatVersion: 2, organizationSnapshot: snapshot))
        #expect(CloudOrganizationTransport.payloadNeedsMigration(payload))
        #expect(try CloudOrganizationTransport.decodePayload(payload).projects.isEmpty)
    }
}

extension SharedOrganizationSnapshotTests {
    @Test func unsupportedFuturePayloadIsNotMistakenForLegacy() throws {
        let organization = MeetingOrganization(name: "Example")
        let snapshot = SharedOrganizationSnapshot(organization: organization, projects: [], directory: OrganizationDirectory(id: organization.id))
        let payload = try JSONEncoder().encode(CloudOrganizationTransport.Envelope(formatVersion: 3, organizationSnapshot: snapshot))
        #expect(throws: (any Error).self) { try CloudOrganizationTransport.decodePayload(payload) }
    }
}

extension SharedOrganizationSnapshotTests {
    @Test func simultaneousEditsToDifferentCustomFieldsCombine() {
        let organization = MeetingOrganization(name: "Example")
        let first = PersonCustomField(name: "Country")
        let second = PersonCustomField(name: "Team")
        let person = OrganizationPerson(name: "Ana", customValues: [first.id: "Peru", second.id: "Sales"])
        let base = SharedOrganizationSnapshot(organization: organization, projects: [],
            directory: OrganizationDirectory(id: organization.id, people: [person], customFields: [first, second]))
        var local = base
        var remote = base
        local.directory.people[0].customValues[first.id] = "Chile"
        remote.directory.people[0].customValues[second.id] = "Engineering"
        let result = SharedOrganizationMerge.merge(base: base, local: local, remote: remote)
        #expect(result.snapshot?.directory.people.first?.customValues[first.id] == "Chile")
        #expect(result.snapshot?.directory.people.first?.customValues[second.id] == "Engineering")
        remote.directory.people[0].customValues[first.id] = "Mexico"
        let conflict = SharedOrganizationMerge.merge(base: base, local: local, remote: remote)
        #expect(conflict.snapshot == nil)
        #expect(conflict.conflicts.contains { $0.path.hasSuffix(first.id.uuidString) })
    }
}

extension SharedOrganizationSnapshotTests {
    @Test func resolvingAConflictPreservesIndependentChangesFromBothSides() throws {
        let organization = MeetingOrganization(name: "Example")
        let person = OrganizationPerson(name: "Ana", role: "Engineer")
        let base = SharedOrganizationSnapshot(organization: organization, projects: [], directory: OrganizationDirectory(id: organization.id, people: [person]))
        var local = base
        var remote = base
        local.directory.people[0].role = "Director"
        local.directory.people[0].email = "ana@example.test"
        remote.directory.people[0].role = "Lead"
        remote.directory.people[0].department = "Sales"
        let localChoice = try #require(SharedOrganizationMerge.merge(base: base, local: local, remote: remote, preferLocalOnConflict: true).snapshot)
        let sharedChoice = try #require(SharedOrganizationMerge.merge(base: base, local: local, remote: remote, preferLocalOnConflict: false).snapshot)
        #expect(localChoice.directory.people[0].role == "Director")
        #expect(sharedChoice.directory.people[0].role == "Lead")
        for snapshot in [localChoice, sharedChoice] {
            #expect(snapshot.directory.people[0].email == "ana@example.test")
            #expect(snapshot.directory.people[0].department == "Sales")
        }
    }
}

extension SharedOrganizationSnapshotTests {
    @Test func deletingAManagerWhileAnotherClientAddsAReportRequiresReview() {
        let organization = MeetingOrganization(name: "Example")
        let manager = OrganizationPerson(name: "Manager")
        let employee = OrganizationPerson(name: "Employee")
        let base = SharedOrganizationSnapshot(organization: organization, projects: [],
            directory: OrganizationDirectory(id: organization.id, people: [manager, employee]))
        var local = base
        var remote = base
        local.directory.people[local.directory.people.firstIndex { $0.id == employee.id }!].managerID = manager.id
        remote.directory.people.removeAll { $0.id == manager.id }
        let merged = SharedOrganizationMerge.merge(base: base, local: local, remote: remote)
        #expect(merged.snapshot == nil)
        #expect(merged.conflicts.contains { $0.path.contains(employee.id.uuidString) && $0.path.hasSuffix("managerID") })
    }
}

extension SharedOrganizationSnapshotTests {
    @Test func versionedPayloadWithOnlyProjectMembershipRequiresCleanup() throws {
        let organization = MeetingOrganization(name: "Example")
        let person = OrganizationPerson(name: "Ana")
        var snapshot = SharedOrganizationSnapshot(organization: organization, projects: [], directory: OrganizationDirectory(id: organization.id, people: [person]))
        snapshot.directory.people[0].projectIDs = [UUID()]
        let payload = try JSONEncoder().encode(CloudOrganizationTransport.Envelope(formatVersion: 2, organizationSnapshot: snapshot))
        #expect(CloudOrganizationTransport.payloadNeedsMigration(payload))
        #expect(try CloudOrganizationTransport.decodePayload(payload).directory.people.first?.projectIDs == nil)
    }
}

extension SharedOrganizationSnapshotTests {
    @Test func conflictResolutionDoesNotPublishAnInvalidHierarchy() {
        let organization = MeetingOrganization(name: "Example")
        let first = OrganizationPerson(name: "Ana")
        let second = OrganizationPerson(name: "Luis")
        let base = SharedOrganizationSnapshot(organization: organization, projects: [],
            directory: OrganizationDirectory(id: organization.id, people: [first, second]))
        var local = base
        var remote = base
        local.directory.people[local.directory.people.firstIndex { $0.id == first.id }!].managerID = second.id
        remote.directory.people[remote.directory.people.firstIndex { $0.id == second.id }!].managerID = first.id
        for preference in [true, false] {
            let resolved = SharedOrganizationMerge.merge(base: base, local: local, remote: remote, preferLocalOnConflict: preference)
            #expect(resolved.snapshot == nil)
            #expect(!resolved.conflicts.isEmpty)
        }
    }

    @Test func conflictResolutionHandlesDeleteVersusEditWithoutDroppingOtherPeople() throws {
        let organization = MeetingOrganization(name: "Example")
        let conflicted = OrganizationPerson(name: "Ana")
        let base = SharedOrganizationSnapshot(organization: organization, projects: [],
            directory: OrganizationDirectory(id: organization.id, people: [conflicted]))
        var local = base
        var remote = base
        local.directory.people.removeAll()
        let localAdded = OrganizationPerson(name: "Local addition")
        local.directory.people.append(localAdded)
        remote.directory.people[0].role = "Director"
        let remoteAdded = OrganizationPerson(name: "Remote addition")
        remote.directory.people.append(remoteAdded)
        let keepDeleted = try #require(SharedOrganizationMerge.merge(base: base, local: local, remote: remote, preferLocalOnConflict: true).snapshot)
        let keepEdited = try #require(SharedOrganizationMerge.merge(base: base, local: local, remote: remote, preferLocalOnConflict: false).snapshot)
        #expect(Set(keepDeleted.directory.people.map(\.id)) == [localAdded.id, remoteAdded.id])
        #expect(Set(keepEdited.directory.people.map(\.id)) == [conflicted.id, localAdded.id, remoteAdded.id])
    }
}

extension SharedOrganizationSnapshotTests {
    @Test func editsDuringUnchangedLegacyMigrationAreNotOverwritten() throws {
        let organization = MeetingOrganization(name: "Example")
        let originalPerson = OrganizationPerson(name: "Ana")
        let before = SharedOrganizationSnapshot(organization: organization, projects: [],
            directory: OrganizationDirectory(id: organization.id, people: [originalPerson]))
        #expect(CloudOrganizationSyncPlanner.plan(base: before, local: before, remote: before) == .unchanged)
        var editedWhileSaving = before
        editedWhileSaving.directory.people[0].role = "Director"
        let arrivedWhileSaving = OrganizationPerson(name: "Luis")
        editedWhileSaving.directory.people.append(arrivedWhileSaving)
        let rebased = try #require(SharedOrganizationMerge.merge(base: before, local: editedWhileSaving, remote: before).snapshot)
        #expect(rebased.directory.people.first { $0.id == originalPerson.id }?.role == "Director")
        #expect(rebased.directory.people.contains { $0.id == arrivedWhileSaving.id })
    }
}
