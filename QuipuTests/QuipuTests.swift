import AVFoundation
import Combine
import Foundation
import Testing
@testable import Quipu

struct QuipuTests {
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
        #expect(report.markdown(transcript: transcript).contains("## Transcripción"))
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
        #expect(model.sessions.first?.errorMessage?.contains("interrumpió") == true)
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
        #expect(model.sessions.first?.reportRecords.last?.templateName == "Reporte general")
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
            "Reporte general",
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
        #expect(!report.markdown(transcript: nil).contains("Resumen ejecutivo"))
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

        AppModel.removeProcessingLeftovers(in: [folder])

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

        #expect(model.phase == .failed("Cancelado por el usuario."))
        #expect(model.sessions.first?.status == .failed)
        #expect(model.sessions.first?.errorMessage == "Cancelado por el usuario.")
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
    }

    func stopRecording() async {
        stopped = true
    }

    func setMuted(_ muted: Bool) async {}
}
