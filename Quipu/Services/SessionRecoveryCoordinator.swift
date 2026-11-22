import Foundation

struct SessionRecoveryCoordinator {
    let repository: any MeetingRepository

    /// A process cannot reliably finalize its audio containers after an app crash or a forced
    /// quit. On the next launch, turn those stale in-progress states into an actionable state
    /// instead of leaving a meeting permanently labelled as recording/processing. Sessions with
    /// a transcript keep it; sessions with recoverable audio can be transcribed again.
    func recover(_ storedSessions: [MeetingSession], excluding excludedIDs: Set<UUID>) async throws -> [MeetingSession] {
        var recovered = storedSessions
        let abandonedFolders = storedSessions
            .filter { !excludedIDs.contains($0.id) }
            .map { repository.directory(for: $0.id) }
        await Task.detached(priority: .utility) {
            Self.removeProcessingLeftovers(in: abandonedFolders)
        }.value
        let legacyRecoveredTranscriptMessage = "El procesamiento se interrumpió después de guardar la transcripción. Puedes generar o volver a generar reportes."

        for index in recovered.indices {
            var session = recovered[index]
            // `reload()` is also used to refresh the sidebar while a recording is active.
            // That live in-memory session is not abandoned, so it must never be recovered.
            guard !excludedIDs.contains(session.id) else { continue }
            let folder = repository.directory(for: session.id)
            let hasAudio = [session.microphoneFileName, session.systemAudioFileName]
                .compactMap { $0 }
                .contains { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }

            switch session.status {
            case .recording:
                if hasAudio {
                    session.status = .readyToProcess
                    session.errorMessage = String(localized: "La grabación se interrumpió antes de cerrarse. Revisa el audio y vuelve a procesarla.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                } else {
                    session.status = .failed
                    session.errorMessage = String(localized: "La grabación se interrumpió y no se encontró un archivo de audio recuperable.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                }
            case .processing:
                if session.transcript != nil {
                    session.status = .completed
                    // The transcript makes this session fully usable. Persisting an
                    // error for it made completed sessions look broken and could
                    // destabilize the navigation layout when the message rendered.
                    session.errorMessage = nil
                } else if hasAudio {
                    session.status = .readyToProcess
                    session.errorMessage = String(localized: "El procesamiento se interrumpió. El audio quedó guardado y puedes reintentarlo.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                } else {
                    session.status = .failed
                    session.errorMessage = String(localized: "El procesamiento se interrumpió y no se encontró audio ni transcripción para recuperar.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                }
            case .completed where session.errorMessage == legacyRecoveredTranscriptMessage:
                // Clean up the informational recovery message saved by older builds.
                session.errorMessage = nil
            case .readyToProcess, .completed, .failed:
                continue
            }

            try await repository.save(session)
            recovered[index] = session
        }
        return recovered
    }

    /// Whisper, pyannote and the merge service write large intermediate WAV files next to the
    /// session audio and delete them in a `defer`, which never runs if Quipu crashes or is force
    /// quit mid-processing. Each one is a full 16 kHz copy of a recording (often 50–100 MB).
    static func removeProcessingLeftovers(in folders: [URL], fileManager: FileManager = .default) {
        for folder in folders {
            let names = (try? fileManager.contentsOfDirectory(atPath: folder.path)) ?? []
            for name in names where isProcessingLeftover(name) {
                try? fileManager.removeItem(at: folder.appendingPathComponent(name))
            }
        }
    }

    private static func isProcessingLeftover(_ name: String) -> Bool {
        let whisper = name.hasPrefix("whisper-") &&
            (name.hasSuffix("-input.wav") || name.hasSuffix("-output.json") || name.hasSuffix(".log"))
        let diarize = ["diarize-input.wav", "diarize-output.json", "diarize.log"].contains(name)
        let merge = name.hasPrefix("merge-") && name.hasSuffix(".wav")
        return whisper || diarize || merge
    }

}
