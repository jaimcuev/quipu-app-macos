import AppKit
import AVFoundation
import Combine
import CoreGraphics
import Foundation
import os
import UniformTypeIdentifiers

enum ProcessingStage: Equatable {
    case preparingSources
    case transcribing
    case identifyingSpeakers
    case generatingReport

    var label: String {
        switch self {
        case .preparingSources: "Preparando fuentes de audio…"
        case .transcribing: "Transcribiendo audio…"
        case .identifyingSpeakers: "Identificando hablantes…"
        case .generatingReport: "Generando reporte…"
        }
    }
}

/// Holds the recording elapsed-time tick in its own small `ObservableObject`, separate from
/// `AppModel`. `AppModel` bundles a lot of state (the full session list, transcripts, etc.); if
/// the once-per-second tick lived on it as `@Published`, every view observing `AppModel` —
/// including the whole session list in `ContentView` — would re-evaluate its body every second
/// while recording. Only the small view that actually displays the clock (`RecordingControl` /
/// `RecordingElapsedLabel`) observes this object instead.
@MainActor
final class RecordingElapsedTimer: ObservableObject {
    @Published fileprivate(set) var value: TimeInterval = 0
}

@MainActor
final class AppModel: ObservableObject {
    enum RecordingPhase: Equatable {
        case idle
        case preparing
        case recording
        case processing
        case failed(String)
    }

    private static let logger = Logger(subsystem: "com.morph.Quipu", category: "AppModel")

    @Published private(set) var sessions: [MeetingSession] = [] {
        didSet { sessionsRevision &+= 1 }
    }
    /// Cheap change token for `sessions`. Views key derived work (such as the search index) on
    /// it instead of on the array itself, whose `Equatable` comparison walks every transcript.
    private(set) var sessionsRevision = 0
    @Published private(set) var projects: [MeetingProject]
    /// `nil` represents the cross-project "Todas las llamadas" view.
    @Published var selectedProjectID: UUID?
    @Published var selection: UUID?
    @Published private(set) var phase: RecordingPhase = .idle
    @Published private(set) var captureStatus = AudioCaptureStatus()
    @Published private(set) var captureSilenceWarning: String?
    @Published private(set) var processingStage: ProcessingStage?
    @Published var alertMessage: String?
    @Published var isPresentingRecordingSetup = false
    @Published var keepAudioAfterProcessing = true
    @Published var analysisProvider: MeetingAnalysisProvider {
        didSet { UserDefaults.standard.set(analysisProvider.rawValue, forKey: "analysisProvider") }
    }
    @Published private(set) var reportTemplates: [ReportTemplate]
    @Published private(set) var projectContextHistory: [UUID: [ProjectContextDocument]]
    @Published private(set) var runtimeStatus = LocalRuntimeStatus.checking

    let elapsedTimer = RecordingElapsedTimer()
    let audioLevels = RecordingAudioLevels()
    private let audioLevelMonitor = AudioLevelMonitor()
    var elapsed: TimeInterval { elapsedTimer.value }

    private let repository: any MeetingRepository
    private let microphone: any AudioCaptureService
    private let systemAudio: any AudioCaptureService
    private let processingPipeline: MeetingProcessingPipeline
    private let audioMergeService = AudioMergeService()
    private let analysisOverride: (any MeetingAnalysisService)?
    private let exportService = ReportExportService()
    private let templateStore = ReportTemplateStore()
    private let projectStore: ProjectStore
    private let projectContextStore: ProjectContextStore
    private var currentSession: MeetingSession?
    /// The session currently owned by an in-app processing task. `reload()` also performs
    /// crash recovery, so it must not mistake this persisted `.processing` state for a
    /// process abandoned by a previous app launch.
    private var activeProcessingSessionID: UUID?
    private var timer: Timer?
    private var activeTask: Task<Void, Never>?
    private var transcriptUndoHistory: [UUID: [[TranscriptSegment]]] = [:]
    private var transcriptRedoHistory: [UUID: [[TranscriptSegment]]] = [:]
    /// Interrupted sessions can only come from a previous launch, so recovery (which checks the
    /// audio files of every session and may rewrite them) runs once instead of on every reload.
    private var hasRecoveredInterruptedSessions = false
    private var microphoneLastAudibleAt: Date?
    private var systemAudioLastAudibleAt: Date?

    private static let silenceAlertThreshold: TimeInterval = 60
    /// Parallel report generations per request. Each one is a separate Codex/Claude/Bob process;
    /// a small cap avoids tripping the providers' rate limits with many selected templates.
    private static let maxConcurrentReports = 3

    init(
        repository: any MeetingRepository = LocalMeetingRepository(),
        microphone: any AudioCaptureService = MicrophoneCaptureService(),
        systemAudio: any AudioCaptureService = SystemAudioCaptureService(),
        transcription: any TranscriptionService = LocalWhisperTranscriptionService(),
        diarization: any SpeakerDiarizationService = LocalPyannoteDiarizationService(),
        analysis: (any MeetingAnalysisService)? = nil,
        projectStore: ProjectStore = ProjectStore(),
        projectContextStore: ProjectContextStore = ProjectContextStore()
    ) {
        self.analysisProvider = MeetingAnalysisProvider(
            rawValue: UserDefaults.standard.string(forKey: "analysisProvider") ?? "codex"
        ) ?? .codex
        self.reportTemplates = ReportTemplateStore().load()
        self.projectStore = projectStore
        self.projectContextStore = projectContextStore
        self.projects = projectStore.load()
        self.projectContextHistory = projectContextStore.load()
        self.selectedProjectID = nil
        self.repository = repository
        self.microphone = microphone
        self.systemAudio = systemAudio
        self.processingPipeline = MeetingProcessingPipeline(transcription: transcription, diarization: diarization)
        self.analysisOverride = analysis

        let monitor = audioLevelMonitor
        self.microphone.levelHandler = { value in
            monitor.record(value, from: .microphone)
        }
        self.systemAudio.levelHandler = { value in
            monitor.record(value, from: .systemAudio)
        }
        self.microphone.failureHandler = { [weak self] message in
            Task { @MainActor in self?.handleCaptureFailure(.microphone, message: message) }
        }
        self.systemAudio.failureHandler = { [weak self] message in
            Task { @MainActor in self?.handleCaptureFailure(.systemAudio, message: message) }
        }
    }

