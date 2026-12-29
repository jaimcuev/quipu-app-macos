import AVFoundation
import Combine
import Foundation
import Testing
@testable import Quipu

struct QuipuTests {
    @MainActor
    @Test func liveCoordinatorIgnoresEventsQueuedBeforeARecordingWasCancelled() async {
        let feed = LiveTranscriptFeed()
        let coordinator = LiveTranscriptionCoordinator(feed: feed, microphone: StubCaptureService(permission: true), systemAudio: StubCaptureService(permission: true))
        let service = FakeLiveTranscriptionService(isComplete: true)
        coordinator.begin(service)
        coordinator.attach(service, to: .microphone, speaker: "Old", echo: EchoReference())
        coordinator.cancel()
        coordinator.begin(service)
        coordinator.attach(service, to: .microphone, speaker: "New", echo: EchoReference())
        for _ in 0..<20 {
            if !feed.segments.isEmpty { break }
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(feed.segments.map(\.speaker) == ["New"])
        coordinator.cancel()
    }
    @Test func projectCoordinatorRejectsDuplicateNamesAndPersistsChanges() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuProjectCoordinator-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ProjectStore(url: root.appendingPathComponent("projects.json"))
        let coordinator = ProjectCoordinator(store: store)
        let initial = [MeetingProject.default]
        let created = try #require(try coordinator.create(name: "  Equipo  ", clientName: " Cliente ", projects: initial))
        #expect(created.projects.first(where: { $0.id == created.selectedID })?.clientName == "Cliente")
        #expect(throws: ProjectCoordinator.Failure.self) {
            try coordinator.create(name: "equipo", clientName: nil, projects: created.projects)
        }
        #expect(store.load().contains { $0.id == created.selectedID && $0.name == "Equipo" })
    }

    @Test func projectContextUsesOrderedOriginalMeetingsAndPersistsVersions() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuContextCoordinator-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ProjectContextStore(url: root.appendingPathComponent("contexts.json"))
        let coordinator = ProjectContextCoordinator(store: store)
        let project = MeetingProject(name: "Test")
        let segment = TranscriptSegment(startTime: 0, endTime: 1, speaker: "A", text: "Original")
        let transcript = MeetingTranscript(segments: [segment], engine: "test")
        let later = MeetingSession(projectID: project.id, title: "Later", startedAt: Date(timeIntervalSince1970: 20), duration: 2, transcript: transcript)
        let earlier = MeetingSession(projectID: project.id, title: "Earlier", startedAt: Date(timeIntervalSince1970: 10), duration: 2, transcript: transcript)
        let request = try coordinator.prepare(project: project, sessions: [later, earlier])
        #expect(request.sourceSessions.map(\.id) == [earlier.id, later.id])
        #expect(request.transcript.segments.filter { $0.text == "Original" }.count == 2)
        let history = try await coordinator.generate(request, history: [:], service: StubAnalysisService())
        let updated = try await coordinator.generate(request, history: history, service: StubAnalysisService())
        #expect(updated[project.id]?.count == 2)
        #expect(store.load()[project.id]?.first?.sourceSessionIDs == [earlier.id, later.id])
        await #expect(throws: CancellationError.self) {
            try await coordinator.generate(request, history: updated, service: CancelledAnalysisService())
        }
        #expect(store.load()[project.id]?.count == 2)
    }
    @MainActor
    @Test func failedTranscriptSaveDoesNotCreateAnUndoStep() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuEditFailure-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = FailingCaptureSaveRepository(root: root)
        let segment = TranscriptSegment(startTime: 0, endTime: 1, speaker: "A", text: "Before")
        let session = MeetingSession(title: "Test", status: .completed, transcript: MeetingTranscript(segments: [segment], engine: "test"))
        _ = try await repository.create(session)
        let model = AppModel(repository: repository, checksRuntimeOnLaunch: false)
        await model.reload()
        await model.editTranscriptSegment(in: session, id: segment.id, text: "After")
        #expect(!model.canUndoTranscript(in: session))
        #expect(model.sessions.first?.transcript?.segments.first?.text == "Before")
        #expect(model.alertMessage != nil)
    }
    @MainActor
    @Test func modelPreferencesCanBeIsolatedFromStandardDefaults() throws {
        let suiteName = "QuipuTests.Preferences.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let oldStandard = UserDefaults.standard.string(forKey: "analysisProvider")
        let model = AppModel(checksRuntimeOnLaunch: false, preferences: defaults)
        model.analysisProvider = .claude
        #expect(defaults.string(forKey: "analysisProvider") == "claude")
        #expect(UserDefaults.standard.string(forKey: "analysisProvider") == oldStandard)
    }
    @MainActor
    @Test func recordingStopsIfSavingTheStartedSourceFails() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuCaptureSaveFailure-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = FailingCaptureSaveRepository(root: root)
        let microphone = StubCaptureService(permission: true)
        let system = StubCaptureService(permission: true)
        let model = AppModel(repository: repository, microphone: microphone, systemAudio: system, checksRuntimeOnLaunch: false)
        await model.startRecording(title: "Test", participants: [])
        #expect(microphone.started)
        #expect(microphone.stopped)
        #expect(!system.started)
        #expect(!model.isRecording)
        if case .failed = model.phase { } else { Issue.record("A save failure must stop recording") }
        let saved = try await repository.sessions()
        #expect(saved.first?.status == .failed)
        #expect(saved.first?.microphoneFileName == "microphone.m4a")
    }
    @MainActor
    @Test func recordingStopsBothSourcesWhenFinalSetupSaveFails() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuCaptureFinalSaveFailure-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = FailingCaptureSaveRepository(root: root, failOnSave: 3)
        let microphone = StubCaptureService(permission: true)
        let system = StubCaptureService(permission: true)
        let model = AppModel(repository: repository, microphone: microphone, systemAudio: system, checksRuntimeOnLaunch: false)
        await model.startRecording(title: "Test", participants: [])
        #expect(microphone.started && microphone.stopped)
        #expect(system.started && system.stopped)
        #expect(!model.isRecording)
        let saved = try await repository.sessions()
        #expect(saved.first?.status == .failed)
        #expect(saved.first?.microphoneFileName == "microphone.m4a")
        #expect(saved.first?.systemAudioFileName == "system-audio.m4a")
    }
    @Test func transcriptHistoryIsIsolatedPerMeetingAndClearedWhenRemoved() {
        let first = UUID()
        let second = UUID()
        let original = [TranscriptSegment(startTime: 0, endTime: 1, speaker: "A", text: "original")]
        let edited = [TranscriptSegment(startTime: 0, endTime: 1, speaker: "A", text: "edited")]
        var history = TranscriptEditHistory(limit: 2)
        history.recordEdit(previous: original, for: first)
        history.recordEdit(previous: edited, for: second)
        #expect(history.undo(current: edited, for: first) == original)
        #expect(history.canRedo(first))
        #expect(history.canUndo(second))
        history.recordEdit(previous: original, for: first)
        #expect(!history.canRedo(first))
        history.remove(first)
        #expect(!history.canUndo(first))
        #expect(!history.canRedo(first))
        #expect(history.canUndo(second))
    }
    @MainActor
    @Test func removingOriginalAudioDeletesBothTracksAndPreservesFailedReferences() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuAudioRemoval-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let mic = folder.appendingPathComponent("mic.m4a")
        let system = folder.appendingPathComponent("system.m4a")
        try Data([1]).write(to: mic)
        try Data([2]).write(to: system)
        var session = MeetingSession(title: "Test")
        session.microphoneFileName = mic.lastPathComponent
        session.systemAudioFileName = system.lastPathComponent

        let failures = SessionProcessingCoordinator.removeOriginalAudio(from: &session, in: folder) { url in
            if url == system { throw CocoaError(.fileWriteNoPermission) }
            try FileManager.default.removeItem(at: url)
        }
        #expect(failures == [system.lastPathComponent])
        #expect(session.microphoneFileName == nil)
        #expect(session.systemAudioFileName == system.lastPathComponent)
        #expect(!FileManager.default.fileExists(atPath: mic.path))
        #expect(FileManager.default.fileExists(atPath: system.path))

        #expect(SessionProcessingCoordinator.removeOriginalAudio(from: &session, in: folder).isEmpty)
        #expect(session.systemAudioFileName == nil)
        #expect(!FileManager.default.fileExists(atPath: system.path))
    }
    @Test func audioMonitorPreservesBriefAudibleSignalsBetweenRefreshes() {
        let monitor = AudioLevelMonitor()
        let audibleAt = Date(timeIntervalSince1970: 100)
        monitor.record(0.5, from: .microphone, at: audibleAt)
        monitor.record(0, from: .microphone, at: audibleAt.addingTimeInterval(0.01))
        monitor.record(0.3, from: .systemAudio, at: audibleAt)
        let snapshot = monitor.snapshot()
        #expect(snapshot.levels.microphone == 0)
        #expect(snapshot.microphoneLastAudibleAt == audibleAt)
        #expect(snapshot.levels.systemAudio == 0.3)

        monitor.reset(.microphone)
        #expect(monitor.snapshot().microphoneLastAudibleAt == nil)
        #expect(monitor.snapshot().levels.systemAudio == 0.3)
        monitor.reset()
        #expect(monitor.snapshot().levels == AudioLevels())
        #expect(monitor.snapshot().systemAudioLastAudibleAt == nil)
    }

    @MainActor
    @Test func audioBufferBurstsDoNotInvalidateTheAppModel() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuLevelTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let microphone = StubCaptureService(permission: true)
        let system = StubCaptureService(permission: true)
        let model = AppModel(repository: LocalMeetingRepository(rootURL: root),
                             microphone: microphone, systemAudio: system)
        await model.startRecording(title: "Niveles", participants: [])
        #expect(model.phase == .recording)
        var notifications = 0
        let subscription = model.objectWillChange.sink { notifications += 1 }
        for _ in 0 ..< 1_000 {
            microphone.levelHandler?(0.5)
            system.levelHandler?(0.3)
        }
        #expect(model.audioLevels.value == AudioLevels())
        model.refreshRecordingIndicators()
        #expect(model.audioLevels.value == AudioLevels(microphone: 0.5, systemAudio: 0.3))
        #expect(notifications == 0)
        subscription.cancel()

        await model.toggleMicrophoneCapture()
        microphone.levelHandler?(0.8)
        model.refreshRecordingIndicators()
        #expect(model.audioLevels.value.microphone == 0)
        #expect(model.audioLevels.value.systemAudio == 0.3)
        await model.stopRecording()
        #expect(model.audioLevels.value == AudioLevels())
    }

    @MainActor
    @Test func recordingSetupPresentationCanBeRequestedFromSharedAppState() {
        let model = AppModel()

        #expect(!model.isPresentingRecordingSetup)
        model.isPresentingRecordingSetup = true
        #expect(model.isPresentingRecordingSetup)
    }

    @Test func repositoryRoundTripAndDeletion() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuTests-\(UUID().uuidString)", isDirectory: true)
        let repository = LocalMeetingRepository(rootURL: root)
        let session = MeetingSession(title: "Weekly", participants: ["Ana", "Luis"])

        let folder = try await repository.create(session)
        #expect(FileManager.default.fileExists(atPath: folder.path))
        let loaded = try await repository.sessions()
        #expect(loaded.count == 1)
        #expect(loaded.first?.id == session.id)
        #expect(loaded.first?.participants == ["Ana", "Luis"])
        #expect(loaded.first?.projectID == MeetingProject.defaultID)

        try await repository.delete(id: session.id)
        let afterDelete = try await repository.sessions()
        #expect(afterDelete.isEmpty)
    }

    @MainActor
    @Test func projectsDefaultLegacySessionsAndMovesPersist() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuProjectTests-\(UUID().uuidString)", isDirectory: true)
        let repository = LocalMeetingRepository(rootURL: root)
        let projectStore = ProjectStore(url: root.appendingPathComponent("projects.json"))
        var legacySession = MeetingSession(title: "Sin proyecto", status: .completed)
        legacySession.projectID = nil
        _ = try await repository.create(legacySession)
        let model = AppModel(repository: repository, projectStore: projectStore)

        await model.reload()
        #expect(model.project(for: legacySession) == .default)

        model.createProject(named: "Implementación", clientName: "Cliente Acme")
        let project = try #require(model.projects.first { $0.name == "Implementación" })
        #expect(model.selectedProjectID == project.id)
        #expect(project.clientName == "Cliente Acme")

        model.updateProject(project, name: "Implementación fase 2", clientName: nil)
        let updatedProject = try #require(model.projects.first { $0.id == project.id })
        #expect(updatedProject.name == "Implementación fase 2")
        #expect(updatedProject.clientName == nil)

        await model.move(legacySession, to: project)
        #expect(model.sessions.first?.projectID == project.id)
        #expect(try await repository.sessions().first?.projectID == project.id)
    }

    @MainActor
    @Test func renamingSessionPersistsTheNewTitle() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuRenameTests-\(UUID().uuidString)", isDirectory: true)
        let repository = LocalMeetingRepository(rootURL: root)
        let original = MeetingSession(title: "Título inicial", status: .completed)
        _ = try await repository.create(original)
        let model = AppModel(repository: repository)

        await model.reload()
        await model.rename(original, to: "  Llamada con cliente  ")

        #expect(model.sessions.first?.title == "Llamada con cliente")
        #expect(try await repository.sessions().first?.title == "Llamada con cliente")
    }

    @Test func reportMarkdownIncludesExpectedSections() {
        let transcript = MeetingTranscript(
            segments: [
                TranscriptSegment(startTime: 0, endTime: 10, speaker: "Ana", text: "Acordamos lanzar el viernes."),
                TranscriptSegment(startTime: 10, endTime: 20, speaker: "Tú", text: "Debemos preparar el informe."),
                TranscriptSegment(startTime: 20, endTime: 30, speaker: "Ana", text: "El bloqueo pendiente es el presupuesto.")
            ],
            engine: "Test"
        )
        let report = MeetingReport(
            title: "Planificación",
            date: .now,
            duration: 90,
            participants: ["Ana"],
            executiveSummary: "Se planificó el lanzamiento.",
            topics: ["Lanzamiento"],
            decisions: ["Lanzar el viernes"],
            tasks: ["Preparar el informe"],
            commitments: [],
            risks: ["Presupuesto pendiente"],
            nextSteps: ["Revisar el presupuesto"],
            engine: "IA de prueba"
        )
        #expect(report.decisions.count == 1)
        #expect(report.tasks.count == 1)
        #expect(report.risks.count == 1)
        #expect(report.engine == "IA de prueba")
        #expect(report.markdown(transcript: transcript).contains("## Transcript"))
    }

    @Test func processingPipelineAlignsEachSourceToItsCaptureStart() async throws {
        let pipeline = MeetingProcessingPipeline(
            transcription: DualTrackTranscriptionService(),
            diarization: PassthroughDiarizationService()
        )

        let result = try await pipeline.run(
            microphoneURL: nil,
            systemAudioURL: nil,
            duration: 30,
            microphoneStartOffset: 0.2,
            systemAudioStartOffset: 1.4,
            speakerActivity: [],
            onStageChange: { _ in }
        )

        #expect(result.transcript.segments[0].startTime == 0.2)
        #expect(result.transcript.segments[1].startTime == 1.4)
        #expect(result.diarizationStatus == .unavailable)
    }

    @MainActor
    @Test func editingTranscriptCanBeUndoneAndRedone() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuTranscriptEditTests-\(UUID().uuidString)", isDirectory: true)
        let repository = LocalMeetingRepository(rootURL: root)
        let segment = TranscriptSegment(startTime: 0, endTime: 2, speaker: "Ana", text: "Texto inicial")
        let session = MeetingSession(title: "Edición", status: .completed, transcript: MeetingTranscript(segments: [segment], engine: "Prueba"))
        _ = try await repository.create(session)
        let model = AppModel(repository: repository)
        await model.launch()

        await model.editTranscriptSegment(in: session, id: segment.id, text: "Texto corregido")
        #expect(model.sessions.first?.transcript?.segments.first?.text == "Texto corregido")
        #expect(model.canUndoTranscript(in: session))

        await model.undoTranscriptEdit(in: session)
        #expect(model.sessions.first?.transcript?.segments.first?.text == "Texto inicial")
        #expect(model.canRedoTranscript(in: session))

        await model.redoTranscriptEdit(in: session)
        #expect(model.sessions.first?.transcript?.segments.first?.text == "Texto corregido")
    }

    @MainActor
    @Test func transcriptUndoHistoryKeepsOnlyTheMostRecentFiftySteps() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuUndoLimitTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = LocalMeetingRepository(rootURL: root)
        let segment = TranscriptSegment(startTime: 0, endTime: 2, speaker: "Ana", text: "v0")
        let session = MeetingSession(title: "Edición", status: .completed, transcript: MeetingTranscript(segments: [segment], engine: "Prueba"))
        _ = try await repository.create(session)
        let model = AppModel(repository: repository)
        await model.reload()

        for version in 1 ... 55 {
            await model.editTranscriptSegment(in: session, id: segment.id, text: "v\(version)")
        }
        var undoSteps = 0
        while model.canUndoTranscript(in: session) {
            await model.undoTranscriptEdit(in: session)
            undoSteps += 1
        }

        #expect(undoSteps == 50)
        #expect(model.sessions.first?.transcript?.segments.first?.text == "v5")
    }

    @Test func codexLoginDetectionAcceptsAuthenticatedOutputAndRejectsLoggedOutOutput() {
        let authenticated = Data("WARNING: PATH aliases unavailable\nLogged in using ChatGPT\n".utf8)
        let loggedOut = Data("Not logged in\n".utf8)

        #expect(RuntimeDiagnosticsService.codexLoginIsAuthenticated(output: authenticated, status: 1))
        #expect(!RuntimeDiagnosticsService.codexLoginIsAuthenticated(output: loggedOut, status: 0))
    }

    @Test func commandEnvironmentIncludesHomebrewAndCodexStateLocations() {
        let executable = URL(fileURLWithPath: "/opt/homebrew/bin/codex")
        let environment = RuntimeDiagnosticsService.commandEnvironment(for: executable)
        let paths = environment["PATH"]?.split(separator: ":").map(String.init) ?? []

        #expect(paths.contains("/opt/homebrew/bin"))
        #expect(environment["HOME"] == FileManager.default.homeDirectoryForCurrentUser.path)
        #expect(environment["CODEX_HOME"] == FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex", isDirectory: true).path)
    }

    @Test func commandEnvironmentDropsInheritedSecretsAndLoaderOverrides() {
        let executable = URL(fileURLWithPath: "/opt/homebrew/bin/codex")
        let environment = RuntimeDiagnosticsService.commandEnvironment(
            for: executable,
            environment: [
                "PATH": "/usr/bin",
                "ELEVENLABS_API_KEY": "eleven-secret",
                "BOB_API_KEY": "bob-secret",
                "HF_TOKEN": "hf-secret",
                "DYLD_INSERT_LIBRARIES": "/tmp/evil.dylib",
                "DYLD_LIBRARY_PATH": "/tmp/libs"
            ]
        )

        #expect(environment["ELEVENLABS_API_KEY"] == nil)
        #expect(environment["BOB_API_KEY"] == nil)
        #expect(environment["HF_TOKEN"] == nil)
        #expect(environment["DYLD_INSERT_LIBRARIES"] == nil)
        #expect(environment["DYLD_LIBRARY_PATH"] == nil)
        #expect(environment["PATH"]?.contains("/opt/homebrew/bin") == true)
    }

    @MainActor
    @Test func stoppingRecordingLeavesItReadyForManualProcessing() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuStateTests-\(UUID().uuidString)", isDirectory: true)
        let repository = LocalMeetingRepository(rootURL: root)
        let microphone = StubCaptureService(permission: true)
        let system = StubCaptureService(permission: false)
        let model = AppModel(
            repository: repository,
            microphone: microphone,
            systemAudio: system,
            transcription: MockTranscriptionService(),
            analysis: StubAnalysisService()
        )

        await model.startRecording(title: "Prueba", participants: ["Ana"])
        #expect(model.phase == .recording)
        #expect(microphone.started)
        #expect(model.captureStatus.microphone == .recording)

        await model.stopRecording()
        #expect(model.phase == .idle)
        #expect(microphone.stopped)
        #expect(model.sessions.first?.status == .readyToProcess)
        #expect(model.sessions.first?.transcript == nil)
        #expect(model.sessions.first?.reportRecords.isEmpty == true)

        guard let savedSession = model.sessions.first else {
            Issue.record("No se guardó la sesión detenida")
            return
        }
        await model.retranscribe(savedSession)
        #expect(model.sessions.first?.status == .completed)
        #expect(model.sessions.first?.transcript != nil)
    }

    @MainActor
    @Test func launchRecoversAnInterruptedRecordingWhenAudioExists() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuRecoveryTests-\(UUID().uuidString)", isDirectory: true)
        let repository = LocalMeetingRepository(rootURL: root)
        let interrupted = MeetingSession(
            title: "Grabación interrumpida",
            status: .recording,
            microphoneFileName: "microphone.caf"
        )
        let folder = try await repository.create(interrupted)
        FileManager.default.createFile(atPath: folder.appendingPathComponent("microphone.caf").path, contents: Data([0]))

        let model = AppModel(repository: repository)
        await model.launch()

        #expect(model.sessions.first?.status == .readyToProcess)
        #expect(model.sessions.first?.errorMessage == String(localized: "La grabación se interrumpió antes de cerrarse. Revisa el audio y vuelve a procesarla.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
    }

    @MainActor
    @Test func launchRecoversInterruptedProcessingWithTranscript() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuProcessingRecoveryTests-\(UUID().uuidString)", isDirectory: true)
        let repository = LocalMeetingRepository(rootURL: root)
        let transcript = MeetingTranscript(segments: [], engine: "whisper.cpp · local")
        let interrupted = MeetingSession(
            title: "Reporte interrumpido",
            status: .processing,
            transcript: transcript
        )
        _ = try await repository.create(interrupted)

        let model = AppModel(repository: repository)
        await model.launch()

        #expect(model.sessions.first?.status == .completed)
        #expect(model.sessions.first?.transcript?.segments == transcript.segments)
        #expect(model.sessions.first?.transcript?.engine == transcript.engine)
        #expect(model.sessions.first?.errorMessage == nil)
    }

    @MainActor
    @Test func aNewRecordingCanStartAfterSavingAnUnprocessedOne() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuSequentialRecordingTests-\(UUID().uuidString)", isDirectory: true)
        let repository = LocalMeetingRepository(rootURL: root)
        let model = AppModel(
            repository: repository,
            microphone: StubCaptureService(permission: true),
            systemAudio: StubCaptureService(permission: false),
            transcription: MockTranscriptionService(),
            analysis: StubAnalysisService()
        )

        await model.startRecording(title: "Primera", participants: [])
        await model.stopRecording()
        await model.startRecording(title: "Segunda", participants: [])

        #expect(model.phase == .recording)
        #expect(model.sessions.count == 2)
        #expect(model.sessions.contains(where: { $0.title == "Primera" && $0.status == .readyToProcess }))
        #expect(model.sessions.contains(where: { $0.title == "Segunda" && $0.status == .recording }))
    }

    @MainActor
    @Test func regeneratingReportUsesExistingTranscriptWithoutTranscribingAgain() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuReportRegenerationTests-\(UUID().uuidString)", isDirectory: true)
        let repository = LocalMeetingRepository(rootURL: root)
        let transcript = MeetingTranscript(
            segments: [
                TranscriptSegment(startTime: 0, endTime: 4, speaker: "Ana", text: "Nuevo acuerdo")
            ],
            engine: "Transcripción existente"
        )
        let session = MeetingSession(
            title: "Reporte independiente",
            status: .completed,
            transcript: transcript
        )
        _ = try await repository.create(session)

        let model = AppModel(
            repository: repository,
            microphone: StubCaptureService(permission: false),
            systemAudio: StubCaptureService(permission: false),
            transcription: TranscriptionMustNotRunService(),
            analysis: StubAnalysisService()
        )

        await model.launch()
        await model.regenerateReport(session)

        #expect(model.phase == .idle)
        #expect(model.sessions.first?.status == .completed)
        #expect(model.sessions.first?.transcript?.segments == transcript.segments)
        #expect(model.sessions.first?.transcript?.engine == transcript.engine)
        #expect(model.sessions.first?.reportRecords.last?.report.engine == "IA de prueba")
        #expect(model.sessions.first?.reportRecords.last?.templateName == "General report")
    }

    @MainActor
    @Test func regeneratingAnExistingReportKeepsThePreviousVersion() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuReportVersionTests-\(UUID().uuidString)", isDirectory: true)
        let repository = LocalMeetingRepository(rootURL: root)
        let transcript = MeetingTranscript(
            segments: [TranscriptSegment(startTime: 0, endTime: 4, speaker: "Ana", text: "Revisar la propuesta")],
            engine: "Transcripción existente"
        )
        let original = MeetingReportRecord(
            templateID: ReportTemplate.general.id,
            templateName: ReportTemplate.general.name,
            templateInstructions: ReportTemplate.general.instructions,
            report: MeetingReport(
                title: "Versión inicial",
                date: .now,
                duration: 4,
                participants: ["Ana"],
                sections: []
            )
        )
        var session = MeetingSession(title: "Historial de reportes", status: .completed, transcript: transcript)
        session.addReport(original)
        _ = try await repository.create(session)

        let model = AppModel(
            repository: repository,
            microphone: StubCaptureService(permission: false),
            systemAudio: StubCaptureService(permission: false),
            transcription: TranscriptionMustNotRunService(),
            analysis: StubAnalysisService()
        )

        await model.launch()
        guard let savedSession = model.sessions.first,
              let savedOriginal = savedSession.reportRecords.first else {
            Issue.record("La sesión de prueba no se cargó")
            return
        }
        await model.regenerateReport(savedSession, record: savedOriginal)

        let versions = model.sessions.first?.reportRecords ?? []
        #expect(versions.count == 2)
        #expect(versions.contains(where: { $0.id == original.id }))
        #expect(versions.last?.id != original.id)
        #expect(versions.last?.templateID == ReportTemplate.general.id)
    }

    @MainActor
    @Test func reportTemplatesRunConcurrentlyAndKeepTheirOrder() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuParallelReportsTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = LocalMeetingRepository(rootURL: root)
        let transcript = MeetingTranscript(
            segments: [TranscriptSegment(startTime: 0, endTime: 3, speaker: "Ana", text: "Acordamos llamar mañana")],
            engine: "Test"
        )
        let session = MeetingSession(title: "Llamada", status: .completed, transcript: transcript)
        _ = try await repository.create(session)
        let names = ["A", "B", "C", "D"]
        let probe = ConcurrencyProbe()
        let model = AppModel(
            repository: repository,
            microphone: StubCaptureService(permission: false),
            systemAudio: StubCaptureService(permission: false),
            transcription: TranscriptionMustNotRunService(),
            analysis: SlowAnalysisService(probe: probe, delays: ["A": 400, "B": 250, "C": 100, "D": 50])
        )

        await model.launch()
        await model.generateReports(
            session,
            templates: names.map { ReportTemplate(name: $0, instructions: "Resume.") }
        )

        #expect(await probe.maxRunning == 3)
        #expect(model.sessions.first?.reportRecords.map(\.templateName) == names)
        #expect(try await LocalMeetingRepository(rootURL: root).sessions().first?.reportRecords.map(\.templateName) == names)
    }

    @MainActor
    @Test func reportCoordinatorKeepsSuccessfulResultsWhenOneTemplateFails() async {
        let transcript = MeetingTranscript(segments: [], engine: "Test")
        let session = MeetingSession(title: "Test", status: .completed, transcript: transcript)
        let templates = ["A", "Fail", "B"].map { ReportTemplate(name: $0, instructions: "Test") }
        var latest: [MeetingReportRecord] = []
        let outcome = await ReportGenerationCoordinator(service: PartiallyFailingAnalysisService()).run(
            session: session, transcript: transcript, templates: templates
        ) { reports in latest = reports }
        #expect(latest.map(\.templateName) == ["A", "B"])
        #expect(outcome.failures.map(\.templateName) == ["Fail"])
        #expect(!outcome.wasCancelled)
    }

    @MainActor
    @Test func multipleTemplatesCreateIndependentReportsFromOneTranscript() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuMultipleReportsTests-\(UUID().uuidString)", isDirectory: true)
        let repository = LocalMeetingRepository(rootURL: root)
        let transcript = MeetingTranscript(
            segments: [TranscriptSegment(startTime: 0, endTime: 3, speaker: "Ana", text: "Acordamos llamar mañana")],
            engine: "Test"
        )
        let session = MeetingSession(title: "Llamada", status: .completed, transcript: transcript)
        _ = try await repository.create(session)
        let model = AppModel(
            repository: repository,
            microphone: StubCaptureService(permission: false),
            systemAudio: StubCaptureService(permission: false),
            transcription: TranscriptionMustNotRunService(),
            analysis: StubAnalysisService()
        )
        let followUp = ReportTemplate(
            name: "Seguimiento comercial",
            instructions: "Prioriza objeciones y próximos contactos."
        )

        await model.launch()
        await model.generateReports(session, templates: [.general, followUp])

        #expect(model.sessions.first?.reportRecords.count == 2)
        #expect(model.sessions.first?.reportRecords.map(\.templateName) == [
            "General report",
            "Seguimiento comercial"
        ])
        #expect(model.sessions.first?.transcript?.segments == transcript.segments)
        #expect(model.sessions.first?.transcript?.engine == transcript.engine)
    }

    @Test func customTemplateSectionsAreNotForcedIntoTheFixedGeneralSchema() {
        let salesTemplate = ReportTemplate(
            name: "Seguimiento comercial",
            instructions: "Prioriza objeciones y próximos contactos.",
            sections: [
                ReportSectionSpec(key: "objections", title: "Objeciones", kind: .list),
                ReportSectionSpec(key: "nextContact", title: "Próximo contacto", kind: .text)
            ]
        )
        let object: [String: Any] = [
            "objections": ["Precio muy alto"],
            "nextContact": "Llamar el jueves"
        ]
        let sections = ReportSectionContent.parse(from: object, specs: salesTemplate.sections)
        let report = MeetingReport(
            title: "Llamada", date: .now, duration: 60, participants: [],
            sections: sections, engine: "IA de prueba"
        )

        #expect(report.sections.map(\.title) == ["Objeciones", "Próximo contacto"])
        #expect(report.sections.first?.items == ["Precio muy alto"])
        #expect(report.sections.last?.text == "Llamar el jueves")
        // The fixed-schema convenience accessors must not resurrect the old sections.
        #expect(report.topics.isEmpty)
        #expect(report.executiveSummary.isEmpty)
        #expect(!report.markdown(transcript: nil).contains("Executive summary"))
        #expect(report.markdown(transcript: nil).contains("## Objeciones"))
    }

    @Test func audioPreparationProducesWhisperFormat() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuAudioTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let inputURL = folder.appendingPathComponent("input.caf")
        let outputURL = folder.appendingPathComponent("output.wav")
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
        let file = try AVAudioFile(forWriting: inputURL, settings: format.settings)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_410)!
        buffer.frameLength = 4_410
        for channel in 0 ..< Int(format.channelCount) {
            guard let samples = buffer.floatChannelData?[channel] else { continue }
            for frame in 0 ..< Int(buffer.frameLength) {
                samples[frame] = sin(Float(frame) * 2 * .pi * 440 / 44_100) * 0.2
            }
        }
        try file.write(from: buffer)

        try AudioPreparationService().prepare(inputURL: inputURL, outputURL: outputURL)
        let converted = try AVAudioFile(forReading: outputURL)
        #expect(converted.fileFormat.sampleRate == 16_000)
        #expect(converted.fileFormat.channelCount == 1)
        #expect(converted.length > 0)
    }

    @Test func microphoneWriterProducesCompactMonoAACThatWhisperCanRead() async throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuWriterTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("microphone.m4a")
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        let writer = try FragmentedAudioWriter(url: url, sourceFormat: format)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_800)!
        buffer.frameLength = 4_800
        for channel in 0 ..< Int(format.channelCount) {
            guard let samples = buffer.floatChannelData?[channel] else { continue }
            for frame in 0 ..< Int(buffer.frameLength) {
                samples[frame] = sin(Float(frame) * 2 * .pi * 440 / 48_000) * 0.2
            }
        }
        for _ in 0 ..< 30 { try writer.append(buffer) }
        await writer.finish()

        let file = try AVAudioFile(forReading: url)
        #expect(file.fileFormat.channelCount == 1)
        #expect(abs(Double(file.length) / file.fileFormat.sampleRate - 3) < 0.1)
        let bytes = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int ?? .max
        // Float32 PCM would need 576 KB for these three seconds.
        #expect(bytes < 60_000)

        let outputURL = folder.appendingPathComponent("output.wav")
        try AudioPreparationService().prepare(inputURL: url, outputURL: outputURL)
        #expect(try AVAudioFile(forReading: outputURL).length > 0)
    }

    @Test func iPhoneRecordingsLeaveTheICloudInboxOnlyOnceTheMacHasThem() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuICloudInboxTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let inbox = ICloudInbox(rootURL: root.appendingPathComponent("Inbox", isDirectory: true))
        let phone = LocalMeetingRepository(rootURL: root.appendingPathComponent("Phone", isDirectory: true))
        let mac = LocalMeetingRepository(rootURL: root.appendingPathComponent("Mac", isDirectory: true))

        func record(_ title: String, writingAudio: Bool) async throws -> MeetingSession {
            let session = MeetingSession(title: title, status: .readyToProcess, systemAudioFileName: "recording.m4a")
            let folder = try await phone.create(session)
            if writingAudio {
                try Data("audio".utf8).write(to: folder.appendingPathComponent("recording.m4a"))
            }
            try FileManager.default.createDirectory(at: inbox.rootURL, withIntermediateDirectories: true)
            try FileManager.default.copyItem(at: folder, to: inbox.directory(for: session.id))
            return session
        }
        let complete = try await record("Completa", writingAudio: true)
        // iCloud delivers files one by one: the metadata can land before the audio.
        let arriving = try await record("Llegando", writingAudio: false)

        let importer = ICloudInboxImporter(inbox: inbox, repository: mac)
        #expect(await importer.importReady().map(\.id) == [complete.id])
        #expect(try await mac.sessions().map(\.title) == ["Completa"])
        #expect(FileManager.default.fileExists(
            atPath: mac.directory(for: complete.id).appendingPathComponent("recording.m4a").path
        ))
        #expect(!inbox.contains(complete.id))
        #expect(inbox.contains(arriving.id))

        // A delivery repeated after an interrupted import must not overwrite the Mac's work.
        var renamed = try #require(try await mac.sessions().first)
        renamed.title = "Renombrada en la Mac"
        try await mac.save(renamed)
        try FileManager.default.copyItem(at: phone.directory(for: complete.id), to: inbox.directory(for: complete.id))
        #expect(await importer.importReady().isEmpty)
        #expect(try await mac.sessions().map(\.title) == ["Renombrada en la Mac"])
        #expect(!inbox.contains(complete.id))
    }

    @Test func transcriptIsStoredOnlyInItsOwnFileAndLegacyMetadataIsMigrated() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuTranscriptStorageTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let transcript = MeetingTranscript(
            segments: [TranscriptSegment(startTime: 0, endTime: 2, speaker: "Tú", text: "Hola equipo")],
            engine: "Prueba",
            // ISO-8601 storage keeps whole seconds only.
            createdAt: Date(timeIntervalSince1970: 1_790_000_000)
        )

        // New sessions: metadata.json never embeds the transcript.
        let repository = LocalMeetingRepository(rootURL: root)
        var session = MeetingSession(title: "Nueva", status: .completed, transcript: transcript)
        let folder = try await repository.create(session)
        let metadataURL = folder.appendingPathComponent("metadata.json")
        let transcriptURL = folder.appendingPathComponent("transcript.json")
        #expect(try String(contentsOf: metadataURL, encoding: .utf8).contains("Hola equipo") == false)
        #expect(FileManager.default.fileExists(atPath: transcriptURL.path))

        // Renaming must not rewrite the transcript.
        let transcriptWrittenAt = try FileManager.default.attributesOfItem(atPath: transcriptURL.path)[.modificationDate] as? Date
        try await Task.sleep(for: .milliseconds(20))
        session.title = "Renombrada"
        try await repository.save(session)
        #expect(try FileManager.default.attributesOfItem(atPath: transcriptURL.path)[.modificationDate] as? Date == transcriptWrittenAt)
        #expect(try await LocalMeetingRepository(rootURL: root).sessions().first?.transcript == transcript)

        // Legacy sessions: the embedded copy is authoritative and metadata.json is slimmed.
        let legacy = MeetingSession(title: "Antigua", status: .completed, transcript: transcript)
        let legacyFolder = root.appendingPathComponent(legacy.id.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: legacyFolder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(legacy).write(to: legacyFolder.appendingPathComponent("metadata.json"))

        let loaded = try await LocalMeetingRepository(rootURL: root).sessions()
        #expect(loaded.first { $0.id == legacy.id }?.transcript == transcript)
        #expect(FileManager.default.fileExists(atPath: legacyFolder.appendingPathComponent("transcript.json").path))
        let slimMetadata = try String(contentsOf: legacyFolder.appendingPathComponent("metadata.json"), encoding: .utf8)
        #expect(!slimMetadata.contains("Hola equipo"))
        #expect(try await LocalMeetingRepository(rootURL: root).sessions().first { $0.id == legacy.id }?.transcript == transcript)
    }

    @Test func whisperNonSpeechAnnotationsAreRecognizedWithoutDroppingSpeech() {
        for annotation in ["[MÚSICA]", "[música]", "[Ponente de la tele]", "(Risas)", "(Pausa)", "♪ ♪", "[SILENCIO] [MÚSICA]"] {
            #expect(LocalWhisperTranscriptionService.isNonSpeechAnnotation(annotation), "\(annotation)")
        }
        for speech in ["Sí.", "Claro (risas), avancemos.", "P*ta, necesito documentar.", "[MÚSICA] Bienvenidos", "2026"] {
            #expect(!LocalWhisperTranscriptionService.isNonSpeechAnnotation(speech), "\(speech)")
        }
    }

    @Test func transcriptSegmentsOverSilenceAreRecognizedWithoutDroppingQuietSpeech() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuSilenceTests-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 32_000))
        buffer.frameLength = 32_000
        let samples = try #require(buffer.floatChannelData?[0])
        // Second 0-1: silence. Second 1-2: a tone at -34 dBFS, the quietest real phrase measured.
        for frame in 16_000..<32_000 {
            samples[frame] = 0.028 * sin(Float(frame) * 2 * .pi * 220 / 16_000)
        }
        do {
            let file = try AVAudioFile(forWriting: url, settings: format.settings)
            try file.write(from: buffer)
        }

        let audio = try AVAudioFile(forReading: url)
        #expect(LocalWhisperTranscriptionService.isSilent(audio, from: 0, to: 1))
        #expect(!LocalWhisperTranscriptionService.isSilent(audio, from: 1, to: 2))
        #expect(!LocalWhisperTranscriptionService.isSilent(audio, from: 0.5, to: 2))
        #expect(!LocalWhisperTranscriptionService.isSilent(audio, from: 5, to: 6))
    }

    @Test func processingLeftoversAreRemovedWithoutTouchingRecordings() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuLeftoverTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let leftovers = [
            "whisper-microphone-input.wav", "whisper-system-output.json", "whisper-system.log",
            "diarize-input.wav", "diarize-output.json", "diarize.log", "merge-\(UUID().uuidString).wav"
        ]
        let kept = [
            "microphone.m4a", "microphone.caf", "system-audio.m4a", "merged-microphone.wav",
            "imported-audio.wav", "metadata.json", "transcript.json", "report.md"
        ]
        for name in leftovers + kept {
            FileManager.default.createFile(atPath: folder.appendingPathComponent(name).path, contents: Data([0]))
        }

        SessionRecoveryCoordinator.removeProcessingLeftovers(in: [folder])

        let remaining = try Set(FileManager.default.contentsOfDirectory(atPath: folder.path))
        #expect(remaining == Set(kept))
    }

    @Test func meetingSessionReportMutationsKeepLegacyFieldClearedAndInvariantHolds() {
        var session = MeetingSession(title: "Test")
        let report = MeetingReport(
            title: "A", date: .now, duration: 0, participants: [],
            executiveSummary: "", topics: [], decisions: [], tasks: [],
            commitments: [], risks: [], nextSteps: []
        )
        let recordA = MeetingReportRecord(templateName: "A", report: report)
        session.addReport(recordA)
        #expect(session.reportRecords.map(\.id) == [recordA.id])
        #expect(session.report == nil)

        let recordB = MeetingReportRecord(templateName: "B", report: report)
        session.addReport(recordB)
        #expect(session.reportRecords.count == 2)
        #expect(session.report == nil)

        let replacedA = MeetingReportRecord(id: recordA.id, templateName: "A2", report: report)
        session.replaceReport(replacedA)
        #expect(session.reportRecords.first?.templateName == "A2")
        #expect(session.reportRecords.count == 2)

        session.removeReport(id: recordB.id)
        #expect(session.reportRecords.map(\.id) == [recordA.id])
    }

    @Test func repositorySaveOnlyRewritesReportFilesThatActuallyChanged() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuDiffTests-\(UUID().uuidString)", isDirectory: true)
        let repository = LocalMeetingRepository(rootURL: root)
        var session = MeetingSession(title: "Diff test", status: .completed)
        let reportA = MeetingReport(
            title: "A", date: .now, duration: 0, participants: [],
            executiveSummary: "x", topics: [], decisions: [], tasks: [],
            commitments: [], risks: [], nextSteps: []
        )
        let recordA = MeetingReportRecord(templateName: "A", report: reportA)
        session.addReport(recordA)
        _ = try await repository.create(session)

        let reportsFolder = repository.directory(for: session.id).appendingPathComponent("reports", isDirectory: true)
        let fileA = reportsFolder.appendingPathComponent("\(recordA.id.uuidString).md")
        let firstModified = try FileManager.default.attributesOfItem(atPath: fileA.path)[.modificationDate] as? Date

        try await Task.sleep(for: .milliseconds(300))
        let reportB = MeetingReport(
            title: "B", date: .now, duration: 0, participants: [],
            executiveSummary: "y", topics: [], decisions: [], tasks: [],
            commitments: [], risks: [], nextSteps: []
        )
        session.addReport(MeetingReportRecord(templateName: "B", report: reportB))
        try await repository.save(session)

        let secondModified = try FileManager.default.attributesOfItem(atPath: fileA.path)[.modificationDate] as? Date
        #expect(firstModified == secondModified)

        let filesAfterSecondSave = try FileManager.default.contentsOfDirectory(atPath: reportsFolder.path)
        #expect(filesAfterSecondSave.count == 2)
    }

    @MainActor
    @Test func renamingMultipleSpeakersAtOnceKeepsAllRenames() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuRenameTests-\(UUID().uuidString)", isDirectory: true)
        let repository = LocalMeetingRepository(rootURL: root)
        let transcript = MeetingTranscript(
            segments: [
                TranscriptSegment(startTime: 0, endTime: 2, speaker: "Hablante 1", text: "Hola"),
                TranscriptSegment(startTime: 2, endTime: 4, speaker: "Hablante 2", text: "Buenas")
            ],
            engine: "Test"
        )
        let session = MeetingSession(title: "Reunión", status: .completed, transcript: transcript)
        _ = try await repository.create(session)
        let model = AppModel(
            repository: repository,
            microphone: StubCaptureService(permission: false),
            systemAudio: StubCaptureService(permission: false),
            transcription: TranscriptionMustNotRunService(),
            analysis: StubAnalysisService()
        )
        await model.launch()

        // Regression test: SpeakerManagerSheet used to call `renameSpeaker` once per pair from
        // the same stale `session` snapshot, so every save but the last silently undid the
        // renames before it. `renameSpeakers` must apply every pair in a single mutation.
        await model.renameSpeakers(in: session, mapping: ["Hablante 1": "Ana", "Hablante 2": "Luis"])

        #expect(model.sessions.first?.transcript?.segments.map(\.speaker) == ["Ana", "Luis"])
    }

    @MainActor
    @Test func cancelProcessingStopsThePipelineAndMarksTheSessionCancelled() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuCancelTests-\(UUID().uuidString)", isDirectory: true)
        let repository = LocalMeetingRepository(rootURL: root)
        let microphone = StubCaptureService(permission: true)
        let system = StubCaptureService(permission: false)
        let model = AppModel(
            repository: repository,
            microphone: microphone,
            systemAudio: system,
            transcription: SleepingTranscriptionService(),
            analysis: StubAnalysisService()
        )

        await model.startRecording(title: "Prueba", participants: [])
        await model.stopRecording()
        guard let session = model.sessions.first else {
            Issue.record("No se guardó la sesión antes de procesarla")
            return
        }
        let processingTask = Task { await model.retranscribe(session) }
        try await Task.sleep(for: .milliseconds(100))
        // `retranscribe` persists `.processing` and immediately reloads the list. That reload
        // must not run crash recovery against the in-flight session and turn the detail view
        // back into "Lista para procesar" while the header still says it is transcribing.
        #expect(model.phase == .processing)
        #expect(model.sessions.first?.status == .processing)
        model.cancelProcessing()
        await processingTask.value

        #expect(model.phase == .failed(String(localized: "Cancelado por el usuario.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)))
        #expect(model.sessions.first?.status == .failed)
        #expect(model.sessions.first?.errorMessage == String(localized: "Cancelado por el usuario.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
    }

    @MainActor
    @Test func recordingOptionsStayWithTheSessionWithoutChangingDefaults() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuOptions-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = LocalMeetingRepository(rootURL: root)
        let model = AppModel(
            repository: repository,
            microphone: StubCaptureService(permission: true),
            systemAudio: StubCaptureService(permission: false),
            transcription: TranscriptionMustNotRunService(),
            liveTranscription: FakeLiveTranscriptionService(isComplete: true)
        )
        let defaults = model.defaultRecordingOptions
        let options = RecordingOptions(
            transcriptionProvider: .elevenLabs,
            liveTranscriptionProvider: nil,
            liveTranscriptFinalization: .reprocess,
            transcriptionLanguage: .english,
            keepAudioAfterProcessing: true
        )
        await model.startRecording(title: "Sin streaming", participants: [], options: options)
        #expect(model.isRecording)
        #expect(!model.liveTranscript.isActive)
        await model.stopRecording()
        #expect(model.sessions.first?.status == .readyToProcess)
        #expect(model.defaultRecordingOptions == defaults)
        // Read metadata from a new repository to verify the options survive reopening.
        let reopened = LocalMeetingRepository(rootURL: root)
        #expect(try await reopened.sessions().first?.recordingOptions == options)

        // The next recording starts from the defaults again.
        await model.startRecording(title: "Predeterminados", participants: [])
        #expect(model.sessions.first(where: { $0.title == "Predeterminados" })?.recordingOptions == defaults)
        await model.stopRecording()
    }

    @MainActor
    @Test(arguments: [LiveTranscriptFinalization.useLive, .reprocess])
    func recordingUsesItsOwnFinalizationChoice(finalization: LiveTranscriptFinalization) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("QuipuFinalizeOptions-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let model = AppModel(
            repository: LocalMeetingRepository(rootURL: root),
            microphone: StubCaptureService(permission: true),
            systemAudio: StubCaptureService(permission: false),
            transcription: DualTrackTranscriptionService(),
            liveTranscription: FakeLiveTranscriptionService(isComplete: true),
            diarization: PassthroughDiarizationService(),
            analysis: StubAnalysisService()
        )
        let defaults = model.defaultRecordingOptions
        let options = RecordingOptions(liveTranscriptionProvider: .elevenLabs, liveTranscriptFinalization: finalization)
        await model.startRecording(title: "Elección por sesión", participants: [], options: options)
        #expect(model.liveTranscript.isActive)
        await model.stopRecording()
        #expect(model.sessions.first?.status == .completed)
        #expect(model.sessions.first?.transcript?.engine == (finalization == .useLive ? "Fake en vivo" : "Prueba"))
        #expect(model.defaultRecordingOptions == defaults)
    }

    @Test func olderSessionMetadataDoesNotRequireRecordingOptions() throws {
        var session = MeetingSession(title: "Anterior")
        session.recordingOptions = nil
        let data = try JSONEncoder().encode(session)
        #expect(try JSONDecoder().decode(MeetingSession.self, from: data).recordingOptions == nil)
    }

    @MainActor
    @Test func stoppingWithACompleteLiveTranscriptFinishesTheSessionWithoutBatchTranscription() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuLiveTests-\(UUID().uuidString)", isDirectory: true)
        let repository = LocalMeetingRepository(rootURL: root)
        let microphone = StubCaptureService(permission: true)
        let live = FakeLiveTranscriptionService(isComplete: true)
        let model = AppModel(
            repository: repository,
            microphone: microphone,
            systemAudio: StubCaptureService(permission: false),
            transcription: TranscriptionMustNotRunService(),
            liveTranscription: live,
            diarization: PassthroughDiarizationService(),
            analysis: StubAnalysisService()
        )
        await model.startRecording(title: "En vivo", participants: [], options: RecordingOptions(liveTranscriptionProvider: .elevenLabs))
        #expect(model.liveTranscript.engine == "Fake en vivo")
        #expect(model.recordingSessionID == model.sessions.first?.id)
        // The stub captures only silence, which is never streamed.
        #expect(live.appendedBuffers == 0)

        await model.stopRecording()
        let session = try #require(model.sessions.first)
        #expect(model.phase == .idle)
        #expect(session.status == .completed)
        #expect(session.transcript?.engine == "Fake en vivo")
        #expect(session.transcript?.segments.map(\.text) == ["Hola en vivo"])
        #expect(model.liveTranscript.isActive == false)
        let saved = repository.directory(for: session.id).appendingPathComponent(AppModel.liveTranscriptFileName)
        #expect(FileManager.default.fileExists(atPath: saved.path))
    }

    @MainActor
    @Test func anIncompleteLiveTranscriptFallsBackToTheBatchProvider() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuLiveTests-\(UUID().uuidString)", isDirectory: true)
        let model = AppModel(
            repository: LocalMeetingRepository(rootURL: root),
            microphone: StubCaptureService(permission: true),
            systemAudio: StubCaptureService(permission: false),
            transcription: DualTrackTranscriptionService(),
            liveTranscription: FakeLiveTranscriptionService(isComplete: false),
            diarization: PassthroughDiarizationService(),
            analysis: StubAnalysisService()
        )

        await model.startRecording(title: "En vivo", participants: [], options: RecordingOptions(liveTranscriptionProvider: .elevenLabs))
        await model.stopRecording()
        let session = try #require(model.sessions.first)
        #expect(session.status == .completed)
        #expect(session.transcript?.engine == "Prueba")
        #expect(model.alertMessage?.contains(String(localized: "La transcripción en vivo quedó incompleta", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) == true)
    }

    @MainActor
    @Test func liveQuestionsAreAnsweredFromTheTranscriptSoFarAndSavedOnStop() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuipuLiveTests-\(UUID().uuidString)", isDirectory: true)
        let model = AppModel(
            repository: LocalMeetingRepository(rootURL: root),
            microphone: StubCaptureService(permission: true),
            systemAudio: StubCaptureService(permission: false),
            transcription: TranscriptionMustNotRunService(),
            liveTranscription: FakeLiveTranscriptionService(isComplete: true),
            diarization: PassthroughDiarizationService(),
            analysis: AnsweringAnalysisService()
        )
        await model.startRecording(title: "En vivo", participants: [], options: RecordingOptions(liveTranscriptionProvider: .elevenLabs))
        // Let the fake provider's committed phrase reach the feed.
        for _ in 0 ..< 50 where model.liveTranscript.segments.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }

        model.askLiveQuestion("¿Qué se dijo?")
        #expect(model.liveTranscript.questions.first?.state == .pending)
        for _ in 0 ..< 100 where model.liveTranscript.questions.first?.state == .pending {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(model.liveTranscript.questions.first?.state == .answered("1 frase · ¿Qué se dijo?"))

        await model.stopRecording()
        #expect(model.liveTranscript.questions.isEmpty)
        let session = try #require(model.sessions.first)
        #expect(session.questions?.first?.question == "¿Qué se dijo?")
        #expect(session.questions?.first?.state == .answered("1 frase · ¿Qué se dijo?"))
    }

    @Test func scribeWordsAreGroupedBySpeakerAndPause() {
        let words = [
            ScribeWord(text: "Hola", start: 0, end: 0.4, type: "word", speakerID: "speaker_0"),
            ScribeWord(text: " ", start: 0.4, end: 0.5, type: "spacing", speakerID: "speaker_0"),
            ScribeWord(text: "equipo.", start: 0.5, end: 1, type: "word", speakerID: "speaker_0"),
            ScribeWord(text: " ", start: 1, end: 1.1, type: "spacing", speakerID: nil),
            ScribeWord(text: "Buenas", start: 1.2, end: 1.6, type: "word", speakerID: "speaker_1"),
            ScribeWord(text: "Seguimos", start: 4, end: 4.5, type: "word", speakerID: "speaker_1")
        ]
        let segments = ScribeSegmentBuilder.segments(
            from: words,
            offset: 10,
            speakerName: ScribeSegmentBuilder.speakerNamer(defaultSpeaker: "Hablante 1", diarized: true)
        )
        #expect(segments.map(\.text) == ["Hola equipo.", "Buenas", "Seguimos"])
        #expect(segments.map(\.speaker) == ["Speaker 1", "Speaker 2", "Speaker 2"])
        #expect(segments.first?.startTime == 10)
        #expect(segments.first?.endTime == 11)
    }

    @Test func realtimeCommitsKeepOneTimedSegmentPerPhraseInEitherOrder() {
        var accumulator = RealtimeTranscriptAccumulator(speaker: "Tú")
        let words = [
            ScribeWord(text: "Hola", start: 0.5, end: 0.9, type: "word", speakerID: nil),
            ScribeWord(text: " ", start: 0.9, end: 1, type: "spacing", speakerID: nil),
            ScribeWord(text: "a todos", start: 1, end: 1.5, type: "word", speakerID: nil)
        ]
        _ = accumulator.committed(text: "Hola a todos", clock: 2)
        _ = accumulator.committedWithTimestamps(text: "Hola a todos", words: words, offset: 30)
        _ = accumulator.committedWithTimestamps(text: "Segunda frase", words: [
            ScribeWord(text: "Segunda frase", start: 3, end: 4, type: "word", speakerID: nil)
        ], offset: 30)
        _ = accumulator.committed(text: "Segunda frase", clock: 5)
        _ = accumulator.committed(text: "Sin tiempos", clock: 40)
        _ = accumulator.flushPending()

        #expect(accumulator.segments.map(\.text) == ["Hola a todos", "Segunda frase", "Sin tiempos"])
        #expect(accumulator.segments[0].startTime == 30.5)
        #expect(accumulator.segments[0].endTime == 31.5)
        #expect(accumulator.segments[2].endTime == 40)
        #expect(accumulator.segments.allSatisfy { $0.speaker == "Tú" })
    }

    @Test func realtimeErrorsDistinguishFatalFromRecoverable() throws {
        func message(_ json: String) throws -> ScribeRealtimeMessage {
            try JSONDecoder().decode(ScribeRealtimeMessage.self, from: Data(json.utf8))
        }
        guard case .fatal = try message(#"{"message_type":"auth_error","error":"bad key"}"#).disposition else {
            Issue.record("auth_error debe ser definitivo")
            return
        }
        #expect(try message(#"{"message_type":"session_time_limit_exceeded"}"#).disposition == .retry("session_time_limit_exceeded"))
        #expect(try message(#"{"message_type":"commit_throttled"}"#).disposition == .ignore)
    }

    @Test func pcmConverterResamplesStereoFloatToMono16Bit() throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_800))
        buffer.frameLength = 4_800
        for channel in 0 ..< 2 {
            for frame in 0 ..< 4_800 {
                buffer.floatChannelData![channel][frame] = sin(Float(frame) * 0.05) * 0.5
            }
        }
        let converter = PCM16StreamConverter(sampleRate: 16_000)
        var bytes = 0
        for _ in 0 ..< 10 { bytes += converter.convert(buffer)?.count ?? 0 }
        // One second of 48 kHz audio → about one second of 16 kHz 16-bit mono (32 000 bytes),
        // give or take what the resampler keeps between calls.
        #expect(abs(bytes - 32_000) < 1_000)
    }

    @Test func voiceDetectorIgnoresSilenceAndSteadyNoiseButHearsSpeech() {
        var detector = VoiceActivityDetector()
        let silence = detector.isVoice(level: -120, duration: 0.1)
        #expect(!silence)
        // A steady -45 dBFS hum is above the minimum but becomes the floor within seconds.
        for _ in 0 ..< 150 { _ = detector.isVoice(level: -45, duration: 0.1) }
        let hum = detector.isVoice(level: -45, duration: 0.1)
        let speech = detector.isVoice(level: -20, duration: 0.1)
        #expect(!hum)
        #expect(speech)
    }

    @Test func echoSuppressorLearnsTheCallLeakingIntoTheMicrophone() {
        var suppressor = EchoSuppressor()
        // Speakers: the call reaches the microphone 3 dB below its own level, for a while.
        for _ in 0 ..< 600 { _ = suppressor.isUserSpeech(microphoneLevel: -23, systemLevel: -20) }
        let leak = suppressor.isUserSpeech(microphoneLevel: -23, systemLevel: -20)
        // The user talking over the call is much louder at the microphone than the leak.
        let overlap = suppressor.isUserSpeech(microphoneLevel: -8, systemLevel: -20)
        #expect(!leak)
        #expect(overlap)

        var headphones = EchoSuppressor()
        for _ in 0 ..< 200 { _ = headphones.isUserSpeech(microphoneLevel: -65, systemLevel: -20) }
        let userWithHeadphones = headphones.isUserSpeech(microphoneLevel: -30, systemLevel: -20)
        #expect(userWithHeadphones)
    }

    @Test func streamTimelineMapsSkippedSilencesBackToTheRecordingClock() {
        var timeline = StreamTimeline()
        timeline.beginRun(stream: 0, source: 10)
        timeline.beginRun(stream: 4, source: 60)
        #expect(timeline.sourceTime(for: 1.5) == 11.5)
        #expect(timeline.sourceTime(for: 5) == 61)
        let segment = timeline.mapping(TranscriptSegment(startTime: 3.5, endTime: 4.5, speaker: "Tú", text: "x"))
        #expect(segment.startTime == 13.5)
        #expect(segment.endTime == 60.5)
    }

    @Test func voiceGateStreamsOnlySpeechAndRestoresRecordingTimes() async throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1))
        func buffer(amplitude: Float) -> AVAudioPCMBuffer {
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1_600)!
            buffer.frameLength = 1_600
            for frame in 0 ..< 1_600 {
                buffer.floatChannelData![0][frame] = amplitude * sin(Float(frame) * 0.3)
            }
            return buffer
        }
        let recorder = RecordingLiveTranscriptionService()
        let gate = VoiceGatedLiveTranscriptionSession(
            service: recorder,
            speaker: "Tú",
            role: .microphone,
            echo: EchoReference()
        ) { _ in }
        gate.start()
        // 1 s silence, 1 s speech, 2 s silence, 0.5 s speech, in 100 ms buffers.
        for _ in 0 ..< 10 { gate.append(buffer(amplitude: 0)) }
        for _ in 0 ..< 10 { gate.append(buffer(amplitude: 0.3)) }
        for _ in 0 ..< 20 { gate.append(buffer(amplitude: 0)) }
        for _ in 0 ..< 5 { gate.append(buffer(amplitude: 0.3)) }

        // Lead-in + speech + tail of the first phrase, then lead-in + the second phrase:
        // well under the 4.5 s captured.
        let sent = recorder.state.sentSeconds
        #expect(sent > 2.6 && sent < 3.4)
        #expect(recorder.state.commits == 1)

        // The provider reports a phrase at 0.35 s of what it received: that is 1.05 s into
        // the recording (the first run starts with the 0.3 s lead-in before 1.0 s).
        let outcome = await gate.finish()
        let first = try #require(outcome.segments.first)
        #expect(abs(first.startTime - 1.05) < 0.001)
    }

    @Test func processWaitUntilExitTerminatesAndThrowsWhenItTimesOut() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sleep")
        process.arguments = ["5"]
        try process.run()

        #expect(throws: ProcessTimeoutError.self) {
            try process.waitUntilExit(timeout: 0.3)
        }
        // `terminate()` delivers SIGTERM asynchronously, so give the process a moment to
        // actually exit before asserting it's gone.
        process.waitUntilExit()
        #expect(!process.isRunning)
    }

    @Test func runCancellableTerminatesItsProcessWhenTheAwaitingTaskIsCancelled() async throws {
        let task = Task<Bool, Never> {
            do {
                try await runCancellable { token -> Void in
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: "/bin/sleep")
                    process.arguments = ["5"]
                    try process.run()
                    token.register(process)
                    try process.waitUntilExit(timeout: 10)
                    if token.wasCancelled { throw CancellationError() }
                }
                return false
            } catch is CancellationError {
                return true
            } catch {
                return false
            }
        }
        try await Task.sleep(for: .milliseconds(200))
        task.cancel()

        #expect(await task.value)
    }

    @Test func activityAttributionRenamesOnlyGenericSystemSpeakerWhenEvidenceIsStrong() {
        let transcript = MeetingTranscript(
            segments: [
                TranscriptSegment(startTime: 0, endTime: 4, speaker: "Tú", text: "Bienvenidos"),
                TranscriptSegment(startTime: 4, endTime: 9, speaker: "Hablante 1", text: "Revisemos el avance"),
                TranscriptSegment(startTime: 9, endTime: 12, speaker: "Hablante 1", text: "De acuerdo")
            ],
            engine: "Test"
        )
        let events = [
            SpeakerActivityEvent(timestamp: 3.5, speakers: ["Ana"], source: .accessibility, confidence: 0.8),
            SpeakerActivityEvent(timestamp: 9, speakers: [], source: .accessibility, confidence: 1)
        ]

        let result = ActivityBasedSpeakerAttributionService().apply(
            to: transcript,
            events: events,
            sessionDuration: 12
        )

        #expect(result.segments[0].speaker == "Tú")
        #expect(result.segments[1].speaker == "Ana")
        #expect(result.segments[2].speaker == "Hablante 1")
    }
}

