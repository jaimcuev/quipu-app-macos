import Foundation
import Testing
@testable import Quipu

struct OrganizationJoinPlannerTests {
    @Test func suggestsEmailAndNameMatchesWithoutMergingPeople() {
        let local = OrganizationPerson(name: "Ana Pérez", email: " ANA@example.com ")
        let remote = OrganizationPerson(name: "Ana Perez", email: "ana@EXAMPLE.com")
        let preview = OrganizationJoinPlanner.preview(
            local: OrganizationDirectory(id: UUID(), people: [local]),
            shared: OrganizationDirectory(id: UUID(), people: [remote]))
        #expect(preview.suggestions == [.init(localID: local.id, sharedID: remote.id, reason: .email)])
        #expect(preview.local.people == [local])
        #expect(preview.shared.people == [remote])
    }

    @Test func doesNotMatchEmptyEmailsAndRetainsAmbiguousSuggestions() {
        let local = OrganizationPerson(name: "Ana")
        let first = OrganizationPerson(name: "ana")
        let second = OrganizationPerson(name: "ANA")
        let other = OrganizationPerson(name: "Luis")
        let preview = OrganizationJoinPlanner.preview(
            local: OrganizationDirectory(id: UUID(), people: [local]),
            shared: OrganizationDirectory(id: UUID(), people: [first, second, other]))
        #expect(preview.suggestions.count == 2)
        #expect(preview.suggestions.allSatisfy { $0.reason == .name })
    }
}

extension OrganizationJoinPlannerTests {
    @Test func joinsIndependentPeopleAndRetainsTheirHierarchy() throws {
        let manager = OrganizationPerson(name: "Ana")
        let employee = OrganizationPerson(name: "Luis", managerID: manager.id)
        let shared = OrganizationPerson(name: "Clara")
        let result = try OrganizationJoinPlanner.join(
            local: OrganizationDirectory(id: UUID(), people: [manager, employee]),
            shared: OrganizationDirectory(id: UUID(), people: [shared]), matches: [:])
        #expect(result.people.count == 3)
        #expect(result.people.first { $0.id == employee.id }?.managerID == manager.id)
    }

    @Test func resolvesConflictingProfilesUsingExplicitPreference() throws {
        let local = OrganizationPerson(name: "Ana", role: "Engineer")
        let remote = OrganizationPerson(name: "Ana", role: "Director")
        let localDirectory = OrganizationDirectory(id: UUID(), people: [local])
        let sharedDirectory = OrganizationDirectory(id: UUID(), people: [remote])
        #expect(throws: OrganizationJoinPlanner.JoinError.conflictingField("role")) {
            try OrganizationJoinPlanner.join(local: localDirectory, shared: sharedDirectory, matches: [local.id: remote.id])
        }
        let sharedChoice = try OrganizationJoinPlanner.join(local: localDirectory, shared: sharedDirectory, matches: [local.id: remote.id], resolvedFields: [local.id: ["role"]])
        let localChoice = try OrganizationJoinPlanner.join(local: localDirectory, shared: sharedDirectory, matches: [local.id: remote.id], preferLocalFields: [local.id: ["role"]], resolvedFields: [local.id: ["role"]])
        #expect(sharedChoice.people.first?.role == "Director")
        #expect(localChoice.people.first?.role == "Engineer")
    }

    @Test func rejectsCyclesAfterJoining() {
        let aID = UUID(), bID = UUID()
        let a = OrganizationPerson(id: aID, name: "Ana", managerID: bID)
        let b = OrganizationPerson(id: bID, name: "Luis", managerID: aID)
        #expect(throws: OrganizationJoinPlanner.JoinError.cyclicHierarchy) {
            try OrganizationJoinPlanner.join(local: OrganizationDirectory(id: UUID(), people: [a]),
                shared: OrganizationDirectory(id: UUID(), people: [b]), matches: [:])
        }
    }
}

