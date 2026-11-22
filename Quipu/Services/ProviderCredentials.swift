import Foundation

/// A provider secret stored in Keychain, with an optional development environment fallback.
struct ProviderCredential: Sendable {
    let account: String

    func isConfigured(keychain: KeychainService = KeychainService(), environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        keychain.containsValue(forAccount: account) || environment[account]?.isEmpty == false
    }

    func value(keychain: KeychainService = KeychainService(), environment: [String: String] = ProcessInfo.processInfo.environment) -> String? {
        if let stored = keychain.string(forAccount: account), !stored.isEmpty { return stored }
        guard let value = environment[account], !value.isEmpty else { return nil }
        return value
    }

    func save(_ value: String, keychain: KeychainService = KeychainService()) throws {
        try keychain.set(value, forAccount: account)
    }

    func remove(keychain: KeychainService = KeychainService()) throws {
        try keychain.removeValue(forAccount: account)
    }
}

enum ProviderCredentials {
    static let elevenLabs = ProviderCredential(account: "ELEVENLABS_API_KEY")
    static let bob = ProviderCredential(account: "BOB_API_KEY")
    static let huggingFace = ProviderCredential(account: "HF_TOKEN")
}