private actor FailingCaptureSaveRepository: MeetingRepository {
    let base: LocalMeetingRepository
    private var saves = 0
    private let failOnSave: Int
    init(root: URL, failOnSave: Int = 1) { base = LocalMeetingRepository(rootURL: root); self.failOnSave = failOnSave }
    func sessions() async throws -> [MeetingSession] { try await base.sessions() }
    func create(_ session: MeetingSession) async throws -> URL { try await base.create(session) }
    func save(_ session: MeetingSession) async throws {
        saves += 1
        if saves == failOnSave { throw CocoaError(.fileWriteOutOfSpace) }
        try await base.save(session)
    }
    func delete(id: UUID) async throws { try await base.delete(id: id) }
    func adopt(folder: URL) async throws -> MeetingSession? { try await base.adopt(folder: folder) }
    nonisolated func directory(for id: UUID) -> URL { base.directory(for: id) }
}

private struct StubAnalysisService: MeetingAnalysisService {
    func analyze(
        session: MeetingSession,
        transcript: MeetingTranscript,
        template: ReportTemplate
    ) async throws -> MeetingReport {
        MeetingReport(
            title: session.title,
            date: session.startedAt,
            duration: session.duration,
            participants: session.participants,
            executiveSummary: "Reporte generado por la IA de prueba.",
            topics: ["Prueba"],
            decisions: [],
            tasks: [],
            commitments: [],
            risks: [],
            nextSteps: [],
            engine: "IA de prueba"
        )
    }
}

