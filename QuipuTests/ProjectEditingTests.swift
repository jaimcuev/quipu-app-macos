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
