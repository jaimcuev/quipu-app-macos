import Foundation
import Testing
@testable import Quipu

struct CloudOrganizationSyncQueueTests {
    @Test func changesDuringAnOperationTriggerOneFollowUp() {
        let organization = UUID()
        let other = UUID()
        var queue = CloudOrganizationSyncQueue()
        let start = queue.request(organization, isBusy: false)
        let firstEdit = queue.request(organization, isBusy: true)
        let secondEdit = queue.request(organization, isBusy: true)
        let finishOther = queue.finish(other)
        let finishOrganization = queue.finish(organization)
        let finishAgain = queue.finish(organization)
        let restart = queue.request(organization, isBusy: false)
        #expect(start)
        #expect(!firstEdit)
        #expect(!secondEdit)
        #expect(!finishOther)
        #expect(finishOrganization)
        #expect(!finishAgain)
        #expect(restart)
    }
}