/// Records how many analyses overlap. The first template is the slowest, so reports finish in
/// reverse order and the test also proves they are stored in template order.
private actor ConcurrencyProbe {
    private(set) var running = 0
    private(set) var maxRunning = 0

    func enter() {
        running += 1
        maxRunning = max(maxRunning, running)
    }

    func leave() { running -= 1 }
}

private struct SlowAnalysisService: MeetingAnalysisService {
    let probe: ConcurrencyProbe
    let delays: [String: Int]

    func analyze(
        session: MeetingSession,
        transcript: MeetingTranscript,
        template: ReportTemplate
    ) async throws -> MeetingReport {
        await probe.enter()
        try? await Task.sleep(for: .milliseconds(delays[template.name] ?? 50))
        await probe.leave()
        return try await StubAnalysisService().analyze(session: session, transcript: transcript, template: template)
    }
}

private struct PartiallyFailingAnalysisService: MeetingAnalysisService {
    func analyze(session: MeetingSession, transcript: MeetingTranscript, template: ReportTemplate) async throws -> MeetingReport {
        if template.name == "Fail" { throw CocoaError(.fileReadUnknown) }
        return try await StubAnalysisService().analyze(session: session, transcript: transcript, template: template)
    }
}

private struct CancelledAnalysisService: MeetingAnalysisService {
    func analyze(session: MeetingSession, transcript: MeetingTranscript, template: ReportTemplate) async throws -> MeetingReport {
        throw CancellationError()
    }
}

