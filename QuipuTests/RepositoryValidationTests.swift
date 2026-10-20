import Foundation
import Testing
@testable import Quipu

struct RepositoryValidationTests {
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
