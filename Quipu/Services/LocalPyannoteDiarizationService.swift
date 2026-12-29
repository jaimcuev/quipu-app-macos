import Foundation

/// Splits the generic "Speaker N" bucket (everyone captured via system audio) into
/// distinct speakers using pyannote.audio, running fully offline in a local Python venv
/// at ~/Library/Application Support/Quipu/pyannote-venv (see RuntimeDiagnosticsService).
///
/// Any missing prerequisite (venv, model, HF token, or a processing failure) preserves the
/// original transcript rather than failing the whole pipeline. The outcome is returned so the
/// UI can clearly distinguish that fallback from successful speaker identification.
struct LocalPyannoteDiarizationService: SpeakerDiarizationService {
    private struct DiarizationTurn: Decodable {
        let start: Double
        let end: Double
        let speaker: String
    }

    /// Same generous ceiling as whisper.cpp — pyannote's model inference scales with audio length.
    private static let timeout: TimeInterval = 1_800

    private let preparation = AudioPreparationService()

    func diarize(_ transcript: MeetingTranscript, systemAudioURL: URL?) async throws -> DiarizationResult {
        try await runCancellable { token in
            try diarizeLocally(transcript, systemAudioURL: systemAudioURL, cancellationToken: token)
        }
    }

    /// Throws only `CancellationError` (when the user cancels); any other prerequisite or
    /// processing failure falls back to the original transcript, since diarization is an
    /// enhancement, not a requirement, for a usable transcript (see the type-level doc comment).
    private func diarizeLocally(
        _ transcript: MeetingTranscript,
        systemAudioURL: URL?,
        cancellationToken: ProcessCancellationToken
    ) throws -> DiarizationResult {
        guard let systemAudioURL, FileManager.default.fileExists(atPath: systemAudioURL.path) else {
            return result(transcript, .notNeeded, String(localized: "La sesión no tiene audio del sistema para separar voces.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        guard transcript.segments.contains(where: { TranscriptSpeaker.isGeneric($0.speaker) }) else {
            return result(transcript, .notNeeded, String(localized: "La transcripción ya no contiene etiquetas genéricas de hablante.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        guard let pythonURL = RuntimeDiagnosticsService.pyannotePythonURL() else {
            return result(transcript, .unavailable, String(localized: "No se encontró el entorno local de pyannote.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        guard let token = RuntimeDiagnosticsService.hfToken() else {
            return result(transcript, .unavailable, String(localized: "Falta el token de Hugging Face necesario para el modelo local.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }

        let folder = systemAudioURL.deletingLastPathComponent()
        let inputURL = folder.appendingPathComponent("diarize-input.wav")
        let outputURL = folder.appendingPathComponent("diarize-output.json")
        let logURL = folder.appendingPathComponent("diarize.log")
        defer {
            try? FileManager.default.removeItem(at: inputURL)
            try? FileManager.default.removeItem(at: outputURL)
            try? FileManager.default.removeItem(at: logURL)
        }

        do {
            try preparation.prepare(inputURL: systemAudioURL, outputURL: inputURL)
            try LocalProcessSecurity.restrictExistingFile(at: inputURL)
            try Self.writeScriptIfNeeded()
        } catch {
            return result(transcript, .failed, String(localized: "No se pudo preparar el audio para identificar hablantes.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }

        try? LocalProcessSecurity.createPrivateFile(at: logURL)
        guard let logHandle = try? FileHandle(forWritingTo: logURL) else {
            return result(transcript, .failed, String(localized: "No se pudo iniciar el registro de diarización.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        defer { try? logHandle.close() }

        let process = Process()
        process.executableURL = pythonURL
        process.arguments = [Self.scriptURL.path, inputURL.path, outputURL.path]
        var environment = RuntimeDiagnosticsService.commandEnvironment(for: pythonURL)
        environment["HF_TOKEN"] = token
        // torchcodec (pyannote's audio decoder) dlopens FFmpeg's shared libs via @rpath,
        // which only resolves if Homebrew's lib directory is on DYLD_LIBRARY_PATH — the
        // GUI app doesn't inherit a shell's environment, so this must be set explicitly.
        if let libraryPath = LocalProcessSecurity.trustedLibrarySearchPath() {
            environment["DYLD_LIBRARY_PATH"] = libraryPath
        }
        process.environment = environment
        process.standardOutput = logHandle
        process.standardError = logHandle

        do {
            try process.run()
            cancellationToken.register(process)
            try process.waitUntilExit(timeout: Self.timeout)
        } catch {
            if cancellationToken.wasCancelled { throw CancellationError() }
            return result(transcript, .failed, String(localized: "Pyannote no pudo completar la identificación de hablantes.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        if cancellationToken.wasCancelled { throw CancellationError() }

        guard process.terminationStatus == 0,
              let data = try? Data(contentsOf: outputURL),
              let turns = try? JSONDecoder().decode([DiarizationTurn].self, from: data),
              !turns.isEmpty
        else { return result(transcript, .noSpeakersDetected, String(localized: "Pyannote no encontró voces separables en el audio del sistema.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) }

        return result(
            Self.apply(turns: turns, to: transcript),
            .applied,
            String(localized: "Pyannote separó las voces detectadas localmente.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
            speakerCount: Set(turns.map(\.speaker)).count
        )
    }

    private func result(
        _ transcript: MeetingTranscript,
        _ status: SpeakerDiarizationStatus,
        _ detail: String,
        speakerCount: Int? = nil
    ) -> DiarizationResult {
        DiarizationResult(
            transcript: transcript,
            status: status,
            detail: detail,
            detectedSpeakerCount: speakerCount
        )
    }

    private static func apply(turns: [DiarizationTurn], to transcript: MeetingTranscript) -> MeetingTranscript {
        var labelByRawSpeaker: [String: String] = [:]
        var nextIndex = 1
        func label(for rawSpeaker: String) -> String {
            if let existing = labelByRawSpeaker[rawSpeaker] { return existing }
            let name = TranscriptSpeaker.generic(nextIndex)
            labelByRawSpeaker[rawSpeaker] = name
            nextIndex += 1
            return name
        }

        var updated = transcript
        updated.segments = transcript.segments.map { segment in
            guard TranscriptSpeaker.isGeneric(segment.speaker) else { return segment }
            let segmentDuration = max(0.1, segment.endTime - segment.startTime)
            var overlapByRawSpeaker: [String: Double] = [:]
            for turn in turns {
                let overlap = max(0, min(segment.endTime, turn.end) - max(segment.startTime, turn.start))
                guard overlap > 0 else { continue }
                overlapByRawSpeaker[turn.speaker, default: 0] += overlap
            }
            guard let best = overlapByRawSpeaker.max(by: { $0.value < $1.value }),
                  best.value / segmentDuration >= 0.35
            else { return segment }
            var attributed = segment
            attributed.speaker = label(for: best.key)
            return attributed
        }
        return updated
    }

    private static var scriptURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return support.appendingPathComponent("Quipu/pyannote-venv/diarize.py")
    }

    private static func writeScriptIfNeeded() throws {
        let url = scriptURL
        guard let existing = try? String(contentsOf: url, encoding: .utf8), existing == scriptContents else {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try scriptContents.write(to: url, atomically: true, encoding: .utf8)
            return
        }
    }

    private static let scriptContents = """
    #!/usr/bin/env python3
    import json
    import os
    import sys

    def main():
        if len(sys.argv) != 3:
            print("usage: diarize.py <input.wav> <output.json>", file=sys.stderr)
            sys.exit(1)
        input_path, output_path = sys.argv[1], sys.argv[2]
        token = os.environ.get("HF_TOKEN")
        if not token:
            print("HF_TOKEN not set", file=sys.stderr)
            sys.exit(1)

        import torch
        from pyannote.audio import Pipeline

        pipeline = Pipeline.from_pretrained("pyannote/speaker-diarization-3.1", token=token)
        if torch.backends.mps.is_available():
            pipeline.to(torch.device("mps"))

        output = pipeline(input_path)
        annotation = getattr(output, "speaker_diarization", output)
        segments = [
            {"start": turn.start, "end": turn.end, "speaker": speaker}
            for turn, _, speaker in annotation.itertracks(yield_label=True)
        ]
        with open(output_path, "w") as handle:
            json.dump(segments, handle)

    if __name__ == "__main__":
        main()
    """
}
