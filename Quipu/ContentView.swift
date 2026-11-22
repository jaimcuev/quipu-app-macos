import SwiftUI
import AppKit

/// A restrained palette shared by the library, reading surfaces, and settings.
enum QuipuStyle {
    static let accent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.68, green: 0.73, blue: 0.91, alpha: 1)
            : NSColor(calibratedRed: 0.30, green: 0.35, blue: 0.61, alpha: 1)
    })
    static let surface = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedWhite: 0.115, alpha: 1)
            : NSColor(calibratedWhite: 0.985, alpha: 1)
    })
    static let panel = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(calibratedWhite: 0.16, alpha: 1)
            : NSColor(calibratedWhite: 0.95, alpha: 1)
    })
}

extension View {
    /// Shared "card" container used for grouped, secondary content across the app.
    func quipuCard() -> some View {
        padding(12)
            .background(QuipuStyle.panel, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var searchText = ""
    @State private var filter = SessionFilter.all
    @State private var searchIndex: [UUID: String] = [:]
    @State private var sessionBeingRenamed: MeetingSession?
    @State private var sessionPendingDeletion: MeetingSession?
    @State private var isPresentingNewProject = false
    @State private var isShowingProjectWorkspace = false
    @State private var projectBeingEdited: MeetingProject?

    var body: some View {
        NavigationSplitView {
            ProjectSidebar(
                selection: projectSelection,
                projects: model.projects,
                sessions: model.sessions,
                createProject: { isPresentingNewProject = true }
            )
            .navigationSplitViewColumnWidth(min: 210, ideal: 240, max: 280)
        } content: {
            VStack(spacing: 0) {
                RecordingActivityBanner(
                    phase: model.phase,
                    elapsedTimer: model.elapsedTimer,
                    processingStage: model.processingStage,
                    captureSilenceWarning: model.captureSilenceWarning,
                    liveTranscriptFeed: model.liveTranscript,
                    captureStatus: model.captureStatus,
                    stopRecording: { Task { await model.stopRecording() } },
                    cancelProcessing: { model.cancelProcessing() }
                )

                VStack(alignment: .leading, spacing: 10) {
                    Text(model.selectedProject?.name ?? String(localized: "Todas las reuniones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .lineLimit(2)
                    HStack {
                    Picker(String(localized: "Mostrar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $filter) {
                        ForEach(SessionFilter.allCases) { filter in
                            Text(String(localized: "\(filter.title) (\(filter.count(in: projectSessions)))", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).tag(filter)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()

                    if let project = model.selectedProject, !project.isDefault {
                        Button {
                            isShowingProjectWorkspace = true
                            model.selection = nil
                        } label: {
                            Label(String(localized: "Contexto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "doc.text.magnifyingglass")
                        }
                        .help(String(localized: "Ver el contexto de \(project.name)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    }
                    Spacer(minLength: 0)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)

                List(filteredSessions, selection: sessionSelection) { session in
                    SessionRow(session: session, project: model.project(for: session), showProject: model.selectedProjectID == nil)
                        .tag(session.id)
                        .contextMenu { sessionContextMenu(for: session) }
                }
                .overlay { sessionListEmptyState }
                .id(filter)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .layoutPriority(1)
            }
            .navigationTitle(model.selectedProject?.name ?? String(localized: "Todas las reuniones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
            .navigationSplitViewColumnWidth(min: 280, ideal: 360, max: 460)
        } detail: {
            if isShowingProjectWorkspace, let project = model.selectedProject {
                ProjectWorkspaceView(project: project) {
                    projectBeingEdited = project
                }
                .environmentObject(model)
                .id(project.id)
            } else if let session = model.selectedSession {
                SessionDetailView(session: session)
                    .id(session.id)
            } else if !projectSessions.isEmpty {
                ContentUnavailableView(
                    String(localized: "Select a meeting", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                    systemImage: "sidebar.left",
                    description: Text(String(localized: "Choose a meeting from the list to see its details.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                )
            } else {
                WelcomeView(
                    start: { model.isPresentingRecordingSetup = true },
                    importAudio: { Task { await model.importAudio() } }
                )
            }
        }
        .tint(QuipuStyle.accent)
        .searchable(text: $searchText, placement: .sidebar, prompt: String(localized: "Buscar reuniones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    Task { await model.importAudio() }
                } label: {
                    Label(String(localized: "Importar audio", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "square.and.arrow.down")
                }
                .disabled(model.isBusy)
                .help(String(localized: "Importar un archivo de audio existente", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .keyboardShortcut("i", modifiers: .command)

                RecordingControl(
                    phase: model.phase,
                    elapsedTimer: model.elapsedTimer,
                    processingStage: model.processingStage,
                    microphoneState: model.captureStatus.microphone,
                    systemAudioState: model.captureStatus.systemAudio,
                    startRecording: { model.isPresentingRecordingSetup = true },
                    stopRecording: { Task { await model.stopRecording() } },
                    toggleMicrophone: { Task { await model.toggleMicrophoneCapture() } },
                    toggleSystemAudio: { Task { await model.toggleSystemAudioCapture() } },
                    cancelProcessing: { model.cancelProcessing() }
                )
            }
        }
        .sheet(isPresented: $model.isPresentingRecordingSetup) {
            StartRecordingSheet().environmentObject(model)
        }
        .sheet(item: $sessionBeingRenamed) { session in
            RenameSessionSheet(session: session) { title in
                await model.rename(session, to: title)
            }
        }
        .sheet(isPresented: $isPresentingNewProject) {
            NewProjectSheet { name, clientName in
                model.createProject(named: name, clientName: clientName)
            }
        }
        .sheet(item: $projectBeingEdited) { project in
            EditProjectSheet(project: project) { name, clientName in
                model.updateProject(project, name: name, clientName: clientName)
            }
        }
        .confirmationDialog(
            String(localized: "¿Eliminar esta reunión permanentemente?", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
            isPresented: deletionConfirmationBinding,
            presenting: sessionPendingDeletion
        ) { session in
            Button(String(localized: "Eliminar reunión", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .destructive) {
                Task { await model.delete(session) }
            }
            Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .cancel) {}
        } message: { _ in
            Text(String(localized: "Se eliminarán los reportes, la transcripción y los archivos de audio. Esta acción no se puede deshacer.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        .alert("Quipu", isPresented: alertBinding) {
            Button(String(localized: "Aceptar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                model.alertMessage = nil
                model.resetError()
            }
        } message: {
            Text(model.alertMessage ?? "")
        }
        .frame(minWidth: 900, minHeight: 570)
        .task(id: model.sessionsRevision) {
            let sessions = model.sessions
            let updated = await Task.detached(priority: .utility) {
                SessionSearchIndex.build(sessions)
            }.value
            guard !Task.isCancelled else { return }
            searchIndex = updated
        }
    }

    private var filteredSessions: [MeetingSession] {
        let query = SessionSearchIndex.normalize(searchText.trimmingCharacters(in: .whitespacesAndNewlines))
        return projectSessions.filter { session in
            filter.includes(session.status) && (
                query.isEmpty ||
                (searchIndex[session.id] ?? SessionSearchIndex.normalize(session.title)).contains(query)
            )
        }
    }

    private var projectSessions: [MeetingSession] {
        guard let projectID = model.selectedProjectID else { return model.sessions }
        return model.sessions.filter { ($0.projectID ?? MeetingProject.defaultID) == projectID }
    }

    private var alertBinding: Binding<Bool> {
        Binding(get: { model.alertMessage != nil }, set: { if !$0 { model.alertMessage = nil } })
    }

    private var deletionConfirmationBinding: Binding<Bool> {
        Binding(
            get: { sessionPendingDeletion != nil },
            set: { if !$0 { sessionPendingDeletion = nil } }
        )
    }

    private var sessionSelection: Binding<UUID?> {
        Binding(
            get: { model.selection },
            set: { selection in
                guard selection != model.selection else { return }

                isShowingProjectWorkspace = false

                // A selection-backed AppKit list can write its binding while SwiftUI is
                // still reconciling the detail column. Defer the observable-object
                // mutation until that update has completed.
                Task { @MainActor in
                    model.selection = selection
                }
            }
        )
    }

    private var projectSelection: Binding<ProjectSidebarSelection?> {
        Binding(
            get: {
                model.selectedProjectID.map(ProjectSidebarSelection.project) ?? .allMeetings
            },
            set: { selection in
                guard let selection else { return }

                let projectID: UUID?
                switch selection {
                case .allMeetings:
                    projectID = nil
                case .project(let id):
                    projectID = id
                }

                guard projectID != model.selectedProjectID else { return }
                isShowingProjectWorkspace = false

                // Same as `sessionSelection`: the sidebar list writes this binding while SwiftUI
                // is still updating it, and publishing from there triggers "Publishing changes
                // from within view updates". Apply the change once that update has finished.
                Task { @MainActor in
                    model.selection = nil
                    model.selectedProjectID = projectID
                }
            }
        )
    }

    @ViewBuilder
    private var sessionListEmptyState: some View {
        if filteredSessions.isEmpty {
            if searchText.isEmpty {
                ContentUnavailableView {
                    Label(String(localized: "Sin reuniones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "waveform.badge.mic")
                } description: {
                    Text(String(localized: "Tus grabaciones aparecerán aquí y permanecerán en esta Mac.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                } actions: {
                    HStack {
                        Button(String(localized: "Importar audio", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                            Task { await model.importAudio() }
                        }
                        Button(String(localized: "Iniciar grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                            model.isPresentingRecordingSetup = true
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            } else {
                ContentUnavailableView.search(text: searchText)
            }
        }
    }

    @ViewBuilder
    private func sessionContextMenu(for session: MeetingSession) -> some View {
        Button(String(localized: "Editar título…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { sessionBeingRenamed = session }
            .disabled(model.isBusy)

        if session.status == .failed,
           session.microphoneFileName != nil || session.systemAudioFileName != nil {
            Button(String(localized: "Reintentar procesamiento", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "arrow.clockwise") {
                Task { await model.retranscribe(session) }
            }
            .disabled(model.isBusy)
        }

        Button(String(localized: "Abrir carpeta", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { model.openFolder(session) }

        Menu(String(localized: "Mover a proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
            ForEach(model.projects) { project in
                Button {
                    Task { await model.move(session, to: project) }
                } label: {
                    if model.project(for: session).id == project.id {
                        Label(project.name, systemImage: "checkmark")
                    } else {
                        Text(project.name)
                    }
                }
            }
        }
        .disabled(model.isBusy)

        Menu(String(localized: "Exportar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
            Button(String(localized: "Reporte Markdown…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { model.exportReport(session) }
                .disabled(session.reportRecords.isEmpty)
            Button(String(localized: "Transcripción de texto…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { model.exportTranscript(session) }
                .disabled(session.transcript == nil)
            Button(String(localized: "Subtítulos SRT…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { model.exportSubtitles(session) }
                .disabled(session.transcript == nil)
            Button(String(localized: "Imprimir / Guardar como PDF…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { model.printReport(session) }
                .disabled(session.reportRecords.isEmpty)
        }

        Divider()

        Button(String(localized: "Eliminar permanentemente", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .destructive) {
            sessionPendingDeletion = session
        }
    }
}

private enum ProjectSidebarSelection: Hashable {
    case allMeetings
    case project(UUID)
}

private struct ProjectSidebar: View {
    @Binding var selection: ProjectSidebarSelection?
    let projects: [MeetingProject]
    let sessions: [MeetingSession]
    let createProject: () -> Void

    var body: some View {
        List(selection: $selection) {
            Section(String(localized: "Biblioteca", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                Label(String(localized: "Todas las reuniones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "tray.full")
                    .tag(ProjectSidebarSelection.allMeetings)
            }

            Section(String(localized: "Proyectos", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                ForEach(projects) { project in
                    Label {
                        HStack {
                            Text(project.name)
                            Spacer()
                            Text(sessionCount(for: project), format: .number)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: project.isDefault ? "folder.fill" : "folder")
                            .foregroundStyle(.secondary)
                    }
                    .tag(ProjectSidebarSelection.project(project.id))
                }
            }
        }
        .listStyle(.sidebar)
        .tint(QuipuStyle.accent)
        .navigationTitle("Quipu")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: createProject) {
                    Label(String(localized: "Nuevo proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "plus")
                }
                .help(String(localized: "Crear proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
            }
        }
    }

    private func sessionCount(for project: MeetingProject) -> Int {
        sessions.count { ($0.projectID ?? MeetingProject.defaultID) == project.id }
    }
}

private struct ProjectWorkspaceView: View {
    @EnvironmentObject private var model: AppModel
    let project: MeetingProject
    let editProject: () -> Void
    @State private var isEditingSections = false
    @State private var isChoosingProvider = false
    @State private var page = ProjectWorkspacePage.current
    @State private var selectedDocumentID: UUID?

    var body: some View {
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(String(localized: "Proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale).uppercased())
                            .font(.caption.weight(.semibold)).tracking(0.7).foregroundStyle(.secondary)
                        Text(project.name).font(.title2.bold()).textSelection(.enabled)
                        if let clientName = project.clientName {
                            Text(clientName).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                    Menu {
                        Button(String(localized: "Editar proyecto…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: editProject)
                            .disabled(project.isDefault)
                        Button(String(localized: "Editar secciones…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { isEditingSections = true }
                    } label: {
                        Label(String(localized: "Opciones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 18)

                HStack(spacing: 22) {
                    ForEach(ProjectWorkspacePage.allCases) { item in
                        Button { page = item } label: {
                            VStack(spacing: 10) {
                                Label(item.title, systemImage: item.symbol)
                                    .font(.callout.weight(page == item ? .semibold : .regular))
                                    .foregroundStyle(page == item ? Color.primary : Color.secondary)
                                Rectangle().fill(page == item ? QuipuStyle.accent : .clear).frame(height: 2)
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(page == item ? .isSelected : [])
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 24)
                Divider()

                switch page {
                case .current:
                    if let document = model.projectContext(for: project) {
                        VStack(alignment: .leading, spacing: 12) {
                            if !model.isProjectContextCurrent(for: project) {
                                ViewThatFits(in: .horizontal) {
                                    HStack(spacing: 12) {
                                        contextUpdateMessage
                                        Spacer(minLength: 0)
                                        contextUpdateButton
                                    }
                                    VStack(alignment: .leading, spacing: 10) {
                                        contextUpdateMessage
                                        contextUpdateButton
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                            } else {
                                HStack {
                                    Spacer()
                                    contextUpdateButton
                                }
                            }
                            ProjectContextDocumentView(document: document, isCurrent: true).environmentObject(model)
                        }
                        .padding(24)
                    } else {
                        VStack(alignment: .leading, spacing: 14) {
                            Image(systemName: "doc.text.magnifyingglass")
                                .font(.system(size: 25)).foregroundStyle(QuipuStyle.accent)
                                .frame(width: 48, height: 48)
                                .background(QuipuStyle.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                            Text(String(localized: "Aún no hay contexto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title3.bold())
                            Text(String(localized: "Crea el documento para sintetizar las llamadas transcritas de este proyecto.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            Button(String(localized: "Crear contexto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "plus") { isChoosingProvider = true }
                                .buttonStyle(.borderedProminent).disabled(model.isBusy)
                        }
                        .frame(maxWidth: 520, alignment: .leading)
                        .padding(24)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                case .history:
                    if model.projectContexts(for: project).isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 25)).foregroundStyle(.secondary)
                            Text(String(localized: "Sin versiones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title3.bold())
                            Text(String(localized: "Versions will appear here after you create a project context.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                                .font(.callout).foregroundStyle(.secondary)
                            Button(String(localized: "Contexto actual", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { page = .current }
                        }
                        .padding(24)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    } else {
                    HStack(spacing: 0) {
                        List(model.projectContexts(for: project), selection: $selectedDocumentID) { document in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(document.updatedAt.appFormatted(date: .abbreviated, time: .shortened))
                                Text(String(localized: "\(document.sourceSessionIDs.count) llamadas", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 5)
                            .tag(document.id)
                        }
                        .frame(minWidth: 180, idealWidth: 220, maxWidth: 250)
                        Divider()
                        if let document = selectedHistoryDocument {
                            ProjectContextDocumentView(document: document, isCurrent: document.id == model.projectContext(for: project)?.id)
                                .environmentObject(model).padding(20)
                        } else {
                            ContentUnavailableView(String(localized: "Sin versiones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "clock.arrow.circlepath")
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        }
        .background(QuipuStyle.surface, ignoresSafeAreaEdges: [])
        .tint(QuipuStyle.accent)
        .navigationTitle(project.name)
        .sheet(isPresented: $isEditingSections) {
            ProjectContextSectionsSheet(project: project).environmentObject(model)
        }
        .sheet(isPresented: $isChoosingProvider) {
            ProjectContextProviderSheet(initialProvider: model.analysisProvider) { provider in
                isChoosingProvider = false
                Task { await model.refreshProjectContext(for: project, provider: provider) }
            }
        }
    }

    private var contextUpdateMessage: some View {
        Label(String(localized: "Hay llamadas nuevas: actualiza el contexto para incorporarlas.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "arrow.triangle.2.circlepath.circle.fill")
            .font(.callout)
            .foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var contextUpdateButton: some View {
        Button(String(localized: "Actualizar contexto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "arrow.clockwise") { isChoosingProvider = true }
            .disabled(model.isBusy)
    }

    private var selectedHistoryDocument: ProjectContextDocument? {
        let history = model.projectContexts(for: project)
        return history.first { $0.id == selectedDocumentID } ?? history.first
    }
}

private enum ProjectWorkspacePage: String, CaseIterable, Identifiable {
    case current
    case history

    var id: Self { self }
    var title: String { self == .current ? String(localized: "Contexto actual", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Historial", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) }
    var symbol: String { self == .current ? "doc.text" : "clock.arrow.circlepath" }
}

private struct ProjectContextDocumentView: View {
    @EnvironmentObject private var model: AppModel
    let document: ProjectContextDocument
    let isCurrent: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Label(
                        isCurrent ? String(localized: "Versión actual", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Versión anterior", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                        systemImage: isCurrent ? "checkmark.circle.fill" : "clock.arrow.circlepath"
                    )
                    .foregroundStyle(.secondary)
                    Text(String(localized: "· \(document.sourceSessionIDs.count) llamadas · \(document.updatedAt.appFormatted(date: .abbreviated, time: .shortened))", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .foregroundStyle(.secondary)
                }
                .font(.caption)

                DisclosureGroup(String(localized: "Fuentes (\(document.sourceSessionIDs.count))", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(sourceSessions) { session in
                            Text(String(localized: "\(session.title) · \(session.startedAt.appFormatted(date: .abbreviated, time: .omitted))", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.top, 4)
                }

                ForEach(document.report.sections) { section in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(section.title).font(.headline)
                        if section.kind == .text {
                            Text(section.text.isEmpty ? String(localized: "Sin información confirmada todavía.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : section.text)
                                .lineSpacing(3).textSelection(.enabled)
                        } else if section.items.isEmpty {
                            Text(String(localized: "Sin información confirmada todavía.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).foregroundStyle(.secondary)
                        } else {
                            ForEach(section.items, id: \.self) { item in
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Text("•").foregroundStyle(.secondary)
                                    Text(item).lineSpacing(3).textSelection(.enabled)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
                    Divider().opacity(0.45)
                }
            }
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var sourceSessions: [MeetingSession] {
        let sourceIDs = Set(document.sourceSessionIDs)
        return model.sessions.filter { sourceIDs.contains($0.id) }.sorted { $0.startedAt > $1.startedAt }
    }
}

private struct ProjectContextProviderSheet: View {
    @Environment(\.dismiss) private var dismiss
    let initialProvider: MeetingAnalysisProvider
    let update: (MeetingAnalysisProvider) -> Void
    @State private var provider: MeetingAnalysisProvider

    init(initialProvider: MeetingAnalysisProvider, update: @escaping (MeetingAnalysisProvider) -> Void) {
        self.initialProvider = initialProvider
        self.update = update
        _provider = State(initialValue: initialProvider)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(String(localized: "Actualizar contexto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title2.bold())
            Text(String(localized: "Elige el modelo que sintetizará las llamadas del proyecto.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .foregroundStyle(.secondary)
            Picker(String(localized: "Modelo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $provider) {
                ForEach(MeetingAnalysisProvider.allCases) { provider in
                    Text(provider.name).tag(provider)
                }
            }
            .pickerStyle(.radioGroup)
            HStack {
                Spacer()
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { dismiss() }
                Button(String(localized: "Actualizar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                    update(provider)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 390)
    }
}

private struct ProjectContextSectionsSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let project: MeetingProject
    @State private var sections: [ReportSectionSpec]
    @State private var newTitle = ""

    init(project: MeetingProject) {
        self.project = project
        _sections = State(initialValue: project.contextSections)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(String(localized: "Secciones del contexto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title2.bold())
            Text(String(localized: "Solo estas secciones se conservarán en el documento vivo de \(project.name).", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .foregroundStyle(.secondary)
            List {
                ForEach(sections) { section in
                    HStack {
                        Text(section.title)
                        Spacer()
                        Text(section.kind == .text ? String(localized: "Texto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Lista", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).foregroundStyle(.secondary)
                    }
                }
                .onDelete { sections.remove(atOffsets: $0) }
            }
            HStack {
                TextField(String(localized: "Nueva sección", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $newTitle)
                Button(String(localized: "Agregar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                    let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !title.isEmpty else { return }
                    sections.append(ReportSectionSpec(
                        key: ReportSectionSpec.uniqueKey(from: title, excluding: Set(sections.map(\.key))),
                        title: title,
                        kind: .list
                    ))
                    newTitle = ""
                }
                .disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            HStack {
                Spacer()
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { dismiss() }
                Button(String(localized: "Guardar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                    model.updateContextSections(sections, for: project)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(sections.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 470, height: 460)
    }
}

private struct NewProjectSheet: View {
    let create: (String, String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var clientName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(String(localized: "Nuevo proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title2.bold())
            Text(String(localized: "Agrupa las llamadas de un mismo cliente, equipo o iniciativa.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .foregroundStyle(.secondary)
            TextField(String(localized: "Nombre del proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $name)
                .onSubmit(save)
            TextField(String(localized: "Cliente (opcional)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $clientName)
                .onSubmit(save)
            HStack {
                Spacer()
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .cancel) { dismiss() }
                Button(String(localized: "Crear", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 380)
    }

    private func save() {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        create(name, clientName)
        dismiss()
    }
}

private struct EditProjectSheet: View {
    let project: MeetingProject
    let saveProject: (String, String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var clientName: String

    init(project: MeetingProject, saveProject: @escaping (String, String?) -> Void) {
        self.project = project
        self.saveProject = saveProject
        _name = State(initialValue: project.name)
        _clientName = State(initialValue: project.clientName ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(String(localized: "Editar proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title2.bold())
            TextField(String(localized: "Nombre del proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $name)
                .onSubmit(save)
            TextField(String(localized: "Cliente (opcional)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $clientName)
                .onSubmit(save)
            HStack {
                Spacer()
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .cancel) { dismiss() }
                Button(String(localized: "Guardar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 380)
    }

    private func save() {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        saveProject(name, clientName)
        dismiss()
    }
}

struct RenameSessionSheet: View {
    let session: MeetingSession
    let rename: (String) async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title: String

    init(session: MeetingSession, rename: @escaping (String) async -> Void) {
        self.session = session
        self.rename = rename
        _title = State(initialValue: session.title)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(String(localized: "Editar título", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title2.bold())
            TextField(String(localized: "Título de la llamada", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $title)
                .onSubmit(save)
            HStack {
                Spacer()
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .cancel) { dismiss() }
                Button(String(localized: "Guardar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 360)
    }

    private func save() {
        let value = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        Task {
            await rename(value)
            dismiss()
        }
    }
}

private enum SessionFilter: String, CaseIterable, Identifiable {
    case all
    case completed
    case active
    case failed

    var id: Self { self }

    var title: String {
        switch self {
        case .all: String(localized: "Todas", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .completed: String(localized: "Listas", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .active: String(localized: "En curso", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .failed: String(localized: "Con error", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }

    func count(in sessions: [MeetingSession]) -> Int {
        sessions.count { includes($0.status) }
    }

    func includes(_ status: MeetingSession.Status) -> Bool {
        switch self {
        case .all: true
        case .completed: status == .completed
        case .active: status == .recording || status == .readyToProcess || status == .processing
        case .failed: status == .failed
        }
    }
}

private struct RecordingActivityBanner: View {
    let phase: AppModel.RecordingPhase
    @ObservedObject var elapsedTimer: RecordingElapsedTimer
    let processingStage: ProcessingStage?
    let captureSilenceWarning: String?
    @ObservedObject var liveTranscriptFeed: LiveTranscriptFeed
    let captureStatus: AudioCaptureStatus
    let stopRecording: () -> Void
    let cancelProcessing: () -> Void

    private var captureDetail: String {
        if let engine = liveTranscriptFeed.engine {
            return String(localized: "El audio se guarda en esta Mac y se transcribe en vivo con \(engine).", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
        return String(localized: "Micrófono y audio del sistema se guardan en esta Mac.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
    }

    private func sourceStatus(_ state: AudioCaptureStatus.SourceState, icon: String) -> some View {
        Label(state.label, systemImage: icon)
            .foregroundStyle(state == .failed || state == .unavailable ? Color.orange : Color.secondary)
    }

    var body: some View {
        switch phase {
        case .recording:
            HStack(spacing: 10) {
                Image(systemName: "record.circle.fill")
                    .foregroundStyle(.red)
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "Grabando · \(elapsedTimer.value.clock)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .font(.callout.weight(.semibold))
                    HStack(spacing: 10) {
                        sourceStatus(captureStatus.microphone, icon: "mic")
                        sourceStatus(captureStatus.systemAudio, icon: "speaker.wave.2")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    if let warning = captureSilenceWarning {
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if liveTranscriptFeed.engine != nil {
                        Text(captureDetail).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button(String(localized: "Detener", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: stopRecording)
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
            }
            .padding(12)
            .background(.red.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding([.horizontal, .top], 10)

        case .preparing, .processing:
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                VStack(alignment: .leading, spacing: 2) {
                    Text(processingStage?.label ?? String(localized: "Procesando reunión", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .font(.callout.weight(.semibold))
                    Text(String(localized: "Puedes seguir revisando tus reuniones mientras Quipu termina esta tarea.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: cancelProcessing)
                    .controlSize(.small)
            }
            .padding(10)
            .background(.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

        case .idle, .failed:
            EmptyView()
        }
    }
}

private struct RecordingControl: View {
    let phase: AppModel.RecordingPhase
    @ObservedObject var elapsedTimer: RecordingElapsedTimer
    let processingStage: ProcessingStage?
    let microphoneState: AudioCaptureStatus.SourceState
    let systemAudioState: AudioCaptureStatus.SourceState
    let startRecording: () -> Void
    let stopRecording: () -> Void
    let toggleMicrophone: () -> Void
    let toggleSystemAudio: () -> Void
    let cancelProcessing: () -> Void

    var body: some View {
        Group {
            switch phase {
            case .recording:
                HStack(spacing: 8) {
                    Button(action: toggleMicrophone) {
                        Label(microphoneState == .muted ? String(localized: "Activar micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Silenciar micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: microphoneState == .muted ? "mic.slash" : "mic")
                    }
                    .disabled(microphoneState != .recording && microphoneState != .muted)
                    .labelStyle(.iconOnly)
                    .help(microphoneState == .muted ? String(localized: "Activar micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Silenciar micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    Button(action: toggleSystemAudio) {
                        Label(systemAudioState == .muted ? String(localized: "Activar sistema", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Silenciar sistema", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: systemAudioState == .muted ? "speaker.slash" : "speaker.wave.2")
                    }
                    .disabled(systemAudioState != .recording && systemAudioState != .muted)
                    .labelStyle(.iconOnly)
                    .help(systemAudioState == .muted ? String(localized: "Activar audio del sistema", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Silenciar audio del sistema", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    Button(action: stopRecording) {
                        Label(String(localized: "Detener \(elapsedTimer.value.clock)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "stop.circle.fill")
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                            .foregroundStyle(.red)
                    }
                    .accessibilityIdentifier("stopRecording")
                    .labelStyle(.titleAndIcon)
                    .frame(minWidth: 155)
                    .help(String(localized: "Detener y guardar la grabación; podrás procesarla cuando quieras", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                }
                .frame(height: 28)
                .fixedSize()
            case .preparing, .processing:
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(processingStage?.label ?? String(localized: "Procesando…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .font(.caption)
                    Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: cancelProcessing)
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                        .help(String(localized: "Cancelar la transcripción o generación de reportes en curso", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                }
            case .idle, .failed:
                Button(action: startRecording) {
                    Label(String(localized: "Nueva grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "record.circle")
                }
                .accessibilityIdentifier("newRecording")
                .buttonStyle(.glassProminent)
                .help(String(localized: "Iniciar una nueva grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .keyboardShortcut("n", modifiers: .command)
            }
        }
    }
}

private struct SessionRow: View {
    let session: MeetingSession
    let project: MeetingProject
    let showProject: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 1) {
                Text(session.startedAt, format: .dateTime.month(.abbreviated))
                    .font(.system(size: 9, weight: .semibold))
                    .textCase(.uppercase)
                Text(session.startedAt, format: .dateTime.day())
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(.secondary)
            .frame(width: 36, height: 38)
            .background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 6) {
                Text(session.title)
                    .font(.system(.body, design: .default, weight: .semibold))
                    .lineLimit(2)
                HStack(spacing: 6) {
                    Text(session.startedAt, format: .dateTime.hour().minute())
                    Text("·")
                    Text(session.duration.clock).monospacedDigit()
                    if showProject && !project.isDefault {
                        Text("·")
                        Text(project.name).lineLimit(1)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if !session.participants.isEmpty {
                    Text(session.participants.formatted())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                if session.status != .completed {
                    Label(session.status.label, systemImage: statusIcon)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(statusColor)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 9)
        .help(session.status.label)
    }

    private var statusIcon: String {
        switch session.status {
        case .recording: "record.circle"
        case .readyToProcess: "pause.circle"
        case .processing: "gearshape.2"
        case .completed: "checkmark.circle"
        case .failed: "exclamationmark.triangle"
        }
    }

    private var statusColor: Color {
        switch session.status {
        case .completed: .green
        case .failed, .recording: .red
        case .readyToProcess: .blue
        case .processing: .orange
        }
    }
}

private struct WelcomeView: View {
    let start: () -> Void
    let importAudio: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "lock.shield")
                .font(.system(size: 42))
                .foregroundStyle(.secondary)
            Text(String(localized: "Your meetings, in one place", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title2.bold())
            Text(String(localized: "Record or import audio to get started.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            HStack {
                Button(String(localized: "Importar audio", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: importAudio)
                Button(String(localized: "Iniciar grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: start).buttonStyle(.borderedProminent)
            }
        }
    }
}

struct EmptyStateView: View {
    let title: String
    let systemImage: String
    var message: String? = nil

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 23, weight: .medium))
                .foregroundStyle(QuipuStyle.accent)
                .frame(width: 54, height: 54)
                .background(QuipuStyle.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                .accessibilityHidden(true)
            Text(title).font(.title3.weight(.semibold))
            if let message {
                Text(message).font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).lineSpacing(3).frame(maxWidth: 340)
            }
        }
        .padding(.horizontal, 20)
    }
}

#Preview {
    ContentView()
        .environmentObject(AppModel())
}
