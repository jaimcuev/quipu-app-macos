import Foundation

/// Shared checks for CLI execution and local files that can contain meeting content.
enum LocalProcessSecurity {
    static let inheritedSecretKeys: Set<String> = [
        ProviderCredentials.elevenLabs.account,
        ProviderCredentials.bob.account,
        ProviderCredentials.huggingFace.account
    ]

    static let blockedLoaderKeys: Set<String> = [
        "DYLD_INSERT_LIBRARIES",
        "DYLD_LIBRARY_PATH",
        "DYLD_FRAMEWORK_PATH",
        "DYLD_FORCE_FLAT_NAMESPACE",
        "DYLD_IMAGE_SUFFIX",
        "LD_PRELOAD",
        "LD_LIBRARY_PATH"
    ]

    static func sanitizedEnvironment(_ environment: [String: String]) -> [String: String] {
        var sanitized = environment
        for key in inheritedSecretKeys.union(blockedLoaderKeys) {
            sanitized.removeValue(forKey: key)
        }
        return sanitized
    }

    /// Accepts binaries owned by root or the current user that are not writable by group or others.
    /// Homebrew directories are often group-writable, so this checks the resolved file rather than its parents.
    static func isTrustedExecutable(_ url: URL, fileManager: FileManager = .default) -> Bool {
        let resolved = url.resolvingSymlinksInPath()
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: resolved.path, isDirectory: &isDirectory),
              !isDirectory.boolValue,
              fileManager.isExecutableFile(atPath: resolved.path),
              let attributes = try? fileManager.attributesOfItem(atPath: resolved.path),
              isOwnedByRootOrCurrentUser(attributes),
              let permissions = posixPermissions(attributes),
              permissions & 0o022 == 0
        else { return false }
        return true
    }

    /// Library directories used for `DYLD_LIBRARY_PATH`. Missing paths are ignored; world-writable
    /// directories are rejected because another local account could plant a dylib there.
    static func trustedLibrarySearchPath(
        candidates: [String] = ["/opt/homebrew/lib", "/usr/local/lib"],
        fileManager: FileManager = .default
    ) -> String? {
        let trusted = candidates.compactMap { path -> String? in
            let resolved = URL(fileURLWithPath: path).resolvingSymlinksInPath()
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: resolved.path, isDirectory: &isDirectory),
                  isDirectory.boolValue,
                  let attributes = try? fileManager.attributesOfItem(atPath: resolved.path),
                  isOwnedByRootOrCurrentUser(attributes),
                  let permissions = posixPermissions(attributes),
                  permissions & 0o002 == 0
            else { return nil }
            return resolved.path
        }
        return trusted.isEmpty ? nil : trusted.joined(separator: ":")
    }

    static func redactSecrets(in text: String, secrets: [String] = currentSecrets()) -> String {
        secrets.reduce(text) { partial, secret in
            guard secret.count >= 8 else { return partial }
            return partial.replacingOccurrences(of: secret, with: "[redacted]")
        }
    }

    static func currentSecrets() -> [String] {
        [ProviderCredentials.elevenLabs, ProviderCredentials.bob, ProviderCredentials.huggingFace].compactMap { $0.value() }
    }

    static func createPrivateDirectory(at url: URL, fileManager: FileManager = .default) throws {
        try fileManager.createDirectory(
            at: url,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
    }

    static func createPrivateFile(at url: URL, contents: Data? = nil, fileManager: FileManager = .default) throws {
        let created = fileManager.createFile(
            atPath: url.path,
            contents: contents,
            attributes: [.posixPermissions: 0o600]
        )
        if !created {
            if let contents {
                try writePrivate(contents, to: url, fileManager: fileManager)
                return
            }
            throw CocoaError(.fileWriteUnknown)
        }
        try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    static func writePrivate(_ data: Data, to url: URL, fileManager: FileManager = .default) throws {
        try data.write(to: url, options: .atomic)
        try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    static func restrictExistingFile(at url: URL, fileManager: FileManager = .default) throws {
        try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private static func isOwnedByRootOrCurrentUser(_ attributes: [FileAttributeKey: Any]) -> Bool {
        guard let owner = (attributes[.ownerAccountID] as? NSNumber)?.uint32Value else { return false }
        return owner == 0 || owner == getuid()
    }

    private static func posixPermissions(_ attributes: [FileAttributeKey: Any]) -> Int? {
        (attributes[.posixPermissions] as? NSNumber)?.intValue
    }
}