private struct TranscriptionMustNotRunService: TranscriptionService {
    func transcribe(
        microphoneURL: URL?,
        systemAudioURL: URL?,
        duration: TimeInterval
    ) async throws -> MeetingTranscript {
        throw CancellationError()
    }
}

private struct DualTrackTranscriptionService: TranscriptionService {
    func transcribe(
        microphoneURL: URL?,
        systemAudioURL: URL?,
        duration: TimeInterval
    ) async throws -> MeetingTranscript {
        MeetingTranscript(
            segments: [
                TranscriptSegment(startTime: 0, endTime: 2, speaker: "Tú", text: "Micrófono"),
                TranscriptSegment(startTime: 0, endTime: 2, speaker: "Hablante 1", text: "Sistema")
            ],
            engine: "Prueba"
        )
    }
}

/// Simulates a long-running transcription so tests can exercise `AppModel.cancelProcessing()`:
/// `Task.sleep` is itself cancellation-aware, so cancelling the enclosing task makes this throw
/// `CancellationError`, mirroring how the real CLI-backed services respond to cancellation.
private struct SleepingTranscriptionService: TranscriptionService {
    func transcribe(
        microphoneURL: URL?,
        systemAudioURL: URL?,
        duration: TimeInterval
    ) async throws -> MeetingTranscript {
        try await Task.sleep(for: .seconds(5))
        return MeetingTranscript(segments: [], engine: "no debería completarse")
    }
}

