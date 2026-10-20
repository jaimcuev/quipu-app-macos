import AVFoundation
import Foundation
import Testing
@testable import Quipu

struct EnglishDefaultsTests {
    @Test(arguments: [TranscriptionLanguage.english, .spanish, .automatic])
    func whisperReceivesTheSelectedLanguage(language: TranscriptionLanguage) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuWhisperLanguage-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let executable = root.appendingPathComponent("whisper-stub.sh")
        let script = #"""
        #!/bin/sh
        while [ "$#" -gt 0 ]; do
            case "$1" in
                -l) language="$2"; shift ;;
                -of) output="$2"; shift ;;
            esac
            shift
        done
        printf '%s' "$language" > "$(dirname "$0")/language.txt"
        printf '%s' '{"transcription":[{"timestamps":{"from":"00:00:00.000","to":"00:00:00.500"},"text":"Hello from the test."}]}' > "${output}.json"
        """#
        try Data(script.utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let model = root.appendingPathComponent("model.bin")
        FileManager.default.createFile(atPath: model.path, contents: nil)
        let modelHandle = try FileHandle(forWritingTo: model)
        try modelHandle.truncate(atOffset: 100_000_001)
        try modelHandle.close()

        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16_000))
        buffer.frameLength = 16_000
        let samples = try #require(buffer.floatChannelData?[0])
        for index in 0..<16_000 { samples[index] = 0.2 * sin(Float(index) * 0.1) }
        let audioURL = root.appendingPathComponent("sample.wav")
        do {
            let audio = try AVAudioFile(forWriting: audioURL, settings: format.settings)
            try audio.write(from: buffer)
        }
        let transcript = try await LocalWhisperTranscriptionService(
            language: language, executableURL: executable, modelURL: model
        ).transcribe(microphoneURL: audioURL, systemAudioURL: nil, duration: 1)
        #expect(try String(contentsOf: root.appendingPathComponent("language.txt"), encoding: .utf8) == (language.code ?? "auto"))
        #expect(transcript.segments.first?.text == "Hello from the test.")
        #expect(transcript.segments.first?.speaker == "You")
    }

    @Test(arguments: [false, true])
    func sourceAlignmentSupportsEnglishAndLegacySpeakerLabels(legacy: Bool) async throws {
        let microphone = legacy ? "Tú" : "You"
        let system = legacy ? "Hablante 1" : "Speaker 1"
        let original = MeetingTranscript(segments: [
            TranscriptSegment(startTime: 0, endTime: 1, speaker: microphone, text: "First contribution"),
            TranscriptSegment(startTime: 0, endTime: 1, speaker: system, text: "Second contribution")
        ], engine: "Test")
        let pipeline = MeetingProcessingPipeline(transcription: MockTranscriptionService(), diarization: PassthroughDiarizationService())
        let result = try await pipeline.run(
            microphoneURL: nil, systemAudioURL: nil, duration: 10,
            microphoneStartOffset: 2, systemAudioStartOffset: 4,
            sourceMode: .both, speakerActivity: [], pretranscribed: original,
            onStageChange: { _ in }
        )
        #expect(result.transcript.segments.map(\.startTime) == [2, 4])
        #expect(result.transcript.segments.map(\.speaker) == [microphone, system])
    }

    @Test func newReportsUseEnglishWhileCustomContentIsPreserved() throws {
        #expect(ReportTemplate.general.name == "General report")
        #expect(ReportTemplate.general.sections.first?.title == "Executive summary")
        #expect(ReportPromptKit.safetyPreamble.contains("Write in English unless"))
        let custom = ReportTemplate(name: "Mi plantilla", instructions: "Responde en español.", sections: [
            ReportSectionSpec(key: "resumen", title: "Resumen", kind: .text)
        ])
        let saved = try JSONEncoder().encode(custom)
        #expect(try JSONDecoder().decode(ReportTemplate.self, from: saved) == custom)
    }
}