extension OrganizationJoinPlannerTests {
    @Test func joinsProjectsAndMeetingLinksWithoutChangingTheirIDs() throws {
        let localOrganization = MeetingOrganization(name: "BCP")
        let remoteOrganization = MeetingOrganization(name: "BCP")
        let localPerson = OrganizationPerson(name: "Ana", role: "Engineer")
        let remotePerson = OrganizationPerson(name: "Ana", role: "Director")
        let project = MeetingProject(name: "Private", organizationID: localOrganization.id)
        var personWithProject = localPerson
        personWithProject.projectIDs = [project.id]
        let local = OrganizationDirectory(id: localOrganization.id, people: [personWithProject])
        let remote = SharedOrganizationSnapshot(organization: remoteOrganization, projects: [],
            directory: OrganizationDirectory(id: remoteOrganization.id, people: [remotePerson]))
        let sessionID = UUID()
        let link = SessionParticipantPersonLink(sessionID: sessionID, participantName: "Ana", personID: localPerson.id)
        let joined = try OrganizationJoinPlanner.localJoin(localID: localOrganization.id, shared: remote,
            organizations: [localOrganization], projects: [.default, project], directories: [local.id: local],
            links: [link], matches: [localPerson.id: remotePerson.id], preferLocalFields: [localPerson.id: ["role"]], resolvedFields: [localPerson.id: ["role"]])
        #expect(joined.projection.organizations == [remoteOrganization])
        #expect(joined.projection.projects.first { $0.id == project.id }?.organizationID == remoteOrganization.id)
        #expect(joined.projection.directories[remoteOrganization.id]?.people.first?.role == "Engineer")
        #expect(joined.projection.directories[remoteOrganization.id]?.people.first?.projectIDs == [project.id])
        #expect(joined.participantLinks.first?.sessionID == sessionID)
        #expect(joined.participantLinks.first?.personID == remotePerson.id)
    }

    @Test func interruptedJoinRecoversParticipantLinks() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let blocked = root.appendingPathComponent("blocked")
        try FileManager.default.createDirectory(at: blocked, withIntermediateDirectories: true)
        let organizations = OrganizationStore(url: root.appendingPathComponent("organizations.json"))
        let projects = ProjectStore(url: root.appendingPathComponent("projects.json"))
        let directories = OrganizationDirectoryStore(url: root.appendingPathComponent("directories.json"))
        let states = CloudOrganizationStateStore(url: blocked)
        let links = SessionParticipantLinkStore(url: root.appendingPathComponent("links.json"))
        let journal = root.appendingPathComponent("journal.json")
        let transaction = CloudOrganizationTransaction(url: journal, organizations: organizations, projects: projects,
            directories: directories, states: states, participantLinks: links)
        let organization = MeetingOrganization(name: "BCP")
        let personID = UUID()
        let link = SessionParticipantPersonLink(sessionID: UUID(), participantName: "Ana", personID: personID)
        let projection = CloudOrganizationLocalProjection.Projection(organizations: [organization], projects: [.default],
            directories: [organization.id: OrganizationDirectory(id: organization.id)])
        #expect(throws: (any Error).self) { try transaction.commit(projection, states: [], participantLinks: [link]) }
        #expect(FileManager.default.fileExists(atPath: journal.path))
        try FileManager.default.removeItem(at: blocked)
        try transaction.recover()
        #expect(links.load() == [link])
        #expect(organizations.load() == [organization])
        #expect(!FileManager.default.fileExists(atPath: journal.path))
    }
}

extension OrganizationJoinPlannerTests {
    @Test func matchingRewritesLocalManagerAndRejectsDuplicateTargets() throws {
        let localManager = OrganizationPerson(name: "Ana")
        let employee = OrganizationPerson(name: "Luis", managerID: localManager.id)
        let remoteManager = OrganizationPerson(name: "Ana")
        let local = OrganizationDirectory(id: UUID(), people: [localManager, employee])
        let shared = OrganizationDirectory(id: UUID(), people: [remoteManager])
        let result = try OrganizationJoinPlanner.join(local: local, shared: shared, matches: [localManager.id: remoteManager.id])
        #expect(result.people.first { $0.id == employee.id }?.managerID == remoteManager.id)
        #expect(throws: OrganizationJoinPlanner.JoinError.invalidMatch) {
            try OrganizationJoinPlanner.join(local: local, shared: shared, matches: [localManager.id: remoteManager.id, employee.id: remoteManager.id])
        }
    }
}