private final class StubCaptureService: AudioCaptureService, @unchecked Sendable {
    var levelHandler: (@Sendable (Float) -> Void)?
    var failureHandler: (@Sendable (String) -> Void)?
    var bufferHandler: (@Sendable (AVAudioPCMBuffer) -> Void)?
    let permission: Bool
    private(set) var started = false
    private(set) var stopped = false

    init(permission: Bool) {
        self.permission = permission
    }

    func requestPermission() async -> Bool { permission }

    func startRecording(to url: URL) async throws {
        started = true
        let format = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 160)!
        buffer.frameLength = 160
        try file.write(from: buffer)
        bufferHandler?(buffer)
    }

    func stopRecording() async {
        stopped = true
    }

    func setMuted(_ muted: Bool) async {}
}


private struct FakeLiveTranscriptionService: LiveTranscriptionService {
    let isComplete: Bool
    private let counter = BufferCounter()

    init(isComplete: Bool) {
        self.isComplete = isComplete
    }

    var engineName: String { "Fake en vivo" }
    var appendedBuffers: Int { counter.value }

    func makeSession(
        speaker: String,
        eventHandler: @escaping @Sendable (LiveTranscriptEvent) -> Void
    ) -> any LiveTranscriptionSession {
        FakeLiveTranscriptionSession(speaker: speaker, isComplete: isComplete, counter: counter, eventHandler: eventHandler)
    }

