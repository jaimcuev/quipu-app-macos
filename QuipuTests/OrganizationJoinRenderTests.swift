import CloudKit
import SwiftUI
import Testing
@testable import Quipu

struct OrganizationJoinRenderTests {
    @MainActor
    @Test func invitationReviewCanRenderWithExistingOrganization() throws {
        let local = MeetingOrganization(name: "BCP")
        let remote = MeetingOrganization(name: "BCP")
        let localPerson = OrganizationPerson(name: "Ana", role: "Engineer", email: "ana@example.test")
        let sharedPerson = OrganizationPerson(name: "Ana", role: "Director", email: "ana@example.test")
        let localDirectory = OrganizationDirectory(id: local.id, people: [localPerson])
        let remoteDirectory = OrganizationDirectory(id: remote.id, people: [sharedPerson])
        let snapshot = SharedOrganizationSnapshot(organization: remote, projects: [], directory: remoteDirectory)
        let presentation = CloudJoinPresentation(recordID: CKRecord.ID(recordName: "synthetic"), snapshot: snapshot,
            candidates: [local], directories: [local.id: localDirectory], projects: [.default])
        let view = CloudOrganizationJoinView(presentation: presentation) { _, _, _, _, _ in }
        let renderer = ImageRenderer(content: view)
        renderer.proposedSize = ProposedViewSize(width: 760, height: 620)
        let image = try #require(renderer.nsImage)
        #expect(image.size.width == 760)
        #expect(image.size.height == 620)

        let populated = CloudOrganizationJoinView(presentation: presentation, initialSelection: local.id,
            initialMatches: [localPerson.id: sharedPerson.id]) { _, _, _, _, _ in }
        let populatedRenderer = ImageRenderer(content: populated)
        populatedRenderer.proposedSize = ProposedViewSize(width: 760, height: 620)
        let populatedImage = try #require(populatedRenderer.nsImage)
        #expect(populatedImage.size.width == 760)
        #expect(populatedImage.size.height == 620)

    }
}
