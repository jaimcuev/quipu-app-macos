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

    @Test func localProjectionPreservesProjectMetadataAndRejectsRemoval() throws {
        let organization = MeetingOrganization(name: "Example")
        var project = MeetingProject(name: "Before", clientName: "Private", organizationID: organization.id)
        let privateSections = project.contextSections
        var snapshot = SharedOrganizationSnapshot(organization: organization, projects: [project], directory: OrganizationDirectory(id: organization.id))
        snapshot.projects[0].name = "After"
        let projected = try CloudOrganizationLocalProjection.project(snapshot, organizations: [organization], projects: [.default, project], directories: [:], previouslySharedProjectIDs: [project.id])
        project = try #require(projected.projects.first { $0.id == project.id })
        #expect(project.name == "After")
        #expect(project.clientName == "Private")
        #expect(project.contextSections == privateSections)
        snapshot.projects = []
        #expect(throws: CloudOrganizationLocalProjection.Failure.self) {
            try CloudOrganizationLocalProjection.project(snapshot, organizations: [organization], projects: [.default, project], directories: [:], previouslySharedProjectIDs: [project.id])
        }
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
