import SwiftUI
import CloudKit

@MainActor
final class CloudSharingAppDelegate: NSObject, NSApplicationDelegate {
    private var pending: [CKShare.Metadata] = []
    var onShare: ((CKShare.Metadata) -> Void)? {
        didSet {
            guard let onShare else { return }
            let queued = pending
            pending.removeAll()
            queued.forEach(onShare)
        }
    }
    func application(_ application: NSApplication, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
        if let onShare { onShare(cloudKitShareMetadata) } else { pending.append(cloudKitShareMetadata) }
    }
}

@main
struct QuipuApp: App {
    @NSApplicationDelegateAdaptor(CloudSharingAppDelegate.self) private var appDelegate
    @StateObject private var model: AppModel
    private let appStorage: UserDefaults

    init() {
        if CommandLine.arguments.contains("--mcp") {
            QuipuMCPServer.runStdio()
        }
        #if DEBUG
        if let rootPath = ProcessInfo.processInfo.environment["QUIPU_UI_TEST_ROOT"],
           let suite = ProcessInfo.processInfo.environment["QUIPU_UI_TEST_DEFAULTS"] {
            let root = URL(fileURLWithPath: rootPath, isDirectory: true)
            guard let isolatedDefaults = UserDefaults(suiteName: suite) else {
                preconditionFailure("Could not create UI test defaults")
            }
            appStorage = isolatedDefaults
            _model = StateObject(wrappedValue: AppModel(
                repository: LocalMeetingRepository(rootURL: root.appendingPathComponent("sessions")),
                microphone: UITestAudioCaptureService(),
                systemAudio: UITestAudioCaptureService(),
                transcription: MockTranscriptionService(),
                diarization: PassthroughDiarizationService(),
                projectStore: ProjectStore(url: root.appendingPathComponent("projects.json")),
                organizationStore: OrganizationStore(url: root.appendingPathComponent("organizations.json")),
                organizationDirectoryStore: OrganizationDirectoryStore(url: root.appendingPathComponent("organization-directories.json")),
                participantLinkStore: SessionParticipantLinkStore(url: root.appendingPathComponent("session-participant-links.json")),
                projectContextStore: ProjectContextStore(url: root.appendingPathComponent("contexts.json")),
                checksRuntimeOnLaunch: false,
                preferences: isolatedDefaults
            ))
            return
        }
        #endif
        appStorage = .standard
        _model = StateObject(wrappedValue: AppModel(importsFromICloud: true, allowsCloudOrganizationSync: true, allowsLiveTranscription: true))
    }

    @AppStorage(AppLanguage.preferenceKey) private var language = AppLanguage.defaultLanguage.rawValue

    var body: some Scene {
        Window("Quipu", id: "main") {
            LocalizedContent {
                ContentView().environmentObject(model)
            }
            .defaultAppStorage(appStorage)
            .task {
                await model.launch()
                #if DEBUG
                if ProcessInfo.processInfo.environment["QUIPU_UI_TEST_JOIN"] == "1",
                   ProcessInfo.processInfo.environment["QUIPU_UI_TEST_ROOT"] != nil,
                   let local = model.organizations.first {
                    let remote = MeetingOrganization(name: local.name)
                    let person = OrganizationPerson(name: "Ana Example", role: "Director", email: "ana@example.test")
                    let snapshot = SharedOrganizationSnapshot(organization: remote, projects: [], directory: OrganizationDirectory(id: remote.id, people: [person]))
                    model.cloudJoin = CloudJoinPresentation(recordID: CKRecord.ID(recordName: "ui-test"), snapshot: snapshot,
                        candidates: [local], directories: model.organizationDirectories, projects: model.projects)
                }
                #endif
                appDelegate.onShare = { metadata in Task { await model.acceptCloudShare(metadata) } }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    guard !Task.isCancelled else { break }
                    for state in model.cloudOrganizations { await model.syncCloudOrganization(state.organizationID) }
                }
            }
        }
        .defaultSize(width: 1_050, height: 680)
        .commands {
            SidebarCommands()

            CommandMenu(String(localized: "Reunión", bundle: (AppLanguage.resolve(preference: language)).resourceBundle)) {
                Button(String(localized: "Nueva grabación…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "record.circle") {
                    model.isPresentingRecordingSetup = true
                }
                .keyboardShortcut("n", modifiers: .command)

                Button(String(localized: "Importar audio…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "square.and.arrow.down") {
                    Task { await model.importAudio() }
                }
                .keyboardShortcut("i", modifiers: .command)
                .disabled(model.isBusy)

                if model.isRecording {
                    Divider()

                    Button(String(localized: "Detener grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "stop.circle") {
                        Task { await model.stopRecording() }
                    }
                    .keyboardShortcut(".", modifiers: .command)

                    Button(model.captureStatus.microphone == .muted ? String(localized: "Activar micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Silenciar micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: model.captureStatus.microphone == .muted ? "mic.slash" : "mic") {
                        Task { await model.toggleMicrophoneCapture() }
                    }
                    .keyboardShortcut("m", modifiers: [.command, .shift])
                    .disabled(model.captureStatus.microphone != .recording && model.captureStatus.microphone != .muted)

                    Button(model.captureStatus.systemAudio == .muted ? String(localized: "Activar audio del sistema", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Silenciar audio del sistema", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: model.captureStatus.systemAudio == .muted ? "speaker.slash" : "speaker.wave.2") {
                        Task { await model.toggleSystemAudioCapture() }
                    }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                    .disabled(model.captureStatus.systemAudio != .recording && model.captureStatus.systemAudio != .muted)
                }
            }
        }

        Settings {
            LocalizedContent {
                PreferencesView().environmentObject(model)
            }
            .defaultAppStorage(appStorage)
        }

        MenuBarExtra {
            LocalizedContent {
                MenuBarView().environmentObject(model)
            }
        } label: {
            Image(systemName: model.isRecording ? "record.circle.fill" : "waveform")
        }
        .menuBarExtraStyle(.menu)
    }
}