extension OrganizationJoinPlannerTests {
    @Test func linksCustomFieldsAndResolvesEachValue() throws {
        let localField = PersonCustomField(name: "Area")
        let sharedField = PersonCustomField(name: "Region")
        let localPerson = OrganizationPerson(name: "Ana", customValues: [localField.id: "Peru"])
        let sharedPerson = OrganizationPerson(name: "Ana", customValues: [sharedField.id: "Chile"])
        let local = OrganizationDirectory(id: UUID(), people: [localPerson], customFields: [localField])
        let shared = OrganizationDirectory(id: UUID(), people: [sharedPerson], customFields: [sharedField])
        let result = try OrganizationJoinPlanner.join(local: local, shared: shared,
            matches: [localPerson.id: sharedPerson.id], fieldMatches: [localField.id: sharedField.id],
            preferLocalFields: [localPerson.id: ["customValues.\(sharedField.id.uuidString)"]], resolvedFields: [localPerson.id: ["customValues.\(sharedField.id.uuidString)"]])
        #expect(result.customFields == [sharedField])
        #expect(result.people.first?.customValues[sharedField.id] == "Peru")
        #expect(result.people.first?.customValues[localField.id] == nil)
    }

    @Test func keepsUnmatchedCustomFieldsDistinct() throws {
        let first = PersonCustomField(name: "Region")
        let second = PersonCustomField(name: "Region")
        let result = try OrganizationJoinPlanner.join(
            local: OrganizationDirectory(id: UUID(), customFields: [first]),
            shared: OrganizationDirectory(id: UUID(), customFields: [second]), matches: [:])
        #expect(Set(result.customFields.map(\.id)) == [first.id, second.id])
    }
}

