import AppKit
import AVFoundation
import Combine
import CoreGraphics
import Foundation
import os
import UniformTypeIdentifiers

enum ProcessingStage: Equatable {
    case preparingSources
    case finalizingLiveTranscript
    case transcribing
    case identifyingSpeakers
    case generatingReport

    var label: String {
        switch self {
        case .preparingSources: String(localized: "Preparando fuentes de audio…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .finalizingLiveTranscript: String(localized: "Cerrando la transcripción en vivo…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .transcribing: String(localized: "Transcribiendo audio…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .identifyingSpeakers: String(localized: "Identificando hablantes…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .generatingReport: String(localized: "Generando reporte…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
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
    @Published var keepAudioAfterProcessing: Bool {
        didSet { preferences.set(keepAudioAfterProcessing, forKey: "keepAudioAfterProcessing") }
    }

    var defaultRecordingOptions: RecordingOptions {
        RecordingOptions(
            transcriptionProvider: transcriptionProvider,
            liveTranscriptionProvider: liveTranscriptionProvider,
            liveTranscriptFinalization: liveTranscriptFinalization,
            transcriptionLanguage: transcriptionLanguage,
            keepAudioAfterProcessing: keepAudioAfterProcessing
        )
    }
    @Published var analysisProvider: MeetingAnalysisProvider {
        didSet { preferences.set(analysisProvider.rawValue, forKey: "analysisProvider") }
    }
    @Published var customCLIConfiguration: CustomCLIConfiguration {
        didSet {
            if let data = try? JSONEncoder().encode(customCLIConfiguration) {
                preferences.set(data, forKey: CustomCLIConfiguration.defaultsKey)
            }
        }
    }
    /// Transcribes recorded files after the meeting (and live transcripts that came out incomplete).
    @Published var transcriptionProvider: TranscriptionProvider {
        didSet { preferences.set(transcriptionProvider.rawValue, forKey: "transcriptionProvider") }
    }
    /// `nil` turns live transcription off.
    @Published var liveTranscriptionProvider: TranscriptionProvider? {
        didSet { preferences.set(liveTranscriptionProvider?.rawValue ?? "", forKey: "liveTranscriptionProvider") }
    }
    @Published var liveTranscriptFinalization: LiveTranscriptFinalization {
        didSet { preferences.set(liveTranscriptFinalization.rawValue, forKey: "liveTranscriptFinalization") }
    }
    @Published var transcriptionLanguage: TranscriptionLanguage {
        didSet { preferences.set(transcriptionLanguage.rawValue, forKey: "transcriptionLanguage") }
    }
    @Published private(set) var reportTemplates: [ReportTemplate]
    @Published private(set) var projectContextHistory: [UUID: [ProjectContextDocument]]
    @Published private(set) var runtimeStatus = LocalRuntimeStatus.checking

    let elapsedTimer = RecordingElapsedTimer()
    let audioLevels = RecordingAudioLevels()
    let liveTranscript: LiveTranscriptFeed
    private let liveCoordinator: LiveTranscriptionCoordinator
    private let audioLevelMonitor = AudioLevelMonitor()
    var elapsed: TimeInterval { elapsedTimer.value }

    private let repository: any MeetingRepository
    private let library: SessionLibraryCoordinator
    private let microphone: any AudioCaptureService
    private let systemAudio: any AudioCaptureService
    private let transcriptionOverride: (any TranscriptionService)?
    private let liveTranscriptionOverride: (any LiveTranscriptionService)?
    private let diarization: any SpeakerDiarizationService
    /// Off by default, like `importsFromICloud`, so tests and previews never stream audio to a
    /// provider because of the user's saved settings.
    private let allowsLiveTranscription: Bool
    private let audioMergeService = AudioMergeService()
    private let audioInspector = SessionAudioInspector()
    private let analysisOverride: (any MeetingAnalysisService)?
    private let exportService = ReportExportService()
    private let templateStore: ReportTemplateStore
    private let preferences: UserDefaults
    private let projectStore: ProjectStore
    private let projectContextStore: ProjectContextStore
    private var currentSession: MeetingSession?
    /// The session currently owned by an in-app processing task. `reload()` also performs
    /// crash recovery, so it must not mistake this persisted `.processing` state for a
    /// process abandoned by a previous app launch.
    private var activeProcessingSessionID: UUID?
    private var timer: Timer?
    private var activeTask: Task<Void, Never>?
    private let transcriptEditor: TranscriptEditingCoordinator
    /// Interrupted sessions can only come from a previous launch, so recovery (which checks the
    /// audio files of every session and may rewrite them) runs once instead of on every reload.
    private var hasRecoveredInterruptedSessions = false
    /// Off by default so tests and previews never pull the user's real iPhone recordings.
    private let importsFromICloud: Bool
    private let checksRuntimeOnLaunch: Bool
    private let iCloudInboxWatcher = ICloudInboxWatcher()
    private var iCloudImportTask: Task<Void, Never>?
    private var iCloudImportIsStale = false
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
        transcription: (any TranscriptionService)? = nil,
        liveTranscription: (any LiveTranscriptionService)? = nil,
        diarization: any SpeakerDiarizationService = LocalPyannoteDiarizationService(),
        analysis: (any MeetingAnalysisService)? = nil,
        projectStore: ProjectStore = ProjectStore(),
        projectContextStore: ProjectContextStore = ProjectContextStore(),
        importsFromICloud: Bool = false,
        allowsLiveTranscription: Bool = false,
        checksRuntimeOnLaunch: Bool = true,
        preferences: UserDefaults = .standard
    ) {
        self.preferences = preferences
        self.templateStore = ReportTemplateStore(defaults: preferences)
        self.customCLIConfiguration = CustomCLIConfiguration.load(defaults: preferences)
        self.importsFromICloud = importsFromICloud
        self.checksRuntimeOnLaunch = checksRuntimeOnLaunch
        self.allowsLiveTranscription = allowsLiveTranscription
        let defaults = preferences
        self.keepAudioAfterProcessing = defaults.object(forKey: "keepAudioAfterProcessing") as? Bool ?? true
        let savedAnalysisProvider = MeetingAnalysisProvider(
            rawValue: defaults.string(forKey: "analysisProvider") ?? "codex"
        )
        self.analysisProvider = savedAnalysisProvider.flatMap { MeetingAnalysisProvider.allCases.contains($0) ? $0 : nil } ?? .codex
        let savedTranscriptionProvider = TranscriptionProvider(
            rawValue: defaults.string(forKey: "transcriptionProvider") ?? ""
        )
        self.transcriptionProvider = savedTranscriptionProvider.flatMap { $0.supportsBatch ? $0 : nil } ?? .whisperLocal
        self.liveTranscriptionProvider = TranscriptionProvider(
            rawValue: defaults.string(forKey: "liveTranscriptionProvider") ?? ""
        ).flatMap { $0.supportsLive ? $0 : nil }
        self.liveTranscriptFinalization = LiveTranscriptFinalization(
            rawValue: defaults.string(forKey: "liveTranscriptFinalization") ?? ""
        ) ?? .useLive
        self.transcriptionLanguage = TranscriptionLanguage(
            rawValue: defaults.string(forKey: "transcriptionLanguage") ?? "en"
        ) ?? .english
        self.reportTemplates = ReportTemplateStore(defaults: preferences).load()
        self.projectStore = projectStore
        self.projectContextStore = projectContextStore
        self.projects = projectStore.load()
        self.projectContextHistory = projectContextStore.load()
        self.selectedProjectID = nil
        self.repository = repository
        self.library = SessionLibraryCoordinator(repository: repository)
        self.transcriptEditor = TranscriptEditingCoordinator(repository: repository)
        self.microphone = microphone
        self.systemAudio = systemAudio
        let feed = LiveTranscriptFeed()
        self.liveTranscript = feed
        self.liveCoordinator = LiveTranscriptionCoordinator(feed: feed, microphone: microphone, systemAudio: systemAudio)
        self.transcriptionOverride = transcription
        self.liveTranscriptionOverride = liveTranscription
        self.diarization = diarization
        self.analysisOverride = analysis

        liveCoordinator.onFailure = { [weak self] message in
            guard let self, self.phase == .recording else { return }
            self.alertMessage = String(localized: "La transcripción en vivo se detuvo: \(message) La grabación continúa y se transcribirá al terminar.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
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
            alertMessage = String(localized: "El micrófono dejó de guardarse: \(message)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .systemAudio:
            captureStatus.systemAudio = .failed
            alertMessage = String(localized: "El audio del sistema dejó de guardarse: \(message)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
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
        do {
            guard let result = try ProjectCoordinator(store: projectStore).create(name: name, clientName: clientName, projects: projects) else { return }
            projects = result.projects
            selectedProjectID = result.selectedID
        } catch { alertMessage = error.localizedDescription }
    }

    func updateProject(_ project: MeetingProject, name: String, clientName: String?) {
        do {
            if let updated = try ProjectCoordinator(store: projectStore).update(project, name: name, clientName: clientName, projects: projects) {
                projects = updated
            }
        } catch { alertMessage = error.localizedDescription }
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
        do {
            if let updated = try ProjectCoordinator(store: projectStore).updateSections(sections, for: project, projects: projects) {
                projects = updated
            }
        } catch { alertMessage = error.localizedDescription }
    }

    /// Rebuilds the project's living context from its original call transcripts. Existing
    /// context is deliberately not supplied as a source: the generated document stays
    /// auditable and cannot amplify an earlier inference on every refresh.
    func refreshProjectContext(for project: MeetingProject, provider: MeetingAnalysisProvider? = nil) async {
        guard phase == .idle || isFailure else { return }
        let coordinator = ProjectContextCoordinator(store: projectContextStore)
        let request: ProjectContextCoordinator.Request
        do {
            request = try coordinator.prepare(project: project, sessions: sessions)
        } catch {
            alertMessage = error.localizedDescription
            return
        }
        phase = .processing
        processingStage = .generatingReport
        await withCancellableTask { [weak self] in
            guard let self else { return }
            do {
                self.projectContextHistory = try await coordinator.generate(
                    request, history: self.projectContextHistory,
                    service: self.analysisService(for: provider ?? self.analysisProvider)
                )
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

    func move(_ session: MeetingSession, to project: MeetingProject) async {
        do {
            if try await library.move(session, to: project) { await reload(); selection = session.id }
        } catch { alertMessage = error.localizedDescription }
    }

    var isRecording: Bool { phase == .recording }

    /// The meeting being recorded right now, whose detail view shows the live transcript.
    var recordingSessionID: UUID? { phase == .recording ? currentSession?.id : nil }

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
        error is CancellationError ? String(localized: "Cancelado por el usuario.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : error.localizedDescription
    }

    func launch() async {
        async let sessions: Void = reload()
        async let runtime: Void = checksRuntimeOnLaunch ? refreshRuntimeStatus() : ()
        _ = await (sessions, runtime)
        if importsFromICloud {
            iCloudInboxWatcher.start { [weak self] in self?.importFromICloud() }
            importFromICloud()
        }
    }

    /// Brings in recordings made on the iPhone. They arrive as "Lista para procesar", exactly
    /// like a recording stopped on this Mac. Changes that land while an import is running are
    /// picked up by one more pass instead of overlapping it.
    private func importFromICloud() {
        guard iCloudImportTask == nil else {
            iCloudImportIsStale = true
            return
        }
        let repository = repository
        iCloudImportTask = Task { [weak self] in
            let imported = await Task.detached(priority: .utility) { () -> [MeetingSession] in
                guard let inbox = ICloudInbox.locate() else { return [] }
                return await ICloudInboxImporter(inbox: inbox, repository: repository).importReady()
            }.value
            guard let self else { return }
            if !imported.isEmpty { await self.reload() }
            self.iCloudImportTask = nil
            if self.iCloudImportIsStale {
                self.iCloudImportIsStale = false
                self.importFromICloud()
            }
        }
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
                let excluded = Set([currentSession?.id, activeProcessingSessionID].compactMap { $0 })
                sessions = try await SessionRecoveryCoordinator(repository: repository).recover(storedSessions, excluding: excluded)
                hasRecoveredInterruptedSessions = true
            }
            if selection == nil { selection = sessions.first?.id }
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func startRecording(
        title: String,
        participants: [String],
        projectID: UUID? = nil,
        options: RecordingOptions? = nil
    ) async {
        guard phase == .idle || isFailure else { return }
        let recordingOptions = options ?? defaultRecordingOptions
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
            let message = String(localized: "Quipu necesita al menos una fuente de audio disponible.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            processingStage = nil
            phase = .failed(message)
            alertMessage = message
            return
        }

        var session = MeetingSession(
            projectID: projectID ?? selectedProjectID ?? MeetingProject.defaultID,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? String(localized: "Reunión \(Date.now.appFormatted(date: .abbreviated, time: .shortened))", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : title,
            participants: participants,
            recordingOptions: recordingOptions,
            speakerActivity: []
        )

        let liveService = makeLiveTranscriptionService(options: recordingOptions)
        liveCoordinator.begin(liveService)
        let echo = EchoReference()

        do {
            let folder = try await repository.create(session)
            var startedSources = 0
            let captureCoordinator = RecordingCaptureCoordinator(repository: repository)

            if microphoneAllowed {
                do {
                    liveCoordinator.attach(liveService, to: .microphone, speaker: TranscriptSpeaker.microphone, echo: echo)
                    try await captureCoordinator.start(microphone, source: .microphone, folder: folder, session: &session)
                    captureStatus.microphone = .recording
                    microphoneLastAudibleAt = .now
                    startedSources += 1
                } catch {
                    liveCoordinator.detach(.microphone)
                    captureStatus.microphone = .failed
                    if error is RecordingCaptureCoordinator.PersistenceFailure { throw error }
                    alertMessage = error.localizedDescription
                }
            }

            if systemAllowed {
                do {
                    liveCoordinator.attach(liveService, to: .systemAudio, speaker: TranscriptSpeaker.generic(1), echo: echo)
                    try await captureCoordinator.start(systemAudio, source: .systemAudio, folder: folder, session: &session)
                    captureStatus.systemAudio = .recording
                    systemAudioLastAudibleAt = .now
                    startedSources += 1
                } catch {
                    liveCoordinator.detach(.systemAudio)
                    captureStatus.systemAudio = .failed
                    if error is RecordingCaptureCoordinator.PersistenceFailure { throw error }
                    alertMessage = error.localizedDescription
                }
            }

            guard startedSources > 0 else {
                liveCoordinator.cancel()
                session.status = .failed
                session.errorMessage = String(localized: "No fue posible iniciar ninguna fuente de audio.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                try await repository.save(session)
                phase = .failed(session.errorMessage!)
                processingStage = nil
                alertMessage = session.errorMessage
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
            liveCoordinator.cancel()
            async let micStop: Void = microphone.stopRecording()
            async let systemStop: Void = systemAudio.stopRecording()
            _ = await (micStop, systemStop)
            microphone.bufferHandler = nil
            systemAudio.bufferHandler = nil
            if captureStatus.microphone == .recording { captureStatus.microphone = .failed }
            if captureStatus.systemAudio == .recording { captureStatus.systemAudio = .failed }
            session.status = .failed
            session.errorMessage = error.localizedDescription
            await saveIgnoringErrors(session)
            currentSession = nil
            processingStage = nil
            phase = .failed(error.localizedDescription)
            alertMessage = error.localizedDescription
            await reload()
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
        microphone.bufferHandler = nil
        systemAudio.bufferHandler = nil
        var liveResult: (transcript: MeetingTranscript, isComplete: Bool, failure: String?)?
        if liveCoordinator.hasSessions {
            phase = .processing
            processingStage = .finalizingLiveTranscript
            liveResult = await liveCoordinator.finish()
        }
        captureStatus = AudioCaptureStatus()
        audioLevelMonitor.reset()
        audioLevels.update(AudioLevels())
        captureSilenceWarning = nil
        microphoneLastAudibleAt = nil
        systemAudioLastAudibleAt = nil
        session.status = .readyToProcess
        session.audioValidations = await audioInspector.validate(
            in: repository.directory(for: session.id),
            fileNames: [session.microphoneFileName, session.systemAudioFileName]
        )
        currentSession = nil
        await saveIgnoringErrors(session)

        guard let liveResult else {
            phase = .idle
            processingStage = nil
            await reload()
            selection = session.id
            return
        }
        // With live transcription on, the user expects a transcript as soon as they stop: use
        // the streamed one, or transcribe the files right away when it has gaps or the user
        // prefers the batch provider's quality.
        let folder = repository.directory(for: session.id)
        if !liveResult.transcript.segments.isEmpty, let data = try? JSONEncoder().encode(liveResult.transcript) {
            try? data.write(to: folder.appendingPathComponent(Self.liveTranscriptFileName), options: .atomic)
        }
        let options = session.recordingOptions ?? defaultRecordingOptions
        let usesLive = options.liveTranscriptFinalization == .useLive && liveResult.isComplete &&
            !liveResult.transcript.segments.isEmpty
        if !liveResult.isComplete {
            alertMessage = String(localized: "La transcripción en vivo quedó incompleta", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) +
                (liveResult.failure.map { " (\($0))" } ?? "") +
                String(localized: ". Quipu transcribirá la grabación con \(options.transcriptionProvider.batchModelName).", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
        var processingSession = session
        processingSession.status = .processing
        activeProcessingSessionID = processingSession.id
        processingStage = usesLive ? .identifyingSpeakers : .transcribing
        await saveIgnoringErrors(processingSession)
        await reload()
        selection = session.id
        let pretranscribed = usesLive ? liveResult.transcript : nil
        await withCancellableTask { [weak self] in
            await self?.processSession(processingSession, sourceMode: .bothDeduplicated, pretranscribed: pretranscribed)
        }
    }

    /// Kept next to the audio so a live transcript survives a failed or cancelled processing.
    static let liveTranscriptFileName = "live-transcript.json"

    private func makeLiveTranscriptionService(options: RecordingOptions) -> (any LiveTranscriptionService)? {
        guard let provider = options.liveTranscriptionProvider, provider.supportsLive else { return nil }
        if let liveTranscriptionOverride { return liveTranscriptionOverride }
        guard allowsLiveTranscription else { return nil }
        do {
            return try ProviderCatalog.transcriptionAdapter(for: provider).liveService(language: options.transcriptionLanguage)
        } catch {
            alertMessage = error.localizedDescription + " " +
                String(localized: "La reunión se graba igual y podrás transcribirla al terminar.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            return nil
        }
    }

    func askLiveQuestion(_ text: String) {
        guard phase == .recording, let session = currentSession else { return }
        liveCoordinator.ask(text, session: session, elapsed: elapsed,
                            projectContext: projectContext(for: project(for: session)),
                            service: analysisService(for: analysisProvider))
    }

    func copyText(_ text: String) {
        exportService.copyText(text)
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
            alertMessage = String(localized: "Esta sesión ya no conserva archivos de audio para volver a transcribir.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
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
        let coordinator = MeetingMergeCoordinator(repository: repository, inspector: audioInspector, mergeService: audioMergeService)
        guard let request = coordinator.prepare(first, second, selectedProjectID: selectedProjectID) else {
            alertMessage = String(localized: "Las grabaciones seleccionadas ya no conservan audio utilizable.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            return
        }
        phase = .preparing
        processingStage = .preparingSources
        do {
            let merged = try await coordinator.merge(request)
            phase = .idle
            processingStage = nil
            await reload()
            selection = merged.id
        } catch {
            processingStage = nil
            phase = .failed(error.localizedDescription)
            alertMessage = error.localizedDescription
        }
    }

    func generateReports(_ session: MeetingSession, templates: [ReportTemplate], provider: MeetingAnalysisProvider? = nil) async {
        guard phase == .idle || isFailure else { return }
        guard let transcript = session.transcript else {
            alertMessage = String(localized: "Esta sesión todavía no tiene una transcripción para generar el reporte.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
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

        var outcome = ReportGenerationCoordinator.Outcome()
        let requestSession = processingSession
        await withCancellableTask {
            let coordinator = ReportGenerationCoordinator(service: service, concurrencyLimit: Self.maxConcurrentReports)
            outcome = await coordinator.run(session: requestSession, transcript: transcript, templates: templates) { reports in
                var updated = requestSession
                for report in reports { updated.addReport(report) }
                processingSession = updated
                await self.saveIgnoringErrors(processingSession)
            }
        }
        let wasCancelled = outcome.wasCancelled
        let failures = outcome.failures.map { failure in
            String(localized: "\(failure.templateName): \(failure.message)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
        processingSession.status = wasCancelled ? .failed : .completed
        if wasCancelled { processingSession.errorMessage = String(localized: "Generación de reportes cancelada.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) }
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
        do {
            try await library.deleteReport(record, from: session)
            await reload()
            selection = session.id
        } catch { alertMessage = error.localizedDescription }
    }

    func importAudio() async {
        guard !isBusy else {
            alertMessage = String(localized: "Espera a que termine la grabación o el procesamiento actual.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            return
        }

        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = (transcriptionProvider.isCloud
            ? String(localized: "El audio se enviará a \(transcriptionProvider.vendorName) para transcribirlo.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            : String(localized: "El audio se transcribirá localmente.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) +
            String(localized: " Después podrás elegir una o varias plantillas para generar reportes.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        panel.prompt = String(localized: "Importar audio", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        guard panel.runModal() == .OK, let sourceURL = panel.url else { return }

        let hasScopedAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if hasScopedAccess { sourceURL.stopAccessingSecurityScopedResource() }
        }

        var session = MeetingSession(
            projectID: selectedProjectID ?? MeetingProject.defaultID,
            title: sourceURL.deletingPathExtension().lastPathComponent,
            duration: await audioInspector.duration(at: sourceURL),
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

    private func processSession(
        _ originalSession: MeetingSession,
        sourceMode: TranscriptSourceMode,
        pretranscribed: MeetingTranscript? = nil
    ) async {
        var session = originalSession
        do {
            let coordinator = SessionProcessingCoordinator(
                repository: repository,
                transcription: transcriptionService(options: session.recordingOptions),
                diarization: diarization,
                audioInspector: audioInspector
            )
            let failures = try await coordinator.run(
                session: &session,
                sourceMode: sourceMode,
                pretranscribed: pretranscribed,
                keepAudioByDefault: keepAudioAfterProcessing,
                onStageChange: { [weak self] stage in self?.processingStage = stage }
            )
            if !failures.isEmpty {
                alertMessage = String(localized: "No se pudo eliminar todo el audio original. Los archivos restantes siguen disponibles en la reunión: \(failures.joined(separator: ", ")).", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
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
            try await library.delete(session)
            transcriptEditor.remove(session.id)
            if selection == session.id { selection = nil }
            await reload()
        } catch { alertMessage = error.localizedDescription }
    }

    func rename(_ session: MeetingSession, to title: String) async {
        do {
            if try await library.rename(session, to: title) { await reload(); selection = session.id }
        } catch { alertMessage = error.localizedDescription }
    }

    func renameSpeaker(in session: MeetingSession, from oldName: String, to newName: String) async {
        await renameSpeakers(in: session, mapping: [oldName: newName])
    }

    func renameSpeakers(in session: MeetingSession, mapping: [String: String]) async {
        do {
            if try await library.renameSpeakers(session, mapping: mapping) { await reload(); selection = session.id }
        } catch { alertMessage = error.localizedDescription }
    }

    func editTranscriptSegment(in session: MeetingSession, id: UUID, text: String) async {
        guard let current = sessions.first(where: { $0.id == session.id }) else { return }
        do {
            if try await transcriptEditor.edit(session: current, segmentID: id, text: text) {
                await reload()
                selection = session.id
            }
        } catch { alertMessage = error.localizedDescription }
    }

    func canUndoTranscript(in session: MeetingSession) -> Bool { transcriptEditor.canUndo(session.id) }
    func canRedoTranscript(in session: MeetingSession) -> Bool { transcriptEditor.canRedo(session.id) }

    func undoTranscriptEdit(in session: MeetingSession) async {
        guard let current = sessions.first(where: { $0.id == session.id }) else { return }
        do {
            if try await transcriptEditor.undo(session: current) { await reload(); selection = session.id }
        } catch { alertMessage = error.localizedDescription }
    }

    func redoTranscriptEdit(in session: MeetingSession) async {
        guard let current = sessions.first(where: { $0.id == session.id }) else { return }
        do {
            if try await transcriptEditor.redo(session: current) { await reload(); selection = session.id }
        } catch { alertMessage = error.localizedDescription }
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
        let message = session.errorMessage ?? String(localized: "No se pudo completar el procesamiento de esta reunión.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        exportService.copyText(String(localized: "Quipu – detalle de error\nReunión: \(session.title)\nEstado: \(session.status.label)\n\n\(message)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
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

    func transcriptionIsReady(for provider: TranscriptionProvider) -> Bool {
        ProviderCatalog.transcriptionAdapter(for: provider).isBatchReady(runtimeStatus)
    }

    func liveTranscriptionIsReady(for provider: TranscriptionProvider) -> Bool {
        ProviderCatalog.transcriptionAdapter(for: provider).isLiveReady(runtimeStatus)
    }

    private func transcriptionService(options: RecordingOptions?) -> any TranscriptionService {
        if let transcriptionOverride { return transcriptionOverride }
        let options = options ?? defaultRecordingOptions
        return ProviderCatalog.transcriptionAdapter(for: options.transcriptionProvider).batchService(language: options.transcriptionLanguage)
    }

    private func analysisService(for provider: MeetingAnalysisProvider) -> any MeetingAnalysisService {
        if let analysisOverride { return analysisOverride }
        return ProviderCatalog.analysisAdapter(for: provider).service(configuration: customCLIConfiguration)
    }

    /// Used where recording or cleanup must continue after a save failure. Surface the error
    /// as well as logging it so the user knows the on-disk state may not match the UI.
    private func saveIgnoringErrors(_ session: MeetingSession) async {
        do {
            try await repository.save(session)
        } catch {
            Self.logger.error("No se pudo guardar la sesión \(session.id.uuidString, privacy: .public): \(error.localizedDescription, privacy: .public)")
            alertMessage = error.localizedDescription
        }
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
            silentSources.append(String(localized: "micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        if captureStatus.systemAudio == .recording,
           let lastAudible = systemAudioLastAudibleAt,
           now.timeIntervalSince(lastAudible) >= Self.silenceAlertThreshold {
            silentSources.append(String(localized: "audio del sistema", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        let warning = silentSources.isEmpty
            ? nil
            : String(localized: "No se detecta señal audible en \(silentSources.joined(separator: String(localized: " y ", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))) desde hace más de un minuto.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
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