    /// The other source keeps recording; the meeting is only partially lost, so warn at once
    /// instead of letting the user discover a truncated file after stopping.
    private func handleCaptureFailure(_ source: CaptureSource, message: String) {
        guard phase == .recording else { return }
        switch source {
        case .microphone:
            captureStatus.microphone = .failed
            alertMessage = "El micrófono dejó de guardarse: \(message)"
        case .systemAudio:
            captureStatus.systemAudio = .failed
            alertMessage = "El audio del sistema dejó de guardarse: \(message)"
        }
        Self.logger.error("Fallo de escritura de audio: \(message, privacy: .public)")
    }

    var selectedSession: MeetingSession? {
        sessions.first { $0.id == selection }
    }

    var selectedProject: MeetingProject? {
        guard let selectedProjectID else { return nil }
        return projects.first { $0.id == selectedProjectID }
    }

    func project(for session: MeetingSession) -> MeetingProject {
        projects.first { $0.id == (session.projectID ?? MeetingProject.defaultID) } ?? .default
    }

    func createProject(named name: String, clientName: String? = nil) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        guard !projects.contains(where: { $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) else {
            alertMessage = "Ya existe un proyecto con ese nombre."
            return
        }
        let clientName = clientName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let project = MeetingProject(name: name, clientName: clientName?.isEmpty == false ? clientName : nil)
        var updatedProjects = projects + [project]
        updatedProjects.sort { lhs, rhs in
            if lhs.isDefault { return true }
            if rhs.isDefault { return false }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        do {
            try projectStore.persist(updatedProjects)
            projects = updatedProjects
            selectedProjectID = project.id
        } catch {
            alertMessage = "No se pudo guardar el proyecto: \(error.localizedDescription)"
        }
    }

    func updateProject(_ project: MeetingProject, name: String, clientName: String?) {
        guard !project.isDefault else { return }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            alertMessage = "El nombre del proyecto no puede estar vacío."
            return
        }
        guard !projects.contains(where: {
            $0.id != project.id && $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }) else {
            alertMessage = "Ya existe un proyecto con ese nombre."
            return
        }
        guard let index = projects.firstIndex(where: { $0.id == project.id }) else { return }
        let cleanedClient = clientName?.trimmingCharacters(in: .whitespacesAndNewlines)
        var updated = projects
        updated[index].name = name
        updated[index].clientName = cleanedClient?.isEmpty == false ? cleanedClient : nil
        do {
            try projectStore.persist(updated)
            projects = updated
        } catch {
            alertMessage = "No se pudo actualizar el proyecto: \(error.localizedDescription)"
        }
    }

    func projectContext(for project: MeetingProject) -> ProjectContextDocument? {
        projectContextHistory[project.id]?.first
    }

    func projectContexts(for project: MeetingProject) -> [ProjectContextDocument] {
        projectContextHistory[project.id] ?? []
    }

    func isProjectContextCurrent(for project: MeetingProject) -> Bool {
        guard let document = projectContext(for: project) else { return false }
        let sourceIDs = Set(sessions.compactMap { session -> UUID? in
            guard (session.projectID ?? MeetingProject.defaultID) == project.id,
                  session.transcript != nil else { return nil }
            return session.id
        })
        return sourceIDs == Set(document.sourceSessionIDs)
    }

    func updateContextSections(_ sections: [ReportSectionSpec], for project: MeetingProject) {
        guard let index = projects.firstIndex(where: { $0.id == project.id }), !sections.isEmpty else { return }
        var updated = projects
        updated[index].contextSections = sections
        do {
            try projectStore.persist(updated)
            projects = updated
        } catch {
            alertMessage = "No se pudo guardar las secciones del proyecto: \(error.localizedDescription)"
        }
    }

    /// Rebuilds the project's living context from its original call transcripts. Existing
    /// context is deliberately not supplied as a source: the generated document stays
    /// auditable and cannot amplify an earlier inference on every refresh.
    func refreshProjectContext(for project: MeetingProject, provider: MeetingAnalysisProvider? = nil) async {
        guard phase == .idle || isFailure else { return }
        let sourceSessions = sessions
            .filter { ($0.projectID ?? MeetingProject.defaultID) == project.id && $0.transcript != nil }
            .sorted { $0.startedAt < $1.startedAt }
        guard !sourceSessions.isEmpty else {
            alertMessage = "Este proyecto aún no tiene llamadas transcritas para actualizar su contexto."
            return
        }

        let transcript = Self.projectTranscript(from: sourceSessions)
        let template = ReportTemplate(
            name: "Contexto vivo · \(project.name)",
            instructions: "Sintetiza el estado actual del proyecto a partir de todas las llamadas incluidas. " +
                "Deduplica la información repetida, prioriza lo más reciente cuando exista un cambio explícito " +
                "y no presentes inferencias como hechos. Cada elemento debe ser breve y útil como memoria de proyecto.",
            sections: project.contextSections
        )
        let syntheticSession = MeetingSession(
            projectID: project.id,
            title: "Contexto del proyecto: \(project.name)",
            startedAt: .now,
            duration: sourceSessions.reduce(0) { $0 + $1.duration },
            participants: Array(Set(sourceSessions.flatMap(\.participants))).sorted(),
            status: .completed,
            transcript: transcript
        )
        phase = .processing
        processingStage = .generatingReport
        await withCancellableTask { [weak self] in
            guard let self else { return }
            do {
                let report = try await self.analysisService(for: provider ?? self.analysisProvider).analyze(
                    session: syntheticSession,
                    transcript: transcript,
                    template: template
                )
                let document = ProjectContextDocument(
                    projectID: project.id,
                    report: report,
                    updatedAt: .now,
                    sourceSessionIDs: sourceSessions.map(\.id)
                )
                var updated = self.projectContextHistory
                updated[project.id, default: []].insert(document, at: 0)
                try self.projectContextStore.persist(updated)
                self.projectContextHistory = updated
            } catch is CancellationError {
                // Cancellation is already represented by the processing control; preserve the
                // previous context rather than replacing it with an incomplete result.
            } catch {
                self.alertMessage = error.localizedDescription
            }
        }
        phase = .idle
        processingStage = nil
    }

