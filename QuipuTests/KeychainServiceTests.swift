import Foundation
import Security
import Testing
@testable import Quipu

struct KeychainServiceTests {
    @Test func keychainWriteFailuresAreReportedAndNeverMasqueradeAsSuccess() {
        let failedUpdate = KeychainService(updateItem: { _, _ in errSecAuthFailed }, addItem: { _ in
            Issue.record("An update failure other than item-not-found must not attempt an add")
            return errSecSuccess
        })
        #expect(throws: KeychainService.Failure.self) { try failedUpdate.set("secret", forAccount: "test") }

        let failedAdd = KeychainService(updateItem: { _, _ in errSecItemNotFound }, addItem: { _ in errSecNotAvailable })
        #expect(throws: KeychainService.Failure.self) { try failedAdd.set("secret", forAccount: "test") }
        let failedDelete = KeychainService(deleteItem: { _ in errSecAuthFailed })
        #expect(throws: KeychainService.Failure.self) { try failedDelete.removeValue(forAccount: "test") }
    }

    @Test func removingAnAlreadyAbsentCredentialIsSuccessful() throws {
        let keychain = KeychainService(deleteItem: { _ in errSecItemNotFound })
        try keychain.removeValue(forAccount: "test")
    }
}
