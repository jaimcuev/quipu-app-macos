import AVFoundation
import Foundation
import Testing
@testable import Quipu

struct SessionAudioInspectorTests {
    @Test func validatesFilesAndSelectsOnlyRequestedUsableTracks() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuInspection-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let mic = folder.appendingPathComponent("microphone.wav")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        do {
            let file = try AVAudioFile(forWriting: mic, settings: format.settings)
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1600))
            buffer.frameLength = 1600
            try file.write(from: buffer)
        }
        try Data().write(to: folder.appendingPathComponent("empty.wav"))
        try Data("not audio".utf8).write(to: folder.appendingPathComponent("bad.wav"))
        let inspector = SessionAudioInspector()
        let validations = await inspector.validate(in: folder, fileNames: ["microphone.wav", "missing.wav", "empty.wav", "bad.wav"])
        #expect(validations.map(\.status) == [.valid, .missing, .empty, .unreadable])
        var session = MeetingSession(title: "Test", microphoneFileName: "microphone.wav", systemAudioFileName: "missing.wav")
        let both = try inspector.select(session: session, folder: folder, validations: validations, mode: .bothDeduplicated)
        #expect(both.microphone == mic)
        #expect(both.systemAudio == nil)
        #expect(throws: SessionAudioInspector.Failure.self) {
            try inspector.select(session: session, folder: folder, validations: validations, mode: .systemOnly)
        }
        session.systemAudioFileName = "microphone.wav"
        let system = try inspector.select(session: session, folder: folder, validations: validations, mode: .systemOnly)
        #expect(system.microphone == nil)
        #expect(system.systemAudio == mic)
    }
}
