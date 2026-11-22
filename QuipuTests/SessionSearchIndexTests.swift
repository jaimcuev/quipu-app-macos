import Foundation
import Darwin
import Testing
@testable import Quipu

struct SessionSearchIndexTests {
    @Test func searchNormalizesTitleParticipantsAndTranscript() {
        let transcript = MeetingTranscript(segments: [TranscriptSegment(startTime: 0, endTime: 1, speaker: "Ana", text: "Próximos pasos")], engine: "test")
        let session = MeetingSession(title: "Reunión", participants: ["José"], transcript: transcript)
        let value = SessionSearchIndex.build([session])[session.id] ?? ""
        #expect(value.contains(SessionSearchIndex.normalize("REUNION")))
        #expect(value.contains(SessionSearchIndex.normalize("jose")))
        #expect(value.contains(SessionSearchIndex.normalize("PROXIMOS")))
    }

    @Test func buildsSyntheticLargeLibraryIndex() {
        let segments = (0..<100).map { index in
            TranscriptSegment(startTime: Double(index), endTime: Double(index + 1), speaker: "Speaker", text: "Synthetic meeting discussion and follow-up number \(index).")
        }
        let transcript = MeetingTranscript(segments: segments, engine: "test")
        let sessions = (0..<1000).map { MeetingSession(title: "Meeting \($0)", participants: ["Ana", "Luis"], transcript: transcript) }
        let start = ContinuousClock.now
        let index = SessionSearchIndex.build(sessions)
        let elapsed = start.duration(to: .now)
        let bytes = index.values.reduce(0) { $0 + $1.utf8.count }
        print("Quipu search benchmark: 1000 meetings, 100 segments each; index \(bytes) UTF-8 bytes; build \(elapsed)")
        #expect(index.count == sessions.count)
        #expect(index.values.allSatisfy { $0.contains("follow-up") })
    }

    @Test func storesAndReloadsSyntheticLibrary() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuLibraryBenchmark-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let segments = (0..<25).map { index in
            TranscriptSegment(startTime: Double(index), endTime: Double(index + 1), speaker: "Speaker", text: "Synthetic discussion point \(index).")
        }
        let transcript = MeetingTranscript(segments: segments, engine: "test")
        let repository = LocalMeetingRepository(rootURL: root)
        for index in 0..<1000 {
            _ = try await repository.create(MeetingSession(title: "Meeting \(index)", status: .completed, transcript: transcript))
        }
        let fresh = LocalMeetingRepository(rootURL: root)
        let memoryBefore = residentBytes()
        let startLoad = ContinuousClock.now
        let loaded = try await fresh.sessions()
        let loadTime = startLoad.duration(to: .now)
        let startIndex = ContinuousClock.now
        let search = SessionSearchIndex.build(loaded)
        let indexTime = startIndex.duration(to: .now)
        var edited = try #require(loaded.first)
        edited.title = "Renamed"
        let startSave = ContinuousClock.now
        try await fresh.save(edited)
        let saveTime = startSave.duration(to: .now)
        let memoryDelta = Int64(residentBytes()) - Int64(memoryBefore)
        print("Quipu library benchmark: 1000 meetings, 25 segments each; load \(loadTime); index \(indexTime); rename save \(saveTime); indexed text \(search.values.reduce(0) { $0 + $1.utf8.count }) UTF-8 bytes; resident delta \(memoryDelta) bytes")
        #expect(loaded.count == 1000)
        #expect(search.count == 1000)
        #expect(try await fresh.sessions().contains { $0.id == edited.id && $0.title == "Renamed" })
    }

    private func residentBytes() -> UInt64 {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.resident_size : 0
    }
}
