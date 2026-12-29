import Foundation
import Testing
@testable import Quipu

struct LocalProcessSecurityTests {
    @Test func trustedExecutableAcceptsSystemShellAndRejectsWorldWritableFiles() throws {
        #expect(LocalProcessSecurity.isTrustedExecutable(URL(fileURLWithPath: "/bin/sh")))

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuTrust-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let scriptURL = folder.appendingPathComponent("tool.sh")
        try Data("#!/bin/sh\n".utf8).write(to: scriptURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)
        #expect(LocalProcessSecurity.isTrustedExecutable(scriptURL))
        try FileManager.default.setAttributes([.posixPermissions: 0o777], ofItemAtPath: scriptURL.path)
        #expect(!LocalProcessSecurity.isTrustedExecutable(scriptURL))
    }

    @Test func privateTemporaryItemsUseOwnerOnlyPermissions() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuPrivate-\(UUID())", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try LocalProcessSecurity.createPrivateDirectory(at: folder)
        let fileURL = folder.appendingPathComponent("prompt.txt")
        try LocalProcessSecurity.writePrivate(Data("secret transcript".utf8), to: fileURL)

        let directoryMode = try #require(FileManager.default.attributesOfItem(atPath: folder.path)[.posixPermissions] as? NSNumber)
        let fileMode = try #require(FileManager.default.attributesOfItem(atPath: fileURL.path)[.posixPermissions] as? NSNumber)
        #expect(directoryMode.intValue & 0o777 == 0o700)
        #expect(fileMode.intValue & 0o777 == 0o600)
    }

    @Test func secretRedactionRemovesConfiguredCredentialValues() {
        let redacted = LocalProcessSecurity.redactSecrets(
            in: "failed with token hf-secret-value and leftover text",
            secrets: ["hf-secret-value"]
        )
        #expect(redacted == "failed with token [redacted] and leftover text")
        #expect(LocalProcessSecurity.redactSecrets(in: "short", secrets: ["abc"]) == "short")
    }

    @Test func librarySearchPathSkipsMissingAndWorldWritableDirectories() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuLibs-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.setAttributes([.posixPermissions: 0o777], ofItemAtPath: folder.path)

        let path = LocalProcessSecurity.trustedLibrarySearchPath(candidates: [
            folder.path,
            folder.appendingPathComponent("missing").path,
            "/opt/homebrew/lib"
        ])
        #expect(path?.contains(folder.path) != true)
        if FileManager.default.fileExists(atPath: "/opt/homebrew/lib") {
            #expect(path?.contains("/opt/homebrew/lib") == true)
        }
    }
}
