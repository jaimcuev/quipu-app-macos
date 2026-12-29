import AppKit
import CloudKit
import AVFoundation
import Combine
import CoreGraphics
import Foundation
import Security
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
    @Published private(set) var organizations: [MeetingOrganization]
    @Published private(set) var organizationDirectories: [UUID: OrganizationDirectory]
    @Published private(set) var cloudOrganizations: [CloudOrganizationState] = []
    @Published private(set) var cloudBusy: Set<UUID> = []
    private var cloudSyncQueue = CloudOrganizationSyncQueue()
    @Published var cloudShare: CloudSharePresentation?
    @Published var cloudConflict: CloudConflictPresentation?
    @Published var cloudJoin: CloudJoinPresentation?
    /// A successful invitation should reveal the resulting organization, whose ID may have changed.
    @Published var organizationToReveal: UUID?
    @Published private(set) var cloudSyncIssues: [UUID: String] = [:]
    @Published private(set) var cloudLegacyOrganizations: Set<UUID> = []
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
    @Published var termDictionary: TermDictionary {
        didSet { try? termDictionaryStore.persist(termDictionary) }
    }
    @Published var playsRecordingStartTone: Bool {
        didSet { preferences.set(playsRecordingStartTone, forKey: "playsRecordingStartTone") }
    }
    @Published var mcpServerEnabled: Bool {
        didSet { preferences.set(mcpServerEnabled, forKey: "mcpServerEnabled") }
    }
    @Published var projectQuestionAnswer: String?
    @Published var isAskingProjectQuestion = false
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
    private let organizationStore: OrganizationStore
    private let organizationDirectoryStore: OrganizationDirectoryStore
    private let participantLinkStore: SessionParticipantLinkStore
    private let projectContextStore: ProjectContextStore
    private let termDictionaryStore: TermDictionaryStore
    private lazy var cloudStateStore = CloudOrganizationStateStore(environment: cloudEnvironment)
    private lazy var cloudTransport = CloudOrganizationTransport()
    private var cloudAvailable = false
    private var cloudRecoveryFailed = false
    private let allowsCloudOrganizationSync: Bool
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
        organizationStore: OrganizationStore = OrganizationStore(),
        organizationDirectoryStore: OrganizationDirectoryStore = OrganizationDirectoryStore(),
        participantLinkStore: SessionParticipantLinkStore = SessionParticipantLinkStore(),
        projectContextStore: ProjectContextStore = ProjectContextStore(),
        termDictionaryStore: TermDictionaryStore = TermDictionaryStore(),
        importsFromICloud: Bool = false,
        allowsCloudOrganizationSync: Bool = false,
        allowsLiveTranscription: Bool = false,
        checksRuntimeOnLaunch: Bool = true,
        preferences: UserDefaults = .standard
    ) {
        self.preferences = preferences
        self.templateStore = ReportTemplateStore(defaults: preferences)
        self.customCLIConfiguration = CustomCLIConfiguration.load(defaults: preferences)
        self.importsFromICloud = importsFromICloud
        self.allowsCloudOrganizationSync = allowsCloudOrganizationSync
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
        self.transcriptionProvider = savedTranscriptionProvider.flatMap { $0.supportsBatch ? $0 : nil }
            ?? AppleSpeechSupport.preferredDefaultProvider
        self.liveTranscriptionProvider = TranscriptionProvider(
            rawValue: defaults.string(forKey: "liveTranscriptionProvider") ?? ""
        ).flatMap { $0.supportsLive ? $0 : nil }
        self.liveTranscriptFinalization = LiveTranscriptFinalization(
            rawValue: defaults.string(forKey: "liveTranscriptFinalization") ?? ""
        ) ?? .useLive
        self.transcriptionLanguage = TranscriptionLanguage(
            rawValue: defaults.string(forKey: "transcriptionLanguage") ?? "en"
        ) ?? .english
        self.termDictionaryStore = termDictionaryStore
        self.termDictionary = termDictionaryStore.load()
        self.playsRecordingStartTone = defaults.object(forKey: "playsRecordingStartTone") as? Bool ?? false
        self.mcpServerEnabled = defaults.object(forKey: "mcpServerEnabled") as? Bool ?? false
        self.reportTemplates = ReportTemplateStore(defaults: preferences).load()
        self.projectStore = projectStore
        self.organizationStore = organizationStore
        self.organizationDirectoryStore = organizationDirectoryStore
        self.participantLinkStore = participantLinkStore
        self.projectContextStore = projectContextStore
        self.projects = projectStore.load()
        self.organizations = organizationStore.load()
        self.organizationDirectories = organizationDirectoryStore.load()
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

    func organization(for project: MeetingProject) -> MeetingOrganization? {
        organizations.first { $0.id == project.organizationID }
    }

    func people(in organizationID: UUID) -> [OrganizationPerson] {
        organizationDirectories[organizationID]?.people ?? []
    }

    func customPersonFields(in organizationID: UUID) -> [PersonCustomField] {
        organizationDirectories[organizationID]?.customFields ?? []
    }

    func renameOrganization(_ id: UUID, to name: String) {
        guard canModifyCloudData(), let index = organizations.firstIndex(where: { $0.id == id }) else { return }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, organizations[index].name != name else { return }
        guard !organizations.contains(where: { $0.id != id && $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) else {
            alertMessage = String(localized: "Ya existe una organización con ese nombre.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            return
        }
        var updated = organizations
        updated[index].name = name
        do {
            try organizationStore.persist(updated)
            organizations = updated
            scheduleCloudSync(id)
        } catch { alertMessage = error.localizedDescription }
    }

    func savePerson(_ person: OrganizationPerson, in organizationID: UUID) {
        guard canModifyCloudData() else { return }
        var directory = organizationDirectories[organizationID] ?? OrganizationDirectory(id: organizationID)
        var updated = person
        updated.name = person.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let email = person.email?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        updated.email = email.isEmpty ? nil : email
        guard !updated.name.isEmpty else { return }
        if let index = directory.people.firstIndex(where: { $0.id == person.id }) { directory.people[index] = updated }
        else { directory.people.append(updated) }
        do {
            try organizationDirectoryStore.persist(organizationDirectories.merging([organizationID: directory]) { _, new in new })
            organizationDirectories[organizationID] = directory
            scheduleCloudSync(organizationID)
        } catch { alertMessage = error.localizedDescription }
    }

    @discardableResult
    func createPerson(named name: String, in organizationID: UUID) -> UUID? {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return nil }
        if let existing = people(in: organizationID).first(where: {
            $0.name.compare(cleanName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }) { return existing.id }
        let person = OrganizationPerson(name: cleanName)
        savePerson(person, in: organizationID)
        return organizationDirectories[organizationID]?.people.first(where: { $0.id == person.id })?.id
    }

    func addCustomPersonField(_ name: String, to organizationID: UUID) {
        guard canModifyCloudData() else { return }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        var directory = organizationDirectories[organizationID] ?? OrganizationDirectory(id: organizationID)
        guard !directory.customFields.contains(where: { $0.name.compare(title, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) else { return }
        directory.customFields.append(PersonCustomField(name: title))
        directory.customFields.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        persistDirectory(directory, in: organizationID)
    }

    func renameCustomPersonField(_ fieldID: UUID, to name: String, in organizationID: UUID) {
        guard canModifyCloudData() else { return }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        var directory = organizationDirectories[organizationID] ?? OrganizationDirectory(id: organizationID)
        guard let index = directory.customFields.firstIndex(where: { $0.id == fieldID }) else { return }
        guard !directory.customFields.contains(where: { $0.id != fieldID && $0.name.compare(title, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) else {
            alertMessage = String(localized: "Ya existe un campo con ese nombre.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            return
        }
        directory.customFields[index].name = title
        directory.customFields.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        persistDirectory(directory, in: organizationID)
    }

    func deleteCustomPersonField(_ fieldID: UUID, in organizationID: UUID) {
        guard canModifyCloudData() else { return }
        var directory = organizationDirectories[organizationID] ?? OrganizationDirectory(id: organizationID)
        guard directory.customFields.contains(where: { $0.id == fieldID }) else { return }
        directory.customFields.removeAll { $0.id == fieldID }
        for index in directory.people.indices {
            directory.people[index].customValues[fieldID] = nil
        }
        persistDirectory(directory, in: organizationID)
    }

    func deletePerson(_ personID: UUID, in organizationID: UUID) {
        guard canModifyCloudData() else { return }
        var directory = organizationDirectories[organizationID] ?? OrganizationDirectory(id: organizationID)
        guard directory.people.contains(where: { $0.id == personID }) else { return }
        directory.people.removeAll { $0.id == personID }
        for index in directory.people.indices where directory.people[index].managerID == personID {
            directory.people[index].managerID = nil
        }
        do {
            try persistDirectoryThrowing(directory, in: organizationID)
            try participantLinkStore.persist(participantLinkStore.load().filter { $0.personID != personID })
        } catch { alertMessage = error.localizedDescription }
    }

    func deleteProject(_ project: MeetingProject) async {
        guard canModifyCloudData(), !project.isDefault else { return }
        do {
            for session in sessions where (session.projectID ?? MeetingProject.defaultID) == project.id {
                _ = try await library.move(session, to: .default)
            }
            var updatedProjects = projects.filter { $0.id != project.id }
            try projectStore.persist(updatedProjects)
            projects = projectStore.load()
            if var directory = project.organizationID.flatMap({ organizationDirectories[$0] }) {
                for index in directory.people.indices {
                    directory.people[index].projectIDs?.removeAll { $0 == project.id }
                }
                try persistDirectoryThrowing(directory, in: directory.id)
            }
            var history = projectContextHistory
            history[project.id] = nil
            try projectContextStore.persist(history)
            projectContextHistory = history
            if selectedProjectID == project.id { selectedProjectID = nil }
            await reload()
        } catch { alertMessage = error.localizedDescription }
    }

    func deleteOrganization(_ organizationID: UUID) {
        guard canModifyCloudData() else { return }
        if cloudOrganizations.contains(where: { $0.organizationID == organizationID }) {
            alertMessage = String(localized: "Esta organización está compartida. No se puede eliminar mientras el directorio siga disponible para las demás personas.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            return
        }
        do {
            let personIDs = Set((organizationDirectories[organizationID]?.people ?? []).map(\.id))
            var updatedProjects = projects
            for index in updatedProjects.indices where updatedProjects[index].organizationID == organizationID {
                updatedProjects[index].organizationID = nil
            }
            try projectStore.persist(updatedProjects)
            projects = projectStore.load()
            var directories = organizationDirectories
            directories[organizationID] = nil
            try organizationDirectoryStore.persist(directories)
            organizationDirectories = directories
            let remaining = organizations.filter { $0.id != organizationID }
            try organizationStore.persist(remaining)
            organizations = remaining
            if !personIDs.isEmpty {
                try participantLinkStore.persist(participantLinkStore.load().filter { !personIDs.contains($0.personID) })
            }
        } catch { alertMessage = error.localizedDescription }
    }

    private func persistDirectory(_ directory: OrganizationDirectory, in organizationID: UUID) {
        do { try persistDirectoryThrowing(directory, in: organizationID) }
        catch { alertMessage = error.localizedDescription }
    }

    private func persistDirectoryThrowing(_ directory: OrganizationDirectory, in organizationID: UUID) throws {
        try organizationDirectoryStore.persist(organizationDirectories.merging([organizationID: directory]) { _, new in new })
        organizationDirectories[organizationID] = directory
        scheduleCloudSync(organizationID)
    }

    func participantLinks(for session: MeetingSession) -> [String: UUID] {
        participantLinkStore.load().filter { $0.sessionID == session.id }.reduce(into: [:]) { result, link in
            result[link.participantName] = link.personID
        }
    }

    func createProject(named name: String, organizationName: String? = nil, preferredOrganizationID: UUID? = nil) {
        guard canModifyCloudData() else { return }
        do {
            guard let result = try ProjectCoordinator(store: projectStore, organizationStore: organizationStore).create(name: name, organizationName: organizationName, projects: projects, preferredOrganizationID: preferredOrganizationID) else { return }
            projects = result.projects
            organizations = organizationStore.load()
            selectedProjectID = result.selectedID
            if let organizationID = projects.first(where: { $0.id == result.selectedID })?.organizationID { scheduleCloudSync(organizationID) }
        } catch { alertMessage = error.localizedDescription }
    }

    /// Source compatibility for integrations that still use the pre-organization API.
    func createProject(named name: String, clientName: String?) {
        guard canModifyCloudData() else { return }
        do {
            guard let result = try ProjectCoordinator(store: projectStore, organizationStore: organizationStore)
                .create(name: name, clientName: clientName, projects: projects) else { return }
            projects = result.projects
            selectedProjectID = result.selectedID
        } catch { alertMessage = error.localizedDescription }
    }

    func updateProject(_ project: MeetingProject, name: String, organizationName: String?, preferredOrganizationID: UUID? = nil) {
        guard canModifyCloudData() else { return }
        do {
            if let updated = try ProjectCoordinator(store: projectStore, organizationStore: organizationStore).update(project, name: name, organizationName: organizationName, projects: projects, preferredOrganizationID: preferredOrganizationID) {
                projects = updated
                organizations = organizationStore.load()
                if let id = project.organizationID { scheduleCloudSync(id) }
                if let id = updated.first(where: { $0.id == project.id })?.organizationID, id != project.organizationID { scheduleCloudSync(id) }
            }
        } catch { alertMessage = error.localizedDescription }
    }

    func updateProject(_ project: MeetingProject, name: String, clientName: String?) {
        guard canModifyCloudData() else { return }
        do {
            if let updated = try ProjectCoordinator(store: projectStore, organizationStore: organizationStore)
                .update(project, name: name, clientName: clientName, projects: projects) {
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
        guard canModifyCloudData() else { return }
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
        #if DEBUG
        // UI tests inject fake capture services and never hold the real TCC grant.
        if systemAudio is UITestAudioCaptureService { return true }
        #endif
        return CGPreflightScreenCaptureAccess()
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

    private var cloudTransaction: CloudOrganizationTransaction {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? URL.applicationSupportDirectory
        let journal = support.appendingPathComponent("Quipu/cloud-organization-transaction-\(cloudEnvironment.rawValue.lowercased()).json")
        return CloudOrganizationTransaction(url: journal, organizations: organizationStore, projects: projectStore, directories: organizationDirectoryStore, states: cloudStateStore, participantLinks: participantLinkStore)
    }

    private var cloudEnvironment: CloudOrganizationStateStore.Environment {
        guard let task = SecTaskCreateFromSelf(nil),
              let entitlement = SecTaskCopyValueForEntitlement(task, "com.apple.developer.icloud-container-environment" as CFString, nil) as? String,
              let environment = CloudOrganizationStateStore.Environment(rawValue: entitlement) else {
            // Development-signed Xcode builds omit the environment entitlement.
            return .development
        }
        return environment
    }

    private func prepareCloudOrganizations() {
        // Unsigned builds (including the CI test host) cannot initialize CKContainer. Keep
        // local features available instead of attempting to start CloudKit without an App ID.
        guard let task = SecTaskCreateFromSelf(nil),
              SecTaskCopyValueForEntitlement(task, "com.apple.application-identifier" as CFString, nil) != nil else {
            cloudAvailable = false
            return
        }
        do {
            // Finish any transaction from versions that used a single shared state file before
            // switching to environment-specific journals and state files.
            try CloudOrganizationTransaction(organizations: organizationStore, projects: projectStore, directories: organizationDirectoryStore, states: CloudOrganizationStateStore(), participantLinks: participantLinkStore).recover()
            try cloudTransaction.recover()
            cloudOrganizations = try cloudStateStore.load()
            projects = projectStore.load()
            organizations = organizationStore.load()
            organizationDirectories = organizationDirectoryStore.load()
            cloudAvailable = true
            for state in cloudOrganizations {
                if state.environmentVerified == false {
                    cloudSyncIssues[state.organizationID] = String(localized: "Selecciona Compartir para comprobar la organización en este entorno de iCloud.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                } else {
                    scheduleCloudSync(state.organizationID)
                }
            }
        } catch {
            cloudAvailable = false
            cloudRecoveryFailed = true
            alertMessage = String(localized: "Could not recover iCloud sync: \(error.localizedDescription). Restart Quipu before changing organizations.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }

    private func canModifyCloudData() -> Bool {
        guard !cloudRecoveryFailed else {
            alertMessage = String(localized: "Could not recover an iCloud update. Restart Quipu before changing projects or organizations.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            return false
        }
        return true
    }

    private func cloudSnapshot(_ id: UUID) -> SharedOrganizationSnapshot? {
        guard let organization = organizations.first(where: { $0.id == id }) else { return nil }
        return SharedOrganizationSnapshot(organization: organization, projects: projects, directory: organizationDirectories[id] ?? OrganizationDirectory(id: id))
    }

    private func commitCloudSnapshot(_ snapshot: SharedOrganizationSnapshot, base: SharedOrganizationSnapshot, state: CloudOrganizationState) throws {
        let projection = try CloudOrganizationLocalProjection.project(snapshot, organizations: organizations, projects: projects, directories: organizationDirectories, previouslySharedProjectIDs: Set(base.projects.map(\.id)))
        var updatedStates = cloudOrganizations.filter { $0.organizationID != state.organizationID }
        updatedStates.append(state)
        do { try cloudTransaction.commit(projection, states: updatedStates) }
        catch { cloudAvailable = false; cloudRecoveryFailed = true; throw error }
        organizations = projection.organizations
        projects = projection.projects
        organizationDirectories = projection.directories
        cloudOrganizations = updatedStates
    }

    func shareOrganization(_ organizationID: UUID) async {
        guard cloudAvailable else {
            alertMessage = String(localized: "Sharing requires a signed app with iCloud configured.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            return
        }
        guard !cloudBusy.contains(organizationID) else { return }
        cloudBusy.insert(organizationID)
        defer { finishCloudOperation(organizationID) }
        do {
            if var state = cloudOrganizations.first(where: { $0.organizationID == organizationID }) {
                let id = CKRecord.ID(recordName: state.recordName, zoneID: CKRecordZone.ID(zoneName: state.zoneName, ownerName: state.ownerName))
                let database = state.isSharedDatabase ? cloudTransport.container.sharedCloudDatabase : cloudTransport.container.privateCloudDatabase
                let record: CKRecord
                do {
                    record = try await database.record(for: id)
                } catch {
                    // The local record may refer to another CloudKit environment. Only an
                    // owner explicitly sharing again can create a new share; never recreate
                    // a participant's inaccessible share or recover from a network error.
                    guard !state.isSharedDatabase, CloudOrganizationTransport.isMissingOwnerRecord(error) else { throw error }
                    try await createCloudOrganizationShare(organizationID)
                    return
                }
                if state.environmentVerified == false {
                    let fetched = try await cloudTransport.fetch(id: id, shared: state.isSharedDatabase)
                    guard fetched.snapshot == state.acknowledgedSnapshot.withoutPrivateProjects() else {
                        guard let local = cloudSnapshot(organizationID) else { return }
                        cloudSyncIssues[organizationID] = String(localized: "La versión de iCloud necesita revisión antes de sincronizar.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                        cloudConflict = CloudConflictPresentation(organizationID: organizationID, local: local, remote: fetched.snapshot, paths: ["iCloud"])
                        return
                    }
                    state.environmentVerified = true
                    var updated = cloudOrganizations.filter { $0.organizationID != organizationID }
                    updated.append(state)
                    try cloudStateStore.persist(updated)
                    cloudOrganizations = updated
                    cloudSyncIssues[organizationID] = nil
                }
                let title = organizations.first(where: { $0.id == organizationID })?.name ?? "Quipu"
                let share = try await cloudTransport.share(for: record, shared: state.isSharedDatabase, title: title)
                let legacy = (record["payload"] as? Data).map(CloudOrganizationTransport.payloadNeedsMigration) ?? false
                cloudShare = CloudSharePresentation(share: share, container: cloudTransport.container, legacyPayload: legacy)
            } else {
                try await createCloudOrganizationShare(organizationID)
            }
        } catch { alertMessage = String(localized: "Could not share the organization: \(error.localizedDescription)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) }
    }

    private func createCloudOrganizationShare(_ organizationID: UUID) async throws {
        guard let initial = cloudSnapshot(organizationID) else { return }
        let created = try await cloudTransport.create(initial)
        let state = CloudOrganizationState(organizationID: organizationID, recordName: created.record.recordID.recordName, zoneName: created.record.recordID.zoneID.zoneName, ownerName: created.record.recordID.zoneID.ownerName, isSharedDatabase: false, acknowledgedSnapshot: initial, environmentVerified: true)
        // Do not overwrite local edits made while CloudKit was responding.
        guard let current = cloudSnapshot(organizationID) else { return }
        try commitCloudSnapshot(current, base: initial, state: state)
        cloudShare = CloudSharePresentation(share: created.share, container: cloudTransport.container)
    }

    func acceptCloudShare(_ metadata: CKShare.Metadata) async {
        guard cloudAvailable else { alertMessage = String(localized: "La sincronización de iCloud aún no está disponible.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale); return }
        do {
            let received = try await cloudTransport.accept(metadata)
            let snapshot = received.snapshot
            if let existing = cloudOrganizations.first(where: { $0.organizationID == snapshot.organization.id }) {
                let recordID = received.record.recordID
                guard existing.identifies(recordName: recordID.recordName, zoneName: recordID.zoneID.zoneName, ownerName: recordID.zoneID.ownerName) else {
                    alertMessage = String(localized: "Esta organización ya está vinculada a otro espacio compartido. No se combinaron los accesos ni los datos.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                    return
                }
                await syncCloudOrganization(snapshot.organization.id)
                return
            }
            // A restored local directory can have the same identity but no CloudKit state.
            // Review it too; never overwrite its independently edited people automatically.
            let sameIdentity = organizations.first { $0.id == snapshot.organization.id }
            let similar = sameIdentity.map { [$0] } ?? organizations.filter {
                $0.name.compare(snapshot.organization.name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }
            if !similar.isEmpty {
                let available = similar.filter { local in !cloudOrganizations.contains { $0.organizationID == local.id } }
                cloudJoin = CloudJoinPresentation(recordID: received.record.recordID, snapshot: snapshot, candidates: available,
                                                  directories: organizationDirectories, projects: projects)
                return
            }
            try applyIncomingCloudShare(recordID: received.record.recordID, snapshot: snapshot)
            await syncCloudOrganization(snapshot.organization.id)
        } catch let failure as CloudOrganizationTransport.Failure {
            alertMessage = failure.localizedDescription
        } catch {
            // CloudKit descriptions can contain a private share URL. Do not display it.
            alertMessage = String(localized: "No se pudo aceptar la invitación. Comprueba tu cuenta de iCloud y solicita una nueva invitación.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }

    private func applyIncomingCloudShare(recordID: CKRecord.ID, snapshot: SharedOrganizationSnapshot) throws {
        guard !organizations.contains(where: { $0.id == snapshot.organization.id }),
              !cloudOrganizations.contains(where: { $0.organizationID == snapshot.organization.id }) else {
            throw CloudOrganizationTransport.Failure.invalidSnapshot
        }
        let state = CloudOrganizationState(organizationID: snapshot.organization.id, recordName: recordID.recordName, zoneName: recordID.zoneID.zoneName, ownerName: recordID.zoneID.ownerName, isSharedDatabase: true, acknowledgedSnapshot: snapshot, environmentVerified: true)
        try commitCloudSnapshot(snapshot, base: snapshot, state: state)
        organizationToReveal = snapshot.organization.id
    }

    func completeCloudJoin(_ presentation: CloudJoinPresentation, localID: UUID?, matches: [UUID: UUID], fieldMatches: [UUID: UUID], preferLocalFields: [UUID: Set<String>], resolvedFields: [UUID: Set<String>]) async {
        guard canModifyCloudData() else { return }
        guard cloudAvailable else {
            alertMessage = String(localized: "La sincronización de iCloud aún no está disponible.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            return
        }
        do {
            let fetched = try await cloudTransport.fetch(id: presentation.recordID, shared: true)
            guard fetched.snapshot == presentation.snapshot else {
                alertMessage = String(localized: "La organización compartida cambió durante la revisión. Abre de nuevo la invitación.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                return
            }
            // Another suspended operation may have failed recovery while this fetch ran.
            guard canModifyCloudData(), cloudAvailable else { return }
            guard let localID else {
                try applyIncomingCloudShare(recordID: presentation.recordID, snapshot: fetched.snapshot)
                await syncCloudOrganization(fetched.snapshot.organization.id)
                return
            }
            guard presentation.candidates.contains(where: { $0.id == localID }),
                  !cloudBusy.contains(localID),
                  !cloudOrganizations.contains(where: { $0.organizationID == localID }),
                  organizations.first(where: { $0.id == localID }) == presentation.candidates.first(where: { $0.id == localID }),
                  (localID == presentation.snapshot.organization.id || !organizations.contains(where: { $0.id == presentation.snapshot.organization.id })),
                  organizationDirectories[localID] == presentation.directories[localID],
                  projects.filter({ $0.organizationID == localID }) == presentation.projects.filter({ $0.organizationID == localID }) else {
                alertMessage = String(localized: "Los datos de esta Mac cambiaron durante la revisión. Abre de nuevo la invitación.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                return
            }
            let join = try OrganizationJoinPlanner.localJoin(localID: localID, shared: fetched.snapshot,
                organizations: organizations, projects: projects, directories: organizationDirectories,
                links: participantLinkStore.load(), matches: matches, fieldMatches: fieldMatches, preferLocalFields: preferLocalFields, resolvedFields: resolvedFields)
            let remoteID = fetched.snapshot.organization.id
            let state = CloudOrganizationState(organizationID: remoteID, recordName: presentation.recordID.recordName, zoneName: presentation.recordID.zoneID.zoneName, ownerName: presentation.recordID.zoneID.ownerName, isSharedDatabase: true, acknowledgedSnapshot: fetched.snapshot, environmentVerified: true)
            let states = cloudOrganizations.filter { $0.organizationID != remoteID } + [state]
            do { try cloudTransaction.commit(join.projection, states: states, participantLinks: join.participantLinks) }
            catch { cloudAvailable = false; cloudRecoveryFailed = true; throw error }
            organizations = join.projection.organizations
            projects = join.projection.projects
            organizationDirectories = join.projection.directories
            cloudOrganizations = states
            organizationToReveal = remoteID
            await syncCloudOrganization(remoteID)
        } catch is CKError {
            alertMessage = String(localized: "No se pudo acceder a iCloud. Comprueba la conexión y los permisos, y abre de nuevo la invitación. Tus datos locales se conservan.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        } catch {
            alertMessage = String(localized: "No se pudo combinar la organización. Tus datos locales se conservan. Revisa las coincidencias y vuelve a abrir la invitación.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }

    func scheduleCloudSync(_ id: UUID) {
        guard cloudAvailable, cloudSyncQueue.request(id, isBusy: cloudBusy.contains(id)) else { return }
        guard cloudOrganizations.contains(where: { $0.organizationID == id && $0.environmentVerified != false }) else { return }
        Task { await syncCloudOrganization(id) }
    }

    private func finishCloudOperation(_ id: UUID) {
        cloudBusy.remove(id)
        if cloudSyncQueue.finish(id) { scheduleCloudSync(id) }
    }

    func syncCloudOrganization(_ id: UUID, showConflict: Bool = false) async {
        guard cloudAvailable, cloudSyncQueue.request(id, isBusy: cloudBusy.contains(id)),
              var state = cloudOrganizations.first(where: { $0.organizationID == id }) else { return }
        guard state.environmentVerified != false else {
            cloudSyncIssues[id] = String(localized: "Selecciona Compartir para comprobar la organización en este entorno de iCloud.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            return
        }
        cloudBusy.insert(id)
        defer { finishCloudOperation(id) }
        do {
            let recordID = CKRecord.ID(recordName: state.recordName, zoneID: CKRecordZone.ID(zoneName: state.zoneName, ownerName: state.ownerName))
            let remote = try await cloudTransport.fetch(id: recordID, shared: state.isSharedDatabase)
            if let payload = remote.record["payload"] as? Data, CloudOrganizationTransport.payloadNeedsMigration(payload) {
                cloudLegacyOrganizations.insert(id)
            } else {
                cloudLegacyOrganizations.remove(id)
            }
            guard let local = cloudSnapshot(id) else { return }
            let plan = CloudOrganizationSyncPlanner.plan(base: state.acknowledgedSnapshot.withoutPrivateProjects(), local: local, remote: remote.snapshot)
            let sent: SharedOrganizationSnapshot
            switch plan {
            case .unchanged:
                if !state.isSharedDatabase, let payload = remote.record["payload"] as? Data, CloudOrganizationTransport.payloadNeedsMigration(payload) {
                    _ = try await cloudTransport.save(remote.snapshot, basedOn: remote.record, shared: state.isSharedDatabase)
                    cloudLegacyOrganizations.remove(id)
                }
                // A legacy migration can suspend on CloudKit even when the snapshots were
                // initially equal. Re-read local data below before committing any state.
                sent = remote.snapshot
            case .download(let snapshot):
                if !state.isSharedDatabase, let payload = remote.record["payload"] as? Data, CloudOrganizationTransport.payloadNeedsMigration(payload) {
                    _ = try await cloudTransport.save(snapshot, basedOn: remote.record, shared: state.isSharedDatabase)
                    cloudLegacyOrganizations.remove(id)
                }
                sent = snapshot
            case .upload(let snapshot):
                _ = try await cloudTransport.save(snapshot, basedOn: remote.record, shared: state.isSharedDatabase)
                cloudLegacyOrganizations.remove(id)
                sent = snapshot
            case .conflict(let conflicts):
                let firstEncounter = cloudSyncIssues[id] == nil
                cloudSyncIssues[id] = String(localized: "Concurrent changes need review.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                if (showConflict || firstEncounter) && cloudConflict == nil {
                    cloudConflict = CloudConflictPresentation(organizationID: id, local: local, remote: remote.snapshot, paths: conflicts.map(\.path), base: state.acknowledgedSnapshot.withoutPrivateProjects())
                }
                return
            }
            guard let latest = cloudSnapshot(id) else { return }
            if state.acknowledgedSnapshot == sent && latest == local {
                cloudSyncIssues[id] = nil
                return
            }
            let merge = SharedOrganizationMerge.merge(base: local, local: latest, remote: sent)
            guard let applied = merge.snapshot else {
                alertMessage = String(localized: "Concurrent changes were found in this organization. Local changes were kept and sync stopped.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                return
            }
            let previous = state.acknowledgedSnapshot
            state.acknowledgedSnapshot = sent
            try commitCloudSnapshot(applied, base: previous, state: state)
            cloudSyncIssues[id] = nil
        } catch {
            cloudSyncIssues[id] = String(localized: "Could not sync: \(error.localizedDescription). Local changes are kept.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }

    func resolveCloudConflict(_ conflict: CloudConflictPresentation, useLocal: Bool) async {
        let id = conflict.organizationID
        guard cloudAvailable, !cloudBusy.contains(id), var state = cloudOrganizations.first(where: { $0.organizationID == id }) else { return }
        cloudBusy.insert(id)
        defer { finishCloudOperation(id) }
        do {
            let recordID = CKRecord.ID(recordName: state.recordName, zoneID: CKRecordZone.ID(zoneName: state.zoneName, ownerName: state.ownerName))
            let fetched = try await cloudTransport.fetch(id: recordID, shared: state.isSharedDatabase)
            guard fetched.snapshot == conflict.remote, cloudSnapshot(id) == conflict.local else {
                cloudSyncIssues[id] = String(localized: "The data changed during review. Sync again.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                return
            }
            let chosen: SharedOrganizationSnapshot
            if let base = conflict.base {
                guard state.acknowledgedSnapshot.withoutPrivateProjects() == base else {
                    cloudSyncIssues[id] = String(localized: "The data changed during review. Sync again.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                    return
                }
                let result = SharedOrganizationMerge.merge(base: base, local: conflict.local, remote: conflict.remote, preferLocalOnConflict: useLocal)
                guard let merged = result.snapshot else {
                    cloudSyncIssues[id] = String(localized: "No se pueden combinar las relaciones. Revisa el organigrama y vuelve a sincronizar.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                    return
                }
                chosen = merged
            } else {
                // Legacy state has no trustworthy common base; the explicit full-version
                // confirmation remains necessary in that exceptional recovery flow.
                chosen = useLocal ? conflict.local : conflict.remote
            }
            if chosen != fetched.snapshot {
                _ = try await cloudTransport.save(chosen, basedOn: fetched.record, shared: state.isSharedDatabase)
                cloudLegacyOrganizations.remove(id)
            }
            guard cloudSnapshot(id) == conflict.local else {
                cloudSyncIssues[id] = String(localized: "Local changes happened during review. Sync again.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                return
            }
            let previous = state.acknowledgedSnapshot
            state.acknowledgedSnapshot = chosen
            state.environmentVerified = true
            try commitCloudSnapshot(chosen, base: previous, state: state)
            cloudSyncIssues[id] = nil
        } catch { cloudSyncIssues[id] = String(localized: "Could not resolve the conflict: \(error.localizedDescription)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) }
    }

    func launch() async {
        if allowsCloudOrganizationSync { prepareCloudOrganizations() }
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

        let liveService = makeLiveTranscriptionService(options: recordingOptions, participants: participants)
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
            if playsRecordingStartTone { NSSound(named: "Tink")?.play() }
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
        var liveResult: (transcript: MeetingTranscript, isComplete: Bool, failure: String?, questions: [LiveQuestion])?
        if liveCoordinator.hasSessions {
            phase = .processing
            processingStage = .finalizingLiveTranscript
            liveResult = await liveCoordinator.finish()
            if let questions = liveResult?.questions, !questions.isEmpty {
                session.questions = (session.questions ?? []) + questions
            }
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

    private func makeLiveTranscriptionService(options: RecordingOptions, participants: [String] = []) -> (any LiveTranscriptionService)? {
        guard let provider = options.liveTranscriptionProvider, provider.supportsLive else { return nil }
        if let liveTranscriptionOverride { return liveTranscriptionOverride }
        guard allowsLiveTranscription else { return nil }
        do {
            guard var service = try ProviderCatalog.transcriptionAdapter(for: provider).liveService(language: options.transcriptionLanguage) else { return nil }
            if var elevenLabs = service as? ElevenLabsRealtimeTranscriptionService {
                elevenLabs.keyterms = termDictionaryStore.seededKeyterms(live: true, participants: participants)
                elevenLabs.diarizeSystemAudio = true
                service = elevenLabs
            }
            return service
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

    func updatePersonalNotes(_ notes: String, in session: MeetingSession) async {
        guard var current = sessions.first(where: { $0.id == session.id }) ?? (currentSession?.id == session.id ? currentSession : nil) else { return }
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        current.personalNotes = trimmed.isEmpty ? nil : notes
        if currentSession?.id == current.id { currentSession = current }
        do {
            try await repository.save(current)
            await reload()
            selection = current.id
        } catch { alertMessage = error.localizedDescription }
    }

    func askSessionQuestion(_ text: String, session: MeetingSession) async {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return }
        guard let current = sessions.first(where: { $0.id == session.id }), let transcript = current.transcript else {
            alertMessage = String(localized: "Todavía no hay texto transcrito para responder.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            return
        }
        var entry = LiveQuestion(question: question, askedAt: current.duration)
        var updated = current
        updated.questions = (updated.questions ?? []) + [entry]
        await saveIgnoringErrors(updated)
        await reload()
        let template = ReportPromptKit.meetingQuestionTemplate(
            question: question,
            projectContext: projectContext(for: project(for: current)).map(Self.contextText),
            finished: true
        )
        do {
            let report = try await analysisService(for: analysisProvider).analyze(session: current, transcript: transcript, template: template)
            let answer = report.sections.first.map { $0.text.isEmpty ? $0.items.joined(separator: "\n") : $0.text } ?? ""
            entry.state = answer.isEmpty
                ? .failed(String(localized: "El proveedor no devolvió una respuesta.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                : .answered(answer)
        } catch {
            entry.state = .failed(error.localizedDescription)
        }
        if var latest = sessions.first(where: { $0.id == current.id }) {
            var questions = latest.questions ?? []
            if let index = questions.firstIndex(where: { $0.id == entry.id }) { questions[index] = entry }
            else { questions.append(entry) }
            latest.questions = questions
            await saveIgnoringErrors(latest)
            await reload()
            selection = latest.id
        }
    }

    func askProjectQuestion(_ text: String, project: MeetingProject) async {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return }
        let sources = sessions.filter { ($0.projectID ?? MeetingProject.defaultID) == project.id && $0.transcript != nil }
            .sorted { $0.startedAt < $1.startedAt }
        guard !sources.isEmpty else {
            projectQuestionAnswer = String(localized: "This project does not have any transcribed meetings to build its context yet.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            return
        }
        isAskingProjectQuestion = true
        defer { isAskingProjectQuestion = false }
        var offset: TimeInterval = 0
        var segments: [TranscriptSegment] = []
        for source in sources {
            let label = String(localized: "Llamada: \(source.title) · \(source.startedAt.appFormatted(date: .abbreviated, time: .omitted))", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            segments.append(TranscriptSegment(startTime: offset, endTime: offset, speaker: "System", text: label))
            let sourceSegments = source.transcript?.segments ?? []
            segments += sourceSegments.map { TranscriptSegment(startTime: offset + $0.startTime, endTime: offset + $0.endTime, speaker: $0.speaker, text: $0.text) }
            offset += max(source.duration, sourceSegments.last?.endTime ?? 0) + 1
        }
        let transcript = MeetingTranscript(segments: segments, engine: String(localized: "Contexto de proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        let snapshot = MeetingSession(
            projectID: project.id, title: project.name, startedAt: .now,
            duration: sources.reduce(0) { $0 + $1.duration },
            participants: Array(Set(sources.flatMap(\.participants))).sorted(),
            status: .completed, transcript: transcript,
            personalNotes: sources.compactMap(\.personalNotes).filter { !$0.isEmpty }.joined(separator: "\n\n")
        )
        let template = ReportPromptKit.meetingQuestionTemplate(
            question: question,
            projectContext: projectContext(for: project).map(Self.contextText),
            finished: true
        )
        do {
            let report = try await analysisService(for: analysisProvider).analyze(session: snapshot, transcript: transcript, template: template)
            projectQuestionAnswer = report.sections.first.map { $0.text.isEmpty ? $0.items.joined(separator: "\n") : $0.text }
        } catch {
            projectQuestionAnswer = error.localizedDescription
        }
    }

    private static func contextText(_ document: ProjectContextDocument) -> String {
        document.report.sections.map { section in
            let body = section.kind == .text ? section.text : section.items.map { "- \($0)" }.joined(separator: "\n")
            return "\(section.title):\n\(body)"
        }.joined(separator: "\n\n")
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
                transcription: transcriptionService(options: session.recordingOptions, participants: session.participants),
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
            try? participantLinkStore.persist(participantLinkStore.load().filter { $0.sessionID != session.id })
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

    func updateParticipants(_ session: MeetingSession, names: [String], personIDsByName: [String: UUID] = [:]) async {
        guard let current = sessions.first(where: { $0.id == session.id }) else { return }
        let cleaned = names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var seen = Set<String>()
        let unique = cleaned.filter { seen.insert($0.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)).inserted }
        let currentLinks = participantLinks(for: current)
        guard current.participants != unique || currentLinks != personIDsByName else { return }
        var updated = current
        updated.participants = unique
        do {
            try await repository.save(updated)
            let organizationID = project(for: current).organizationID
            let validPeople = Set(organizationID.map { people(in: $0).map(\.id) } ?? [])
            let links = personIDsByName.compactMap { name, personID -> SessionParticipantPersonLink? in
                guard validPeople.contains(personID), unique.contains(where: { $0.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) else { return nil }
                return SessionParticipantPersonLink(sessionID: session.id, participantName: name, personID: personID)
            }
            let existingLinks = participantLinkStore.load().filter { $0.sessionID != session.id }
            try participantLinkStore.persist(existingLinks + links)
            await reload()
            selection = session.id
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
        transcriptionIsReady(for: provider, language: transcriptionLanguage)
    }

    func transcriptionIsReady(for provider: TranscriptionProvider, language: TranscriptionLanguage) -> Bool {
        guard ProviderCatalog.transcriptionAdapter(for: provider).isBatchReady(runtimeStatus) else { return false }
        return languageIsSupported(provider, language: language)
    }

    func liveTranscriptionIsReady(for provider: TranscriptionProvider) -> Bool {
        liveTranscriptionIsReady(for: provider, language: transcriptionLanguage)
    }

    func liveTranscriptionIsReady(for provider: TranscriptionProvider, language: TranscriptionLanguage) -> Bool {
        guard ProviderCatalog.transcriptionAdapter(for: provider).isLiveReady(runtimeStatus) else { return false }
        return languageIsSupported(provider, language: language)
    }

    private func languageIsSupported(_ provider: TranscriptionProvider, language: TranscriptionLanguage) -> Bool {
        provider != .appleSpeech || runtimeStatus.appleSpeechSupports(language)
    }

    private func transcriptionService(options: RecordingOptions?, participants: [String] = []) -> any TranscriptionService {
        if let transcriptionOverride { return transcriptionOverride }
        let options = options ?? defaultRecordingOptions
        let language = options.transcriptionLanguage
        let terms = termDictionaryStore.seededKeyterms(live: false, participants: participants)
        switch options.transcriptionProvider {
        case .whisperLocal:
            var whisper = LocalWhisperTranscriptionService(language: language)
            whisper.terms = terms
            return NormalizedTranscriptionService(providerID: TranscriptionProvider.whisperLocal.rawValue, base: whisper)
        case .elevenLabs:
            var elevenLabs = ElevenLabsTranscriptionService(apiKey: ElevenLabsAPI.apiKey(), language: language)
            elevenLabs.keyterms = terms
            return NormalizedTranscriptionService(providerID: TranscriptionProvider.elevenLabs.rawValue, base: elevenLabs)
        default:
            return ProviderCatalog.transcriptionAdapter(for: options.transcriptionProvider).batchService(language: language)
        }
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
