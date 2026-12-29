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

    @Test func savedCredentialsRequestWhenUnlockedThisDeviceOnly() throws {
        var added: [String: Any] = [:]
        var updated: [String: Any] = [:]
        let keychain = KeychainService(
            updateItem: { _, attributes in
                updated = attributes as? [String: Any] ?? [:]
                return errSecItemNotFound
            },
            addItem: { item in
                added = item as? [String: Any] ?? [:]
                return errSecSuccess
            }
        )
        try keychain.set("secret", forAccount: "test")
        let accessible = kSecAttrAccessibleWhenUnlockedThisDeviceOnly as String
        #expect(updated[kSecAttrAccessible as String] as? String == accessible)
        #expect(added[kSecAttrAccessible as String] as? String == accessible)
    }
}