    final class BufferCounter: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        var value: Int { lock.withLock { count } }
        func increment() { lock.withLock { count += 1 } }
    }
}

private final class FakeLiveTranscriptionSession: LiveTranscriptionSession, @unchecked Sendable {
    let speaker: String
    let isComplete: Bool
    let counter: FakeLiveTranscriptionService.BufferCounter
    let eventHandler: @Sendable (LiveTranscriptEvent) -> Void

    init(
        speaker: String,
        isComplete: Bool,
        counter: FakeLiveTranscriptionService.BufferCounter,
        eventHandler: @escaping @Sendable (LiveTranscriptEvent) -> Void
    ) {
        self.speaker = speaker
        self.isComplete = isComplete
        self.counter = counter
        self.eventHandler = eventHandler
    }

    func start() {
        eventHandler(.stateChanged(.live))
        eventHandler(.committed(TranscriptSegment(startTime: 0, endTime: 2, speaker: speaker, text: "Hola en vivo")))
    }
    func append(_ buffer: AVAudioPCMBuffer) { counter.increment() }
    func commitPendingSpeech() {}
    func cancel() {}

    func finish() async -> LiveTranscriptionOutcome {
        LiveTranscriptionOutcome(
            segments: [TranscriptSegment(startTime: 0, endTime: 2, speaker: speaker, text: "Hola en vivo")],
            isComplete: isComplete,
            failure: isComplete ? nil : "sin conexión"
        )
    }
}