    private static func projectTranscript(from sessions: [MeetingSession]) -> MeetingTranscript {
        var offset: TimeInterval = 0
        var segments: [TranscriptSegment] = []
        for session in sessions {
            let label = "Llamada: \(session.title) · \(session.startedAt.formatted(date: .abbreviated, time: .omitted))"
            segments.append(TranscriptSegment(startTime: offset, endTime: offset, speaker: "Sistema", text: label))
            let source = session.transcript?.segments ?? []
            segments += source.map { segment in
                TranscriptSegment(
                    startTime: offset + segment.startTime,
                    endTime: offset + segment.endTime,
                    speaker: segment.speaker,
                    text: segment.text
                )
            }
            offset += max(session.duration, source.last?.endTime ?? 0) + 1
        }
        return MeetingTranscript(segments: segments, engine: "Contexto de proyecto")
    }

    func move(_ session: MeetingSession, to project: MeetingProject) async {
        guard session.projectID != project.id else { return }
        var updated = session
        updated.projectID = project.id
        do {
            try await repository.save(updated)
            await reload()
            selection = session.id
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    var isRecording: Bool { phase == .recording }

    var isBusy: Bool {
        switch phase {
        case .preparing, .recording, .processing: true
        case .idle, .failed: false
        }
    }

    var microphonePermissionGranted: Bool {
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    }

    var screenPermissionGranted: Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// Cancels the recording/transcription/report-generation operation currently in flight, if
    /// any. Every CLI-backed service registers its running `Process` with a cancellation token
    /// (see `runCancellable` in ProcessExecution.swift) that gets terminated when this task is
    /// cancelled — previously a hung or merely slow operation had no way to be stopped short of
    /// waiting for its timeout or force-quitting the app.
    func cancelProcessing() {
        activeTask?.cancel()
    }

    /// Runs `operation` as a Task this instance can cancel via `cancelProcessing()`, then awaits
    /// it as if it had been called directly — callers don't need to change how they await it.
    private func withCancellableTask(_ operation: @escaping () async -> Void) async {
        let task = Task<Void, Never> { await operation() }
        activeTask = task
        await task.value
        activeTask = nil
    }

    private func message(for error: Error) -> String {
        error is CancellationError ? "Cancelado por el usuario." : error.localizedDescription
    }

    func launch() async {
        async let sessions: Void = reload()
        async let runtime: Void = refreshRuntimeStatus()
        _ = await (sessions, runtime)
    }

    func refreshRuntimeStatus() async {
        runtimeStatus = await RuntimeDiagnosticsService().check()
    }

    func reload() async {
        do {
            let storedSessions = try await repository.sessions()
            if hasRecoveredInterruptedSessions {
                sessions = storedSessions
            } else {
                sessions = try await recoverInterruptedSessions(in: storedSessions)
                hasRecoveredInterruptedSessions = true
            }
            if selection == nil { selection = sessions.first?.id }
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func startRecording(title: String, participants: [String], projectID: UUID? = nil) async {
        guard phase == .idle || isFailure else { return }
        audioLevelMonitor.reset()
        audioLevels.update(AudioLevels())
        phase = .preparing
        processingStage = .preparingSources
        captureStatus.microphone = .requestingPermission
        captureStatus.systemAudio = .requestingPermission

        let microphoneAllowed = await microphone.requestPermission()
        captureStatus.microphone = microphoneAllowed ? .inactive : .unavailable
        let systemAllowed = await systemAudio.requestPermission()
        captureStatus.systemAudio = systemAllowed ? .inactive : .unavailable

        guard microphoneAllowed || systemAllowed else {
            phase = .failed("Quipu necesita al menos una fuente de audio disponible.")
            return
        }

        var session = MeetingSession(
            projectID: projectID ?? selectedProjectID ?? MeetingProject.defaultID,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Reunión \(Date.now.formatted(date: .abbreviated, time: .shortened))" : title,
            participants: participants,
            speakerActivity: []
        )

        do {
            let folder = try await repository.create(session)
            var startedSources = 0

            if microphoneAllowed {
                do {
                    let name = "microphone.m4a"
                    try await microphone.startRecording(to: folder.appendingPathComponent(name))
                    session.microphoneFileName = name
                    session.microphoneStartedAt = .now
                    // Persist each source as soon as it starts. If Quipu is interrupted while
                    // the second source is being configured, the first recording remains
                    // discoverable and can be recovered on the next launch.
                    try await repository.save(session)
                    captureStatus.microphone = .recording
                    microphoneLastAudibleAt = .now
                    startedSources += 1
                } catch {
                    captureStatus.microphone = .failed
                    alertMessage = error.localizedDescription
                }
            }

            if systemAllowed {
                do {
                    let name = "system-audio.m4a"
                    try await systemAudio.startRecording(to: folder.appendingPathComponent(name))
                    session.systemAudioFileName = name
                    session.systemAudioStartedAt = .now
                    try await repository.save(session)
                    captureStatus.systemAudio = .recording
                    systemAudioLastAudibleAt = .now
                    startedSources += 1
                } catch {
                    captureStatus.systemAudio = .failed
                    alertMessage = error.localizedDescription
                }
            }

            guard startedSources > 0 else {
                session.status = .failed
                session.errorMessage = "No fue posible iniciar ninguna fuente de audio."
                try await repository.save(session)
                phase = .failed(session.errorMessage!)
                await reload()
                return
            }

            currentSession = session
            try await repository.save(session)
            elapsedTimer.value = 0
            phase = .recording
            processingStage = nil
            startTimer()
            await reload()
            selection = session.id
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    func stopRecording() async {
        guard var session = currentSession, phase == .recording else { return }
        timer?.invalidate()
        timer = nil
        session.duration = max(elapsed, Date.now.timeIntervalSince(session.startedAt))
        if session.speakerActivity?.last?.speakers.isEmpty == false {
            session.speakerActivity?.append(
                SpeakerActivityEvent(
                    timestamp: session.duration,
                    speakers: [],
                    source: .accessibility,
                    confidence: 1
                )
            )
        }
        async let micStop: Void = microphone.stopRecording()
        async let systemStop: Void = systemAudio.stopRecording()
        _ = await (micStop, systemStop)
        captureStatus = AudioCaptureStatus()
        audioLevelMonitor.reset()
        audioLevels.update(AudioLevels())
        captureSilenceWarning = nil
        microphoneLastAudibleAt = nil
        systemAudioLastAudibleAt = nil
        session.status = .readyToProcess
        session.audioValidations = await Self.validateAudioFiles(
            in: repository.directory(for: session.id),
            fileNames: [session.microphoneFileName, session.systemAudioFileName]
        )
        currentSession = nil
        await saveIgnoringErrors(session)
        phase = .idle
        processingStage = nil
        await reload()
        selection = session.id
    }

    func toggleMicrophoneCapture() async {
        await setCaptureMuted(.microphone, muted: captureStatus.microphone != .muted)
    }

    func toggleSystemAudioCapture() async {
        await setCaptureMuted(.systemAudio, muted: captureStatus.systemAudio != .muted)
    }

    private func setCaptureMuted(_ source: CaptureSource, muted: Bool) async {
        guard phase == .recording else { return }
        switch source {
        case .microphone:
            guard captureStatus.microphone == .recording || captureStatus.microphone == .muted else { return }
            await microphone.setMuted(muted)
            captureStatus.microphone = muted ? .muted : .recording
            audioLevelMonitor.reset(.microphone)
            var levels = audioLevels.value
            levels.microphone = 0
            audioLevels.update(levels)
            microphoneLastAudibleAt = muted ? nil : .now
        case .systemAudio:
            guard captureStatus.systemAudio == .recording || captureStatus.systemAudio == .muted else { return }
            await systemAudio.setMuted(muted)
            captureStatus.systemAudio = muted ? .muted : .recording
            audioLevelMonitor.reset(.systemAudio)
            var levels = audioLevels.value
            levels.systemAudio = 0
            audioLevels.update(levels)
            systemAudioLastAudibleAt = muted ? nil : .now
        }
        updateCaptureSilenceWarning(now: .now)
    }

    func retranscribe(_ session: MeetingSession, using sourceMode: TranscriptSourceMode = .bothDeduplicated) async {
        guard phase == .idle || isFailure else { return }
        guard session.microphoneFileName != nil || session.systemAudioFileName != nil else {
            alertMessage = "Esta sesión ya no conserva archivos de audio para volver a transcribir."
            return
        }
        var processingSession = session
        processingSession.status = .processing
        processingSession.errorMessage = nil
        activeProcessingSessionID = processingSession.id
        phase = .processing
        processingStage = .transcribing
        await saveIgnoringErrors(processingSession)
        await reload()
        selection = session.id
        await withCancellableTask { [weak self] in await self?.processSession(processingSession, sourceMode: sourceMode) }
    }

    func mergeCandidates(for session: MeetingSession) -> [MeetingSession] {
        sessions.filter {
            $0.id != session.id &&
            ($0.microphoneFileName != nil || $0.systemAudioFileName != nil) &&
            $0.status != .recording && $0.status != .processing
        }
    }

    /// Creates a third session with concatenated, normalized audio tracks. Original sessions,
    /// their reports and their audio remain untouched.
    func merge(_ first: MeetingSession, with second: MeetingSession) async {
        guard phase == .idle || isFailure else { return }
        let parts = [first, second].sorted { $0.startedAt < $1.startedAt }
        let sourceFolders = parts.map { repository.directory(for: $0.id) }
        let microphoneURLs = zip(parts, sourceFolders).compactMap { session, folder in
            Self.existingAudioURL(named: session.microphoneFileName, in: folder)
        }
        let systemURLs = zip(parts, sourceFolders).compactMap { session, folder in
            Self.existingAudioURL(named: session.systemAudioFileName, in: folder)
        }
        guard !microphoneURLs.isEmpty || !systemURLs.isEmpty else {
            alertMessage = "Las grabaciones seleccionadas ya no conservan audio utilizable."
            return
        }

        var merged = MeetingSession(
            projectID: first.projectID ?? selectedProjectID ?? MeetingProject.defaultID,
            title: "\(parts[0].title) + \(parts[1].title)",
            startedAt: parts[0].startedAt,
            duration: parts.reduce(0) { $0 + $1.duration },
            participants: Array(Set(parts.flatMap(\.participants))).sorted(),
            status: .readyToProcess,
            recordingParts: parts.map { RecordingPart(id: $0.id, title: $0.title, duration: $0.duration) }
        )
        phase = .preparing
        processingStage = .preparingSources
        do {
            let folder = try await repository.create(merged)
            // Decoding and re-encoding long recordings takes minutes; keep it off the main actor.
            let mergeService = audioMergeService
            if !microphoneURLs.isEmpty {
                let name = "merged-microphone.wav"
                let outputURL = folder.appendingPathComponent(name)
                try await Task.detached(priority: .userInitiated) {
                    try mergeService.merge(microphoneURLs, outputURL: outputURL)
                }.value
                merged.microphoneFileName = name
            }
            if !systemURLs.isEmpty {
                let name = "merged-system-audio.wav"
                let outputURL = folder.appendingPathComponent(name)
                try await Task.detached(priority: .userInitiated) {
                    try mergeService.merge(systemURLs, outputURL: outputURL)
                }.value
                merged.systemAudioFileName = name
            }
            merged.audioValidations = await Self.validateAudioFiles(
                in: folder,
                fileNames: [merged.microphoneFileName, merged.systemAudioFileName]
            )
            try await repository.save(merged)
            phase = .idle
            processingStage = nil
            await reload()
            selection = merged.id
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    func generateReports(_ session: MeetingSession, templates: [ReportTemplate], provider: MeetingAnalysisProvider? = nil) async {
        guard phase == .idle || isFailure else { return }
        guard let transcript = session.transcript else {
            alertMessage = "Esta sesión todavía no tiene una transcripción para generar el reporte."
            return
        }
        guard !templates.isEmpty else { return }
        let service = analysisService(for: provider ?? analysisProvider)

        var processingSession = session
        processingSession.status = .processing
        processingSession.errorMessage = nil
        activeProcessingSessionID = processingSession.id
        phase = .processing
        processingStage = .generatingReport
        await saveIgnoringErrors(processingSession)
        await reload()
        selection = session.id

        var failures: [String] = []
        var wasCancelled = false
        let requestSession = processingSession
        await withCancellableTask {
            // Each template is an independent CLI call, so several run at once: waiting time is
            // close to the slowest template instead of the sum of all of them. Finished reports
            // are saved as they arrive but kept in template order.
            var completed: [Int: MeetingReportRecord] = [:]
            await withTaskGroup(of: (Int, Result<MeetingReport, Error>).self) { group in
                var pending = templates.enumerated().makeIterator()
                func enqueueNext() {
                    guard let (index, template) = pending.next() else { return }
                    group.addTask {
                        do {
                            return (index, .success(try await service.analyze(
                                session: requestSession,
                                transcript: transcript,
                                template: template
                            )))
                        } catch {
                            return (index, .failure(error))
                        }
                    }
                }
                for _ in 0 ..< Self.maxConcurrentReports { enqueueNext() }

                for await (index, result) in group {
                    let template = templates[index]
                    switch result {
                    case .success(let report):
                        completed[index] = MeetingReportRecord(
                            templateID: template.id,
                            templateName: template.name,
                            templateInstructions: template.instructions,
                            report: report
                        )
                        var updated = requestSession
                        for key in completed.keys.sorted() { updated.addReport(completed[key]!) }
                        processingSession = updated
                        await self.saveIgnoringErrors(processingSession)
                    case .failure(let error) where error is CancellationError:
                        wasCancelled = true
                        group.cancelAll()
                    case .failure(let error):
                        failures.append("\(template.name): \(error.localizedDescription)")
                    }
                    if !wasCancelled { enqueueNext() }
                }
            }
        }
        processingSession.status = wasCancelled ? .failed : .completed
        if wasCancelled { processingSession.errorMessage = "Generación de reportes cancelada." }
        await saveIgnoringErrors(processingSession)
        activeProcessingSessionID = nil
        phase = .idle
        processingStage = nil
        await reload()
        selection = session.id
        if !wasCancelled, !failures.isEmpty { alertMessage = failures.joined(separator: "\n") }
    }

    func regenerateReport(_ session: MeetingSession, record: MeetingReportRecord, provider: MeetingAnalysisProvider? = nil) async {
        let template = reportTemplates.first { $0.id == record.templateID } ?? ReportTemplate(
            id: record.templateID ?? UUID(),
            name: record.templateName,
            instructions: record.templateInstructions ?? ReportTemplate.general.instructions,
            sections: record.report.sections.map { ReportSectionSpec(key: $0.key, title: $0.title, kind: $0.kind) }
        )
        guard let transcript = session.transcript else { return }
        guard phase == .idle || isFailure else { return }
        var processingSession = session
        processingSession.status = .processing
        activeProcessingSessionID = processingSession.id
        phase = .processing
        processingStage = .generatingReport
        await saveIgnoringErrors(processingSession)
        await reload()
        selection = session.id

        await withCancellableTask { [weak self] in
            guard let self else { return }
            do {
                let report = try await self.analysisService(for: provider ?? self.analysisProvider).analyze(
                    session: processingSession,
                    transcript: transcript,
                    template: template
                )
                processingSession.addReport(MeetingReportRecord(
                    templateID: template.id,
                    templateName: template.name,
                    templateInstructions: template.instructions,
                    report: report
                ))
                processingSession.status = .completed
                processingSession.errorMessage = nil
                try await self.repository.save(processingSession)
                self.activeProcessingSessionID = nil
                self.phase = .idle
            } catch {
                processingSession.status = .completed
                await self.saveIgnoringErrors(processingSession)
                self.activeProcessingSessionID = nil
                self.phase = .idle
                if !(error is CancellationError) {
                    self.alertMessage = error.localizedDescription
                }
            }
        }
        processingStage = nil
        await reload()
        selection = session.id
    }

    func regenerateReport(_ session: MeetingSession) async {
        await generateReports(session, templates: [.general])
    }

    func deleteReport(_ record: MeetingReportRecord, from session: MeetingSession) async {
        var updated = session
        updated.removeReport(id: record.id)
        do {
            try await repository.save(updated)
            await reload()
            selection = session.id
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func importAudio() async {
        guard !isBusy else {
            alertMessage = "Espera a que termine la grabación o el procesamiento actual."
            return
        }

        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "El audio se transcribirá localmente. Después podrás elegir una o varias plantillas para generar reportes."
        panel.prompt = "Importar audio"
        guard panel.runModal() == .OK, let sourceURL = panel.url else { return }

        let hasScopedAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if hasScopedAccess { sourceURL.stopAccessingSecurityScopedResource() }
        }

        var session = MeetingSession(
            projectID: selectedProjectID ?? MeetingProject.defaultID,
            title: sourceURL.deletingPathExtension().lastPathComponent,
            duration: await Self.audioDuration(at: sourceURL),
            status: .processing
        )
        let fileExtension = sourceURL.pathExtension.lowercased()
        let importedName = fileExtension.isEmpty ? "imported-audio" : "imported-audio.\(fileExtension)"
        session.systemAudioFileName = importedName
        activeProcessingSessionID = session.id
        phase = .processing
        processingStage = .transcribing

        do {
            let folder = try await repository.create(session)
            let destinationURL = folder.appendingPathComponent(importedName)
            // Imported recordings can be hundreds of megabytes; copying on the main actor froze the UI.
            try await Task.detached(priority: .userInitiated) {
                try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            }.value
            try await repository.save(session)
            await reload()
            selection = session.id
            await withCancellableTask { [weak self] in await self?.processSession(session, sourceMode: .bothDeduplicated) }
        } catch {
            session.status = .failed
            session.errorMessage = error.localizedDescription
            await saveIgnoringErrors(session)
            activeProcessingSessionID = nil
            processingStage = nil
            phase = .failed(error.localizedDescription)
            await reload()
            selection = session.id
        }
    }

    private func processSession(_ originalSession: MeetingSession, sourceMode: TranscriptSourceMode) async {
        var session = originalSession
        do {
            try await repository.save(session)
            let folder = repository.directory(for: session.id)
            let validations = await Self.validateAudioFiles(
                in: folder,
                fileNames: [session.microphoneFileName, session.systemAudioFileName]
            )
            session.audioValidations = validations
            let availableMicrophoneURL = Self.usableURL(
                named: session.microphoneFileName,
                in: folder,
                validations: validations
            )
            let availableSystemURL = Self.usableURL(
                named: session.systemAudioFileName,
                in: folder,
                validations: validations
            )
            let microphoneURL = sourceMode == .systemOnly ? nil : availableMicrophoneURL
            let systemURL = sourceMode == .microphoneOnly ? nil : availableSystemURL
            guard microphoneURL != nil || systemURL != nil else {
                throw AudioValidationError.noUsableAudio
            }
            try await repository.save(session)
            let result = try await processingPipeline.run(
                microphoneURL: microphoneURL,
                systemAudioURL: systemURL,
                duration: session.duration,
                microphoneStartOffset: session.microphoneStartedAt?.timeIntervalSince(session.startedAt) ?? 0,
                systemAudioStartOffset: session.systemAudioStartedAt?.timeIntervalSince(session.startedAt) ?? 0,
                sourceMode: sourceMode,
                speakerActivity: session.speakerActivity ?? [],
                onStageChange: { [weak self] stage in self?.processingStage = stage }
            )
            session.transcript = result.transcript
            session.diarizationStatus = result.diarizationStatus
            session.diarizationDetail = result.diarizationDetail
            session.detectedSpeakerCount = result.detectedSpeakerCount
            session.status = .completed
            try await repository.save(session)

            if !keepAudioAfterProcessing {
                for url in [microphoneURL, systemURL].compactMap({ $0 }) {
                    try? FileManager.default.removeItem(at: url)
                }
                session.microphoneFileName = nil
                session.systemAudioFileName = nil
                try await repository.save(session)
            }
            currentSession = nil
            activeProcessingSessionID = nil
            phase = .idle
            processingStage = nil
            await reload()
            selection = session.id
            // Once a project has opted into a living context (by creating it once), keep that
            // document current whenever another assigned call finishes processing. New projects
            // do not trigger an AI request until the user explicitly creates their first context.
            let projectID = session.projectID ?? MeetingProject.defaultID
            if projectContextHistory[projectID]?.isEmpty == false,
               let project = projects.first(where: { $0.id == projectID }) {
                await refreshProjectContext(for: project)
            }
        } catch {
            session.status = .failed
            session.errorMessage = message(for: error)
            await saveIgnoringErrors(session)
            currentSession = nil
            activeProcessingSessionID = nil
            processingStage = nil
            phase = .failed(message(for: error))
            await reload()
            selection = session.id
        }
    }

    func delete(_ session: MeetingSession) async {
        do {
            try await repository.delete(id: session.id)
            if selection == session.id { selection = nil }
            await reload()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func rename(_ session: MeetingSession, to title: String) async {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            alertMessage = "El título de la llamada no puede estar vacío."
            return
        }
        guard title != session.title else { return }

        var updatedSession = session
        updatedSession.title = title
        do {
            try await repository.save(updatedSession)
            await reload()
            selection = session.id
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func renameSpeaker(in session: MeetingSession, from oldName: String, to newName: String) async {
        await renameSpeakers(in: session, mapping: [oldName: newName])
    }

    /// Applies every `oldName: newName` pair in `mapping` to the transcript in one mutation and
    /// saves once. `SpeakerManagerSheet` renames several speakers in a single batch; calling
    /// `renameSpeaker` once per pair there used to save after each one from the same stale
    /// `session` snapshot, so every save but the last silently undid the ones before it.
    func renameSpeakers(in session: MeetingSession, mapping: [String: String]) async {
        guard var transcript = session.transcript, !mapping.isEmpty else { return }
        transcript.segments = transcript.segments.map { segment in
            var updated = segment
            if let newName = mapping[segment.speaker] { updated.speaker = newName }
            return updated
        }
        var updatedSession = session
        updatedSession.transcript = transcript
        do {
            try await repository.save(updatedSession)
            await reload()
            selection = session.id
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func editTranscriptSegment(in session: MeetingSession, id: UUID, text: String) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            alertMessage = "El texto del segmento no puede estar vacío."
            return
        }
        await mutateTranscript(in: session) { transcript in
            guard let index = transcript.segments.firstIndex(where: { $0.id == id }) else { return false }
            guard transcript.segments[index].text != text else { return false }
            transcript.segments[index].text = text
            return true
        }
    }

    func canUndoTranscript(in session: MeetingSession) -> Bool {
        !(transcriptUndoHistory[session.id] ?? []).isEmpty
    }

    func canRedoTranscript(in session: MeetingSession) -> Bool {
        !(transcriptRedoHistory[session.id] ?? []).isEmpty
    }

    func undoTranscriptEdit(in session: MeetingSession) async {
        guard var undo = transcriptUndoHistory[session.id], let previous = undo.popLast(),
              let current = sessions.first(where: { $0.id == session.id })?.transcript else { return }
        transcriptUndoHistory[session.id] = undo
        Self.push(current.segments, onto: &transcriptRedoHistory, for: session.id)
        await replaceTranscript(in: session, segments: previous)
    }

    func redoTranscriptEdit(in session: MeetingSession) async {
        guard var redo = transcriptRedoHistory[session.id], let next = redo.popLast(),
              let current = sessions.first(where: { $0.id == session.id })?.transcript else { return }
        transcriptRedoHistory[session.id] = redo
        Self.push(current.segments, onto: &transcriptUndoHistory, for: session.id)
        await replaceTranscript(in: session, segments: next)
    }

    private func mutateTranscript(
        in session: MeetingSession,
        mutation: (inout MeetingTranscript) -> Bool
    ) async {
        guard var updated = sessions.first(where: { $0.id == session.id }),
              var transcript = updated.transcript,
              mutation(&transcript)
        else { return }
        Self.push(updated.transcript?.segments ?? [], onto: &transcriptUndoHistory, for: session.id)
        transcriptRedoHistory[session.id] = []
        updated.transcript = transcript
        await saveTranscript(updated)
    }

    /// Each history entry is a full copy of the transcript (thousands of segments in a long
    /// call), so keep only the most recent steps instead of growing for the whole app session.
    private static let transcriptHistoryLimit = 50

    private static func push(
        _ segments: [TranscriptSegment],
        onto history: inout [UUID: [[TranscriptSegment]]],
        for id: UUID
    ) {
        var steps = history[id] ?? []
        steps.append(segments)
        if steps.count > transcriptHistoryLimit { steps.removeFirst(steps.count - transcriptHistoryLimit) }
        history[id] = steps
    }

    private func replaceTranscript(in session: MeetingSession, segments: [TranscriptSegment]) async {
        guard var updated = sessions.first(where: { $0.id == session.id }), var transcript = updated.transcript else { return }
        transcript.segments = segments
        updated.transcript = transcript
        await saveTranscript(updated)
    }

    private func saveTranscript(_ session: MeetingSession) async {
        do {
            try await repository.save(session)
            await reload()
            selection = session.id
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func openFolder(_ session: MeetingSession) {
        exportService.openFolder(repository.directory(for: session.id))
    }

    func exportReport(_ session: MeetingSession) {
        guard let record = session.reportRecords.last else { return }
        exportReport(record, from: session)
    }

    func exportReport(_ record: MeetingReportRecord, from session: MeetingSession) {
        if let error = exportService.exportReport(record, from: session) { alertMessage = error }
    }

    func exportTranscript(_ session: MeetingSession) {
        if let error = exportService.exportTranscript(session) { alertMessage = error }
    }

    func exportSubtitles(_ session: MeetingSession) {
        if let error = exportService.exportSubtitles(session) { alertMessage = error }
    }

    func printReport(_ session: MeetingSession) {
        guard let record = session.reportRecords.last else { return }
        printReport(record, from: session)
    }

    func printReport(_ record: MeetingReportRecord, from session: MeetingSession) {
        exportService.printReport(record, from: session)
    }

    func copyReport(_ session: MeetingSession) {
        guard let record = session.reportRecords.last else { return }
        copyReport(record, from: session)
    }

    func copyReport(_ record: MeetingReportRecord, from session: MeetingSession) {
        exportService.copyReport(record, from: session)
    }

    func copyTranscript(_ session: MeetingSession) {
        exportService.copyTranscript(session)
    }

    func copyTranscriptSegment(_ segment: TranscriptSegment) {
        exportService.copyTranscriptSegment(segment)
    }

    func copyErrorMessage(for session: MeetingSession) {
        let message = session.errorMessage ?? "No se pudo completar el procesamiento de esta reunión."
        exportService.copyText("Quipu – detalle de error\nReunión: \(session.title)\nEstado: \(session.status.label)\n\n\(message)")
    }

    func saveReportTemplate(_ template: ReportTemplate) {
        var value = template
        value.name = value.name.trimmingCharacters(in: .whitespacesAndNewlines)
        value.instructions = value.instructions.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.name.isEmpty, !value.instructions.isEmpty else { return }
        if let index = reportTemplates.firstIndex(where: { $0.id == value.id }) {
            guard !reportTemplates[index].isBuiltIn else { return }
            reportTemplates[index] = value
        } else {
            reportTemplates.append(value)
        }
        templateStore.persist(reportTemplates)
    }

    func deleteReportTemplate(_ template: ReportTemplate) {
        guard !template.isBuiltIn else { return }
        reportTemplates.removeAll { $0.id == template.id }
        templateStore.persist(reportTemplates)
    }

    private static func audioDuration(at url: URL) async -> TimeInterval {
        let asset = AVURLAsset(url: url)
        guard let duration = try? await asset.load(.duration), duration.isNumeric else { return 0 }
        return max(0, duration.seconds)
    }

    private enum AudioValidationError: LocalizedError {
        case noUsableAudio

        var errorDescription: String? {
            "No se encontró ninguna pista de audio válida. Revisa los archivos de la sesión antes de reintentar."
        }
    }

    private static func usableURL(
        named fileName: String?,
        in folder: URL,
        validations: [AudioFileValidation]
    ) -> URL? {
        guard let fileName,
              validations.first(where: { $0.fileName == fileName })?.status.isUsable == true
        else { return nil }
        return folder.appendingPathComponent(fileName)
    }

    private static func existingAudioURL(named fileName: String?, in folder: URL) -> URL? {
        guard let fileName else { return nil }
        let url = folder.appendingPathComponent(fileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    private static func validateAudioFiles(in folder: URL, fileNames: [String?]) async -> [AudioFileValidation] {
        var results: [AudioFileValidation] = []
        for fileName in fileNames.compactMap({ $0 }) {
            let url = folder.appendingPathComponent(fileName)
            guard FileManager.default.fileExists(atPath: url.path) else {
                results.append(AudioFileValidation(fileName: fileName, status: .missing, duration: nil, byteCount: nil))
                continue
            }
            let byteCount = ((try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? NSNumber)?.int64Value
            guard (byteCount ?? 0) > 0 else {
                results.append(AudioFileValidation(fileName: fileName, status: .empty, duration: nil, byteCount: byteCount))
                continue
            }
            let duration = await audioDuration(at: url)
            let status: AudioFileValidationStatus = duration > 0 ? .valid : .unreadable
            results.append(AudioFileValidation(fileName: fileName, status: status, duration: duration > 0 ? duration : nil, byteCount: byteCount))
        }
        return results
    }

    private func analysisService(for provider: MeetingAnalysisProvider) -> any MeetingAnalysisService {
        if let analysisOverride { return analysisOverride }
        switch provider {
        case .codex:
            return CodexCLIMeetingAnalysisService()
        case .claude:
            return ClaudeCLIMeetingAnalysisService()
        case .bob:
            return BobShellMeetingAnalysisService()
        }
    }

    /// Persists `session`, logging (instead of silently swallowing) any failure. Used at call
    /// sites where a save failure shouldn't block the recording/processing flow but previously
    /// went through `try?` with no trace at all — leaving the user with no way to know their
    /// session's on-disk state had fallen out of sync with what the UI showed.
    private func saveIgnoringErrors(_ session: MeetingSession) async {
        do {
            try await repository.save(session)
        } catch {
            Self.logger.error("No se pudo guardar la sesión \(session.id.uuidString, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    /// A process cannot reliably finalize its audio containers after an app crash or a forced
    /// quit. On the next launch, turn those stale in-progress states into an actionable state
    /// instead of leaving a meeting permanently labelled as recording/processing. Sessions with
    /// a transcript keep it; sessions with recoverable audio can be transcribed again.
    private func recoverInterruptedSessions(in storedSessions: [MeetingSession]) async throws -> [MeetingSession] {
        var recovered = storedSessions
        let abandonedFolders = storedSessions
            .filter { $0.id != currentSession?.id && $0.id != activeProcessingSessionID }
            .map { repository.directory(for: $0.id) }
        await Task.detached(priority: .utility) {
            Self.removeProcessingLeftovers(in: abandonedFolders)
        }.value
        let legacyRecoveredTranscriptMessage = "El procesamiento se interrumpió después de guardar la transcripción. Puedes generar o volver a generar reportes."

        for index in recovered.indices {
            var session = recovered[index]
            // `reload()` is also used to refresh the sidebar while a recording is active.
            // That live in-memory session is not abandoned, so it must never be recovered.
            guard session.id != currentSession?.id,
                  session.id != activeProcessingSessionID else { continue }
            let folder = repository.directory(for: session.id)
            let hasAudio = [session.microphoneFileName, session.systemAudioFileName]
                .compactMap { $0 }
                .contains { FileManager.default.fileExists(atPath: folder.appendingPathComponent($0).path) }

            switch session.status {
            case .recording:
                if hasAudio {
                    session.status = .readyToProcess
                    session.errorMessage = "La grabación se interrumpió antes de cerrarse. Revisa el audio y vuelve a procesarla."
                } else {
                    session.status = .failed
                    session.errorMessage = "La grabación se interrumpió y no se encontró un archivo de audio recuperable."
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
                    session.errorMessage = "El procesamiento se interrumpió. El audio quedó guardado y puedes reintentarlo."
                } else {
                    session.status = .failed
                    session.errorMessage = "El procesamiento se interrumpió y no se encontró audio ni transcripción para recuperar."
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
    nonisolated static func removeProcessingLeftovers(in folders: [URL], fileManager: FileManager = .default) {
        for folder in folders {
            let names = (try? fileManager.contentsOfDirectory(atPath: folder.path)) ?? []
            for name in names where isProcessingLeftover(name) {
                try? fileManager.removeItem(at: folder.appendingPathComponent(name))
            }
        }
    }

    nonisolated private static func isProcessingLeftover(_ name: String) -> Bool {
        let whisper = name.hasPrefix("whisper-") &&
            (name.hasSuffix("-input.wav") || name.hasSuffix("-output.json") || name.hasSuffix(".log"))
        let diarize = ["diarize-input.wav", "diarize-output.json", "diarize.log"].contains(name)
        let merge = name.hasPrefix("merge-") && name.hasSuffix(".wav")
        return whisper || diarize || merge
    }

    func resetError() {
        if isFailure { phase = .idle }
    }

    private var isFailure: Bool {
        if case .failed = phase { true } else { false }
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshRecordingIndicators()
            }
        }
        timer?.tolerance = 0.02
    }

    func refreshRecordingIndicators(now: Date = .now) {
        guard phase == .recording, let session = currentSession else { return }
        let snapshot = audioLevelMonitor.snapshot()
        var levels = snapshot.levels
        if captureStatus.microphone == .recording {
            if let date = snapshot.microphoneLastAudibleAt { microphoneLastAudibleAt = date }
        } else {
            levels.microphone = 0
        }
        if captureStatus.systemAudio == .recording {
            if let date = snapshot.systemAudioLastAudibleAt { systemAudioLastAudibleAt = date }
        } else {
            levels.systemAudio = 0
        }
        audioLevels.update(levels)
        // The clock displays whole seconds; meter ticks must not invalidate its toolbar.
        let seconds = max(0, floor(now.timeIntervalSince(session.startedAt)))
        if elapsedTimer.value != seconds { elapsedTimer.value = seconds }
        updateCaptureSilenceWarning(now: now)
    }

    /// Silence is preserved in the recording; this only warns after sustained absence of
    /// audible signal so the user can verify the selected capture source before stopping.
    private func updateCaptureSilenceWarning(now: Date) {
        var silentSources: [String] = []
        if captureStatus.microphone == .recording,
           let lastAudible = microphoneLastAudibleAt,
           now.timeIntervalSince(lastAudible) >= Self.silenceAlertThreshold {
            silentSources.append("micrófono")
        }
        if captureStatus.systemAudio == .recording,
           let lastAudible = systemAudioLastAudibleAt,
           now.timeIntervalSince(lastAudible) >= Self.silenceAlertThreshold {
            silentSources.append("audio del sistema")
        }
        let warning = silentSources.isEmpty
            ? nil
            : "No se detecta señal audible en \(silentSources.joined(separator: " y ")) desde hace más de un minuto."
        if captureSilenceWarning != warning { captureSilenceWarning = warning }
    }

    private static func mergingNames(_ lhs: [String], _ rhs: [String]) -> [String] {
        var keys: Set<String> = []
        return (lhs + rhs).filter { name in
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return false }
            let key = trimmed.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            return keys.insert(key).inserted
        }
    }
}
