import CloudKit
import Foundation
import Testing
@testable import Quipu

struct CloudInvitationTests {
    @Test func onlyPendingInvitationsAreAcceptedAgain() throws {
        #expect(try CloudOrganizationTransport.invitationNeedsAcceptance(.pending))
        #expect(try !CloudOrganizationTransport.invitationNeedsAcceptance(.accepted))
        #expect(throws: CloudOrganizationTransport.Failure.self) {
            try CloudOrganizationTransport.invitationNeedsAcceptance(.removed)
        }
        #expect(throws: CloudOrganizationTransport.Failure.self) {
            try CloudOrganizationTransport.invitationNeedsAcceptance(.unknown)
        }
    }

    @Test func missingShareIsRecognizedWhenCloudKitWrapsTheError() {
        let missing = NSError(domain: CKError.errorDomain, code: CKError.unknownItem.rawValue)
        let nested = NSError(domain: CKError.errorDomain, code: CKError.partialFailure.rawValue,
                             userInfo: [CKPartialErrorsByItemIDKey: ["share": missing]])
        let network = NSError(domain: CKError.errorDomain, code: CKError.networkUnavailable.rawValue)
        #expect(CloudOrganizationTransport.isMissingInvitation(missing))
        #expect(CloudOrganizationTransport.isMissingInvitation(nested))
        #expect(!CloudOrganizationTransport.isMissingInvitation(network))
        let missingZone = NSError(domain: CKError.errorDomain, code: CKError.zoneNotFound.rawValue)
        #expect(CloudOrganizationTransport.isMissingOwnerRecord(missingZone))
        #expect(CloudOrganizationTransport.isMissingOwnerRecord(nested))
        #expect(!CloudOrganizationTransport.isMissingOwnerRecord(network))
    }

    @Test func environmentsKeepLegacyStateAndDoNotOverwriteEachOther() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuCloudEnvironment-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let legacy = CloudOrganizationStateStore(supportDirectory: root)
        let development = CloudOrganizationStateStore(environment: .development, supportDirectory: root)
        let production = CloudOrganizationStateStore(environment: .production, supportDirectory: root)
        let organization = MeetingOrganization(name: "Synthetic")
        let snapshot = SharedOrganizationSnapshot(organization: organization, projects: [], directory: OrganizationDirectory(id: organization.id))
        let old = CloudOrganizationState(organizationID: organization.id, recordName: "old", zoneName: "zone", ownerName: "owner", isSharedDatabase: false, acknowledgedSnapshot: snapshot)
        try legacy.persist([old])
        var inherited = old
        inherited.environmentVerified = false
        #expect(try development.load() == [inherited])
        #expect(try production.load() == [inherited])
        var new = old
        new.recordName = "production"
        try production.persist([new])
        #expect(try production.load() == [new])
        #expect(try development.load() == [inherited])
        #expect(try legacy.load() == [old])
    }
}

extension CloudInvitationTests {
    @Test func matchingOrganizationIDDoesNotMakeDifferentSharesEquivalent() {
        let organization = MeetingOrganization(name: "Example")
        let snapshot = SharedOrganizationSnapshot(organization: organization, projects: [], directory: OrganizationDirectory(id: organization.id))
        let state = CloudOrganizationState(organizationID: organization.id, recordName: "organization", zoneName: "zone", ownerName: "owner", isSharedDatabase: true, acknowledgedSnapshot: snapshot)
        #expect(state.identifies(recordName: "organization", zoneName: "zone", ownerName: "owner"))
        #expect(!state.identifies(recordName: "organization", zoneName: "zone", ownerName: "other"))
        #expect(!state.identifies(recordName: "organization", zoneName: "other", ownerName: "owner"))
    }
}
