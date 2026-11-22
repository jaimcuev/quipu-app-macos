import Foundation
import Testing
@testable import Quipu

struct RepositoryValidationTests {
    @Test func failedCommitRollsBackAChangedSession() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuCommitFailure-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let original = MeetingSession(title: "Before")
        let initial = LocalMeetingRepository(rootURL: root)
        _ = try await initial.create(original)
        let faulty = LocalMeetingRepository(rootURL: root, fileManager: CommitFailureFileManager())
        _ = try await faulty.sessions()
        var changed = original
        changed.title = "After"
        await #expect(throws: (any Error).self) { try await faulty.save(changed) }
        #expect(try await LocalMeetingRepository(rootURL: root).sessions().first?.title == "Before")
    }
    @Test func interruptedRollbackCanBeRetriedWithoutLosingBackup() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuRollbackRetry-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let original = MeetingSession(title: "Original")
        let folder = try await LocalMeetingRepository(rootURL: root).create(original)
        let metadata = folder.appendingPathComponent("metadata.json")
        let old = try Data(contentsOf: metadata)
        let journal = folder.appendingPathComponent(".save-transaction")
        try FileManager.default.createDirectory(at: journal, withIntermediateDirectories: true)
        try old.write(to: journal.appendingPathComponent("metadata.json"))
        try JSONSerialization.data(withJSONObject: ["paths": ["metadata.json"], "existing": ["metadata.json"]])
            .write(to: journal.appendingPathComponent("ready.json"))
        try Data("partial".utf8).write(to: metadata)

        let failing = LocalMeetingRepository(rootURL: root, fileManager: RestoreFailureFileManager())
        await #expect(throws: (any Error).self) { try await failing.sessions() }
        #expect(try Data(contentsOf: journal.appendingPathComponent("metadata.json")) == old)
        let recovered = try await LocalMeetingRepository(rootURL: root).sessions()
        #expect(recovered.first?.title == "Original")
        #expect(try Data(contentsOf: metadata) == old)
    }

    @Test func missingJournalBackupDoesNotDeleteCurrentFile() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuMissingBackup-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let session = MeetingSession(title: "Preserve current")
        let folder = try await LocalMeetingRepository(rootURL: root).create(session)
        let metadata = folder.appendingPathComponent("metadata.json")
        let before = try Data(contentsOf: metadata)
        let journal = folder.appendingPathComponent(".save-transaction")
        try FileManager.default.createDirectory(at: journal, withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: ["paths": ["metadata.json"], "existing": ["metadata.json"]])
            .write(to: journal.appendingPathComponent("ready.json"))
        await #expect(throws: (any Error).self) { try await LocalMeetingRepository(rootURL: root).sessions() }
        #expect(try Data(contentsOf: metadata) == before)
    }
    @Test func interruptedSaveRestoresPreviousFilesAndCommittedSaveIsKept() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuJournal-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let session = MeetingSession(title: "Before")
        let folder = try await LocalMeetingRepository(rootURL: root).create(session)
        let metadata = folder.appendingPathComponent("metadata.json")
        let old = try Data(contentsOf: metadata)
        let journal = folder.appendingPathComponent(".save-transaction")
        try FileManager.default.createDirectory(at: journal, withIntermediateDirectories: true)
        try old.write(to: journal.appendingPathComponent("metadata.json"))
        let manifest = ["paths": ["metadata.json", "transcript.txt"], "existing": ["metadata.json"]]
        try JSONSerialization.data(withJSONObject: manifest).write(to: journal.appendingPathComponent("ready.json"))
        try Data("partial".utf8).write(to: metadata)
        try Data("new".utf8).write(to: folder.appendingPathComponent("transcript.txt"))

        let loaded = try await LocalMeetingRepository(rootURL: root).sessions()
        #expect(loaded.first?.title == "Before")
        #expect(try Data(contentsOf: metadata) == old)
        #expect(!FileManager.default.fileExists(atPath: folder.appendingPathComponent("transcript.txt").path))
        #expect(!FileManager.default.fileExists(atPath: journal.path))

        let committed = folder.appendingPathComponent(".save-committed")
        try FileManager.default.createDirectory(at: committed, withIntermediateDirectories: true)
        try Data("obsolete backup".utf8).write(to: committed.appendingPathComponent("metadata.json"))
        #expect(try await LocalMeetingRepository(rootURL: root).sessions().first?.title == "Before")
        #expect(!FileManager.default.fileExists(atPath: committed.path))
    }
    @Test func mismatchedSessionIDsAndEscapingAudioPathsAreIgnored() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuValidation-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = LocalMeetingRepository(rootURL: root)
        let valid = MeetingSession(title: "Valid")
        let folder = try await repository.create(valid)
        // Two folders with the same metadata used to trap in Dictionary(uniqueKeysWithValues:).
        try FileManager.default.copyItem(at: folder, to: root.appendingPathComponent(UUID().uuidString))
        let unsafe = MeetingSession(title: "Unsafe", systemAudioFileName: "../outside.m4a")
        _ = try await repository.create(unsafe)
        let linked = MeetingSession(title: "Linked", systemAudioFileName: "linked.m4a")
        let linkedFolder = try await repository.create(linked)
        try FileManager.default.createSymbolicLink(at: linkedFolder.appendingPathComponent("linked.m4a"),
                                                 withDestinationURL: root.appendingPathComponent("outside.m4a"))
        let reloaded = try await LocalMeetingRepository(rootURL: root).sessions()
        #expect(reloaded.map(\.id) == [valid.id])
    }

    @Test func invalidAdoptionLeavesInboxIntactAndCanBeRetried() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuAdoption-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let inbox = ICloudInbox(rootURL: root.appendingPathComponent("Inbox"))
        let phone = LocalMeetingRepository(rootURL: inbox.rootURL)
        let mac = LocalMeetingRepository(rootURL: root.appendingPathComponent("Mac"))
        var session = MeetingSession(title: "Retry", status: .readyToProcess, systemAudioFileName: "../outside.m4a")
        let source = try await phone.create(session)
        let importer = ICloudInboxImporter(inbox: inbox, repository: mac)
        try Data("audio".utf8).write(to: inbox.rootURL.appendingPathComponent("outside.m4a"))
        #expect(await importer.importReady().isEmpty)
        #expect(inbox.contains(session.id))
        #expect(!FileManager.default.fileExists(atPath: mac.directory(for: session.id).path))

        // Correct the delivery and retry: the rejected copy must not block the valid one.
        session.systemAudioFileName = "recording.m4a"
        try await phone.save(session)
        try Data("audio".utf8).write(to: source.appendingPathComponent("recording.m4a"))
        #expect(await importer.importReady().map(\.id) == [session.id])
        #expect(!inbox.contains(session.id))
    }

    @Test func existingUnreadableDestinationDoesNotDiscardTheInboxCopy() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuBlockedImport-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let inbox = ICloudInbox(rootURL: root.appendingPathComponent("Inbox"))
        let phone = LocalMeetingRepository(rootURL: inbox.rootURL)
        let mac = LocalMeetingRepository(rootURL: root.appendingPathComponent("Mac"))
        let session = MeetingSession(title: "Keep source", status: .readyToProcess, systemAudioFileName: "recording.m4a")
        let source = try await phone.create(session)
        try Data("audio".utf8).write(to: source.appendingPathComponent("recording.m4a"))
        try FileManager.default.createDirectory(at: mac.directory(for: session.id), withIntermediateDirectories: true)
        #expect(await ICloudInboxImporter(inbox: inbox, repository: mac).importReady().isEmpty)
        #expect(inbox.contains(session.id))
    }
}

private final class RestoreFailureFileManager: FileManager, @unchecked Sendable {
    override func copyItem(at srcURL: URL, to dstURL: URL) throws {
        if srcURL.deletingLastPathComponent().lastPathComponent == ".save-transaction" {
            throw CocoaError(.fileWriteOutOfSpace)
        }
        try super.copyItem(at: srcURL, to: dstURL)
    }
}

private final class CommitFailureFileManager: FileManager, @unchecked Sendable {
    private var shouldFail = true
    override func moveItem(at srcURL: URL, to dstURL: URL) throws {
        if shouldFail && srcURL.lastPathComponent == ".save-transaction" {
            shouldFail = false
            throw CocoaError(.fileWriteOutOfSpace)
        }
        try super.moveItem(at: srcURL, to: dstURL)
    }
}
