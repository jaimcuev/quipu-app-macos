import Foundation
import Testing
@testable import Quipu

struct ProjectEditingTests {
    @Test func projectCanBeRenamedAndMovedToExistingOrganization() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuProjectEditing-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let projectStore = ProjectStore(url: root.appendingPathComponent("projects.json"))
        let organizationStore = OrganizationStore(url: root.appendingPathComponent("organizations.json"))
        let first = MeetingOrganization(name: "Primera")
        let second = MeetingOrganization(name: "Segunda")
        try organizationStore.persist([first, second])
        let project = MeetingProject(name: "Inicial", organizationID: first.id)
        let coordinator = ProjectCoordinator(store: projectStore, organizationStore: organizationStore)
        let updated = try #require(try coordinator.update(project, name: "Nuevo nombre", organizationName: "Segunda", projects: [.default, project]))
        let saved = try #require(updated.first { $0.id == project.id })
        #expect(saved.name == "Nuevo nombre")
        #expect(saved.organizationID == second.id)
        #expect(projectStore.load().contains(saved))
        #expect(organizationStore.load().count == 2)
    }
}

extension ProjectEditingTests {
    @Test func projectRenameKeepsItsOrganizationWhenNamesMatch() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuSameName-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let projectStore = ProjectStore(url: root.appendingPathComponent("projects.json"))
        let organizationStore = OrganizationStore(url: root.appendingPathComponent("organizations.json"))
        let first = MeetingOrganization(name: "BCP")
        let second = MeetingOrganization(name: "BCP")
        try organizationStore.persist([first, second])
        let project = MeetingProject(name: "Old", organizationID: second.id)
        let coordinator = ProjectCoordinator(store: projectStore, organizationStore: organizationStore)
        let result = try #require(try coordinator.update(project, name: "New", organizationName: "BCP", projects: [.default, project]))
        #expect(result.first { $0.id == project.id }?.organizationID == second.id)
    }
}

extension ProjectEditingTests {
    @Test func projectCanSelectAnotherOrganizationWithTheSameNameByIdentity() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuSameNameChoice-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let projectStore = ProjectStore(url: root.appendingPathComponent("projects.json"))
        let organizationStore = OrganizationStore(url: root.appendingPathComponent("organizations.json"))
        let first = MeetingOrganization(name: "BCP")
        let second = MeetingOrganization(name: "BCP")
        try organizationStore.persist([first, second])
        let project = MeetingProject(name: "Project", organizationID: first.id)
        let coordinator = ProjectCoordinator(store: projectStore, organizationStore: organizationStore)
        let result = try #require(try coordinator.update(project, name: "Project", organizationName: "BCP", projects: [.default, project], preferredOrganizationID: second.id))
        #expect(result.first { $0.id == project.id }?.organizationID == second.id)
    }
}

extension ProjectEditingTests {
    @Test func newProjectCanSelectSpecificOrganizationWithDuplicateName() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuSameNameNew-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let projectStore = ProjectStore(url: root.appendingPathComponent("projects.json"))
        let organizationStore = OrganizationStore(url: root.appendingPathComponent("organizations.json"))
        let first = MeetingOrganization(name: "BCP")
        let second = MeetingOrganization(name: "BCP")
        try organizationStore.persist([first, second])
        let coordinator = ProjectCoordinator(store: projectStore, organizationStore: organizationStore)
        let result = try #require(try coordinator.create(name: "Project", organizationName: "BCP", projects: [.default], preferredOrganizationID: second.id))
        #expect(result.projects.first { $0.id == result.selectedID }?.organizationID == second.id)
    }
}

extension ProjectEditingTests {
    @MainActor
    @Test func renamingOrganizationPreservesIdentityAndRejectsDuplicateNames() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuOrganizationRename-\(UUID())")
        let suite = "QuipuTests.OrganizationRename.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            try? FileManager.default.removeItem(at: root)
            defaults.removePersistentDomain(forName: suite)
        }
        let store = OrganizationStore(url: root.appendingPathComponent("organizations.json"))
        let projectStore = ProjectStore(url: root.appendingPathComponent("projects.json"))
        let first = MeetingOrganization(name: "BCP")
        let second = MeetingOrganization(name: "Other")
        let project = MeetingProject(name: "Project", organizationID: first.id)
        try store.persist([first, second])
        try projectStore.persist([project])
        let model = AppModel(repository: LocalMeetingRepository(rootURL: root.appendingPathComponent("sessions")),
            projectStore: projectStore, organizationStore: store,
            organizationDirectoryStore: OrganizationDirectoryStore(url: root.appendingPathComponent("directories.json")),
            participantLinkStore: SessionParticipantLinkStore(url: root.appendingPathComponent("links.json")),
            projectContextStore: ProjectContextStore(url: root.appendingPathComponent("contexts.json")),
            checksRuntimeOnLaunch: false, preferences: defaults)
        model.renameOrganization(first.id, to: "other")
        #expect(model.organizations.first { $0.id == first.id }?.name == "BCP")
        #expect(model.alertMessage != nil)
        model.renameOrganization(first.id, to: "  New name  ")
        #expect(store.load().first { $0.id == first.id }?.name == "New name")
        #expect(model.projects.first { $0.id == project.id }?.organizationID == first.id)
    }
}

extension ProjectEditingTests {
    @Test func newProjectRequiresAnExplicitChoiceForDuplicateOrganizationNames() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuAmbiguousOrganization-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ProjectStore(url: root.appendingPathComponent("projects.json"))
        let organizations = OrganizationStore(url: root.appendingPathComponent("organizations.json"))
        try organizations.persist([MeetingOrganization(name: "BCP"), MeetingOrganization(name: "BCP")])
        let coordinator = ProjectCoordinator(store: store, organizationStore: organizations)
        #expect(throws: (any Error).self) {
            try coordinator.create(name: "Project", organizationName: "BCP", projects: [.default])
        }
        let loaded = store.load()
        #expect(loaded.filter { !$0.isDefault }.isEmpty)
    }
}

extension ProjectEditingTests {
    @Test func staleOrganizationSelectionDoesNotAssignAnotherOrganization() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuStaleOrganization-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let projectStore = ProjectStore(url: root.appendingPathComponent("projects.json"))
        let organizationStore = OrganizationStore(url: root.appendingPathComponent("organizations.json"))
        let selected = MeetingOrganization(name: "Renamed")
        let other = MeetingOrganization(name: "BCP")
        try organizationStore.persist([selected, other])
        let coordinator = ProjectCoordinator(store: projectStore, organizationStore: organizationStore)
        #expect(throws: (any Error).self) {
            try coordinator.create(name: "Project", organizationName: "BCP", projects: [.default], preferredOrganizationID: selected.id)
        }
    }
}