extension OrganizationJoinPlannerTests {
    @Test func twoClientsCanMergeAndSynchronizeWithoutSharingProjects() throws {
        let ownerOrganization = MeetingOrganization(name: "BCP")
        let ownerProject = MeetingProject(name: "Owner private project", organizationID: ownerOrganization.id)
        let sharedAna = OrganizationPerson(name: "Ana", role: "Director", email: "ana@example.test", projectIDs: [ownerProject.id])
        let ownerDirectory = OrganizationDirectory(id: ownerOrganization.id, people: [sharedAna])
        let initial = SharedOrganizationSnapshot(organization: ownerOrganization, projects: [ownerProject], directory: ownerDirectory)

        let localOrganization = MeetingOrganization(name: "BCP")
        let localProject = MeetingProject(name: "Recipient private project", organizationID: localOrganization.id)
        let localAna = OrganizationPerson(name: "Ana", role: "Lead", email: "ana@example.test", projectIDs: [localProject.id])
        let localLuis = OrganizationPerson(name: "Luis")
        let localDirectory = OrganizationDirectory(id: localOrganization.id, people: [localAna, localLuis])
        let meetingID = UUID()
        let link = SessionParticipantPersonLink(sessionID: meetingID, participantName: "Ana", personID: localAna.id)
        let join = try OrganizationJoinPlanner.localJoin(localID: localOrganization.id, shared: initial,
            organizations: [localOrganization], projects: [.default, localProject], directories: [localOrganization.id: localDirectory],
            links: [link], matches: [localAna.id: sharedAna.id],
            preferLocalFields: [localAna.id: ["role"]], resolvedFields: [localAna.id: ["role"]])
        let combined = SharedOrganizationSnapshot(organization: ownerOrganization, projects: join.projection.projects,
            directory: try #require(join.projection.directories[ownerOrganization.id]))
        guard case .upload(let uploaded) = CloudOrganizationSyncPlanner.plan(base: initial, local: combined, remote: initial) else {
            Issue.record("The joined directory should be uploaded")
            return
        }
        let payload = try CloudOrganizationTransport.encodePayload(uploaded)
        let payloadText = String(decoding: payload, as: UTF8.self)
        #expect(!payloadText.contains(ownerProject.name))
        #expect(!payloadText.contains(localProject.name))
        #expect(!payloadText.contains(meetingID.uuidString))
        let received = try CloudOrganizationTransport.decodePayload(payload)
        guard case .download(let ownerResult) = CloudOrganizationSyncPlanner.plan(base: initial, local: initial, remote: received) else {
            Issue.record("The owner should download the combined directory")
            return
        }
        let ownerProjection = try CloudOrganizationLocalProjection.project(ownerResult, organizations: [ownerOrganization],
            projects: [.default, ownerProject], directories: [ownerOrganization.id: ownerDirectory], previouslySharedProjectIDs: [])
        #expect(ownerProjection.directories[ownerOrganization.id]?.people.count == 2)
        #expect(ownerProjection.directories[ownerOrganization.id]?.people.first { $0.id == sharedAna.id }?.role == "Lead")
        #expect(ownerProjection.directories[ownerOrganization.id]?.people.first { $0.id == sharedAna.id }?.projectIDs == [ownerProject.id])
        #expect(join.projection.directories[ownerOrganization.id]?.people.first { $0.id == sharedAna.id }?.projectIDs == [localProject.id])
        #expect(join.participantLinks.first?.personID == sharedAna.id)
        #expect(join.participantLinks.first?.sessionID == meetingID)
    }
}

extension OrganizationJoinPlannerTests {
    @Test func refusesToRewriteLinksWhenAnotherOrganizationReusesThePersonID() throws {
        let localOrganization = MeetingOrganization(name: "BCP")
        let otherOrganization = MeetingOrganization(name: "Other")
        let remoteOrganization = MeetingOrganization(name: "BCP")
        let localPerson = OrganizationPerson(name: "Ana")
        let remotePerson = OrganizationPerson(name: "Ana")
        let local = OrganizationDirectory(id: localOrganization.id, people: [localPerson])
        let other = OrganizationDirectory(id: otherOrganization.id, people: [localPerson])
        let shared = SharedOrganizationSnapshot(organization: remoteOrganization, projects: [], directory: OrganizationDirectory(id: remoteOrganization.id, people: [remotePerson]))
        #expect(throws: OrganizationJoinPlanner.JoinError.duplicateIdentity) {
            try OrganizationJoinPlanner.localJoin(localID: localOrganization.id, shared: shared,
                organizations: [localOrganization, otherOrganization], projects: [.default],
                directories: [localOrganization.id: local, otherOrganization.id: other], links: [],
                matches: [localPerson.id: remotePerson.id], preferLocalFields: [:])
        }
    }
}

extension OrganizationJoinPlannerTests {
    @Test func restoredDirectoryWithSameOrganizationIdentityCanBeReconnected() throws {
        let organization = MeetingOrganization(name: "BCP")
        let project = MeetingProject(name: "Local project", organizationID: organization.id)
        let person = OrganizationPerson(name: "Ana", projectIDs: [project.id])
        let local = OrganizationDirectory(id: organization.id, people: [person])
        let shared = SharedOrganizationSnapshot(organization: organization, projects: [], directory: OrganizationDirectory(id: organization.id, people: [person]))
        let result = try OrganizationJoinPlanner.localJoin(localID: organization.id, shared: shared,
            organizations: [organization], projects: [.default, project], directories: [organization.id: local], links: [],
            matches: [person.id: person.id], preferLocalFields: [:])
        #expect(result.projection.organizations == [organization])
        #expect(result.projection.projects.contains(project))
        #expect(result.projection.directories[organization.id]?.people.first?.projectIDs == [project.id])
    }
}