/// Records what a gated session forwards, as the provider would receive it.
private struct RecordingLiveTranscriptionService: LiveTranscriptionService {
    final class State: @unchecked Sendable {
        private let lock = NSLock()
        private var seconds: TimeInterval = 0
        private var commitCount = 0
        var sentSeconds: TimeInterval { lock.withLock { seconds } }
        var commits: Int { lock.withLock { commitCount } }
        func add(_ duration: TimeInterval) { lock.withLock { seconds += duration } }
        func commit() { lock.withLock { commitCount += 1 } }
    }

    let state = State()
    var engineName: String { "Grabadora" }

    func makeSession(
        speaker: String,
        eventHandler: @escaping @Sendable (LiveTranscriptEvent) -> Void
    ) -> any LiveTranscriptionSession {
        Session(speaker: speaker, state: state)
    }

    final class Session: LiveTranscriptionSession, @unchecked Sendable {
        let speaker: String
        let state: State

        init(speaker: String, state: State) {
            self.speaker = speaker
            self.state = state
        }

        func start() {}
        func cancel() {}
        func append(_ buffer: AVAudioPCMBuffer) {
            state.add(Double(buffer.frameLength) / buffer.format.sampleRate)
        }
        func commitPendingSpeech() { state.commit() }
        func finish() async -> LiveTranscriptionOutcome {
            LiveTranscriptionOutcome(
                segments: [TranscriptSegment(startTime: 0.35, endTime: 0.9, speaker: speaker, text: "Hola")],
                isComplete: true,
                failure: nil
            )
        }
    }
}


/// Answers a live question with how much transcript it received, proving what was sent.
private struct AnsweringAnalysisService: MeetingAnalysisService {
    func analyze(
        session: MeetingSession,
        transcript: MeetingTranscript,
        template: ReportTemplate
    ) async throws -> MeetingReport {
        let question = template.instructions.components(separatedBy: "User question: ").last ?? ""
        return MeetingReport(
            title: session.title,
            date: session.startedAt,
            duration: session.duration,
            participants: session.participants,
            sections: [ReportSectionContent(
                key: "respuesta",
                title: "Respuesta",
                kind: .text,
                text: "\(transcript.segments.count) frase · \(question)"
            )]
        )
    }
}
