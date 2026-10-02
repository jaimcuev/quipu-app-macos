import SwiftUI

extension View {
    /// Shared "card" container used for grouped, secondary content across the app.
    func quipuCard() -> some View {
        padding(12)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
                RecordingPrivacyBanner()
                RecordingActivityBanner(
                    phase: model.phase,
                    elapsedTimer: model.elapsedTimer,
                    processingStage: model.processingStage,
                    captureSilenceWarning: model.captureSilenceWarning,
                    stopRecording: { Task { await model.stopRecording() } },
                    cancelProcessing: { model.cancelProcessing() }
                )

                HStack {
                    Picker("Mostrar", selection: $filter) {
                        ForEach(SessionFilter.allCases) { filter in
                            Text("\(filter.title) (\(filter.count(in: projectSessions)))").tag(filter)
                        }
                    }
                    .pickerStyle(.menu)

                    Spacer()

                    if let project = model.selectedProject, !project.isDefault {
                        Button {
                            isShowingProjectWorkspace = true
                            model.selection = nil
                        } label: {
                            Label("Contexto", systemImage: "doc.text.magnifyingglass")
                        }
                        .help("Ver el contexto de \(project.name)")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                List(filteredSessions, selection: sessionSelection) { session in
                    SessionRow(session: session, project: model.project(for: session))
                        .tag(session.id)
                        .contextMenu { sessionContextMenu(for: session) }
                }
                .overlay { sessionListEmptyState }
                .id(filter)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .layoutPriority(1)
            }
            .navigationTitle(model.selectedProject?.name ?? "Todas las reuniones")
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
            } else {
                WelcomeView(
                    start: { model.isPresentingRecordingSetup = true },
                    importAudio: { Task { await model.importAudio() } }
                )
            }
        }
        .animation(.default, value: model.selection)
        .searchable(text: $searchText, placement: .sidebar, prompt: "Buscar reuniones")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    Task { await model.importAudio() }
                } label: {
                    Label("Importar audio", systemImage: "square.and.arrow.down")
                }
                .disabled(model.isBusy)
                .help("Importar un archivo de audio existente")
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
            "¿Eliminar esta reunión permanentemente?",
            isPresented: deletionConfirmationBinding,
            presenting: sessionPendingDeletion
        ) { session in
            Button("Eliminar reunión", role: .destructive) {
                Task { await model.delete(session) }
            }
            Button("Cancelar", role: .cancel) {}
        } message: { _ in
            Text("Se eliminarán los reportes, la transcripción y los archivos de audio. Esta acción no se puede deshacer.")
        }
        .alert("Quipu", isPresented: alertBinding) {
            Button("Aceptar") {
                model.alertMessage = nil
                model.resetError()
            }
        } message: {
            Text(model.alertMessage ?? "")
        }
        .frame(minWidth: 900, minHeight: 570)
        .task(id: model.sessionsRevision) {
            let sessions = model.sessions
            searchIndex = await Task.detached(priority: .utility) {
                Self.buildSearchIndex(sessions)
            }.value
        }
    }

    private var filteredSessions: [MeetingSession] {
        let query = Self.searchKey(searchText.trimmingCharacters(in: .whitespacesAndNewlines))
        return projectSessions.filter { session in
            filter.includes(session.status) && (
                query.isEmpty ||
                (searchIndex[session.id] ?? Self.searchKey(session.title)).contains(query)
            )
        }
    }

    private var projectSessions: [MeetingSession] {
        guard let projectID = model.selectedProjectID else { return model.sessions }
        return model.sessions.filter { ($0.projectID ?? MeetingProject.defaultID) == projectID }
    }

    /// Precomputed per-session search haystack (title + participants + transcript text),
    /// rebuilt off the main actor only when the session list changes. It is folded once so each
    /// keystroke runs a plain substring search instead of a locale-aware comparison over every
    /// transcript.
    nonisolated private static func buildSearchIndex(_ sessions: [MeetingSession]) -> [UUID: String] {
        Dictionary(uniqueKeysWithValues: sessions.map { session in
            let haystack = ([session.title] + session.participants + [session.transcript?.plainText ?? ""])
                .joined(separator: "\n")
            return (session.id, searchKey(haystack))
        })
    }

    nonisolated private static func searchKey(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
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
                    Label("Sin reuniones", systemImage: "waveform.badge.mic")
                } description: {
                    Text("Tus grabaciones aparecerán aquí y permanecerán en esta Mac.")
                } actions: {
                    HStack {
                        Button("Importar audio") {
                            Task { await model.importAudio() }
                        }
                        Button("Iniciar grabación") {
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
        Button("Editar título…") { sessionBeingRenamed = session }
            .disabled(model.isBusy)

        if session.status == .failed,
           session.microphoneFileName != nil || session.systemAudioFileName != nil {
            Button("Reintentar procesamiento", systemImage: "arrow.clockwise") {
                Task { await model.retranscribe(session) }
            }
            .disabled(model.isBusy)
        }

        Button("Abrir carpeta") { model.openFolder(session) }

        Menu("Mover a proyecto") {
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

        Menu("Exportar") {
            Button("Reporte Markdown…") { model.exportReport(session) }
                .disabled(session.reportRecords.isEmpty)
            Button("Transcripción de texto…") { model.exportTranscript(session) }
                .disabled(session.transcript == nil)
            Button("Subtítulos SRT…") { model.exportSubtitles(session) }
                .disabled(session.transcript == nil)
            Button("Imprimir / Guardar como PDF…") { model.printReport(session) }
                .disabled(session.reportRecords.isEmpty)
        }

        Divider()

        Button("Eliminar permanentemente", role: .destructive) {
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
            Section("Biblioteca") {
                Label("Todas las reuniones", systemImage: "tray.full")
                    .tag(ProjectSidebarSelection.allMeetings)
            }

            Section("Proyectos") {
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
                    }
                    .tag(ProjectSidebarSelection.project(project.id))
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("Quipu")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(action: createProject) {
                    Label("Nuevo proyecto", systemImage: "plus")
                }
                .help("Crear proyecto")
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
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(project.name).font(.title.bold())
                    if let clientName = project.clientName {
                        Text(clientName).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Menu {
                    Button("Editar proyecto…", action: editProject)
                        .disabled(project.isDefault)
                    Button("Editar secciones…") { isEditingSections = true }
                } label: {
                    Label("Opciones", systemImage: "ellipsis.circle")
                }
            }

            Picker("Página", selection: $page) {
                ForEach(ProjectWorkspacePage.allCases) { page in
                    Label(page.title, systemImage: page.symbol).tag(page)
                }
            }
            .pickerStyle(.segmented)

            switch page {
            case .current:
                if let document = model.projectContext(for: project) {
                    if !model.isProjectContextCurrent(for: project) {
                        Label("Hay llamadas nuevas: actualiza el contexto para incorporarlas.", systemImage: "arrow.triangle.2.circlepath.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    ProjectContextDocumentView(document: document, isCurrent: true)
                        .environmentObject(model)
                } else {
                    ContentUnavailableView(
                        "Aún no hay contexto",
                        systemImage: "doc.text.magnifyingglass",
                        description: Text("Crea el documento para sintetizar las llamadas transcritas de este proyecto.")
                    )
                }
            case .history:
                HStack(spacing: 0) {
                    List(model.projectContexts(for: project), selection: $selectedDocumentID) { document in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(document.updatedAt.formatted(date: .abbreviated, time: .shortened))
                            Text("\(document.sourceSessionIDs.count) llamadas")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .tag(document.id)
                    }
                    .frame(minWidth: 210, idealWidth: 250, maxWidth: 280)
                    Divider()
                    if let document = selectedHistoryDocument {
                        ProjectContextDocumentView(document: document, isCurrent: document.id == model.projectContext(for: project)?.id)
                            .environmentObject(model)
                            .padding(.leading, 16)
                    } else {
                        ContentUnavailableView("Sin versiones", systemImage: "clock.arrow.circlepath")
                    }
                }
            }

            Divider()
            HStack {
                Spacer()
                Button {
                    isChoosingProvider = true
                } label: {
                    Label(
                        model.projectContext(for: project) == nil ? "Crear contexto" : "Actualizar contexto",
                        systemImage: "arrow.clockwise"
                    )
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.isBusy)
            }
        }
        .padding(20)
        .frame(minWidth: 620, minHeight: 520)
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

    private var selectedHistoryDocument: ProjectContextDocument? {
        let history = model.projectContexts(for: project)
        return history.first { $0.id == selectedDocumentID } ?? history.first
    }
}

private enum ProjectWorkspacePage: String, CaseIterable, Identifiable {
    case current
    case history

    var id: Self { self }
    var title: String { self == .current ? "Contexto actual" : "Historial" }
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
                        isCurrent ? "Versión actual" : "Versión anterior",
                        systemImage: isCurrent ? "checkmark.circle.fill" : "clock.arrow.circlepath"
                    )
                    .foregroundStyle(isCurrent ? .green : .secondary)
                    Text("· \(document.sourceSessionIDs.count) llamada(s) · \(document.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                        .foregroundStyle(.secondary)
                }
                .font(.caption)

                DisclosureGroup("Fuentes (\(document.sourceSessionIDs.count))") {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(sourceSessions) { session in
                            Text("\(session.title) · \(session.startedAt.formatted(date: .abbreviated, time: .omitted))")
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
                            Text(section.text.isEmpty ? "Sin información confirmada todavía." : section.text)
                        } else if section.items.isEmpty {
                            Text("Sin información confirmada todavía.").foregroundStyle(.secondary)
                        } else {
                            ForEach(section.items, id: \.self) { item in
                                Label(item, systemImage: "circle.fill")
                                    .labelStyle(.titleAndIcon)
                                    .symbolRenderingMode(.hierarchical)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .quipuCard()
                }
            }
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
            Text("Actualizar contexto").font(.title2.bold())
            Text("Elige el modelo que sintetizará las llamadas del proyecto.")
                .foregroundStyle(.secondary)
            Picker("Modelo", selection: $provider) {
                ForEach(MeetingAnalysisProvider.allCases) { provider in
                    Text(provider.name).tag(provider)
                }
            }
            .pickerStyle(.radioGroup)
            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }
                Button("Actualizar") {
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
            Text("Secciones del contexto").font(.title2.bold())
            Text("Solo estas secciones se conservarán en el documento vivo de \(project.name).")
                .foregroundStyle(.secondary)
            List {
                ForEach(sections) { section in
                    HStack {
                        Text(section.title)
                        Spacer()
                        Text(section.kind == .text ? "Texto" : "Lista").foregroundStyle(.secondary)
                    }
                }
                .onDelete { sections.remove(atOffsets: $0) }
            }
            HStack {
                TextField("Nueva sección", text: $newTitle)
                Button("Agregar") {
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
                Button("Cancelar") { dismiss() }
                Button("Guardar") {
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
            Text("Nuevo proyecto").font(.title2.bold())
            Text("Agrupa las llamadas de un mismo cliente, equipo o iniciativa.")
                .foregroundStyle(.secondary)
            TextField("Nombre del proyecto", text: $name)
                .onSubmit(save)
            TextField("Cliente (opcional)", text: $clientName)
                .onSubmit(save)
            HStack {
                Spacer()
                Button("Cancelar", role: .cancel) { dismiss() }
                Button("Crear", action: save)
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
            Text("Editar proyecto").font(.title2.bold())
            TextField("Nombre del proyecto", text: $name)
                .onSubmit(save)
            TextField("Cliente (opcional)", text: $clientName)
                .onSubmit(save)
            HStack {
                Spacer()
                Button("Cancelar", role: .cancel) { dismiss() }
                Button("Guardar", action: save)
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
            Text("Editar título").font(.title2.bold())
            TextField("Título de la llamada", text: $title)
                .onSubmit(save)
            HStack {
                Spacer()
                Button("Cancelar", role: .cancel) { dismiss() }
                Button("Guardar", action: save)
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
        case .all: "Todas"
        case .completed: "Listas"
        case .active: "En curso"
        case .failed: "Con error"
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

private struct RecordingPrivacyBanner: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.shield")
                .foregroundStyle(.secondary)
            Text("El audio se transcribe localmente; el reporte puede usar IA")
                .font(.caption)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.quaternary.opacity(0.45))
    }
}

private struct RecordingActivityBanner: View {
    let phase: AppModel.RecordingPhase
    @ObservedObject var elapsedTimer: RecordingElapsedTimer
    let processingStage: ProcessingStage?
    let captureSilenceWarning: String?
    let stopRecording: () -> Void
    let cancelProcessing: () -> Void

    var body: some View {
        switch phase {
        case .recording:
            HStack(spacing: 10) {
                Image(systemName: "record.circle.fill")
                    .foregroundStyle(.red)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Grabando · \(elapsedTimer.value.clock)")
                        .font(.callout.weight(.semibold))
                    Text(captureSilenceWarning ?? "Micrófono y audio del sistema se guardan en esta Mac.")
                        .font(.caption)
                        .foregroundStyle(captureSilenceWarning == nil ? Color.secondary : Color.orange)
                        .lineLimit(2)
                }
                Spacer()
                Button("Detener", action: stopRecording)
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
            }
            .padding(10)
            .background(.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

        case .preparing, .processing:
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                VStack(alignment: .leading, spacing: 2) {
                    Text(processingStage?.label ?? "Procesando reunión")
                        .font(.callout.weight(.semibold))
                    Text("Puedes seguir revisando tus reuniones mientras Quipu termina esta tarea.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Cancelar", action: cancelProcessing)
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
                        Label(microphoneState == .muted ? "Activar micrófono" : "Silenciar micrófono", systemImage: microphoneState == .muted ? "mic.slash" : "mic")
                    }
                    .disabled(microphoneState != .recording && microphoneState != .muted)
                    .labelStyle(.iconOnly)
                    .help(microphoneState == .muted ? "Activar micrófono" : "Silenciar micrófono")
                    Button(action: toggleSystemAudio) {
                        Label(systemAudioState == .muted ? "Activar sistema" : "Silenciar sistema", systemImage: systemAudioState == .muted ? "speaker.slash" : "speaker.wave.2")
                    }
                    .disabled(systemAudioState != .recording && systemAudioState != .muted)
                    .labelStyle(.iconOnly)
                    .help(systemAudioState == .muted ? "Activar audio del sistema" : "Silenciar audio del sistema")
                    Button(action: stopRecording) {
                        Label("Detener \(elapsedTimer.value.clock)", systemImage: "stop.circle.fill")
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                            .foregroundStyle(.red)
                    }
                    .labelStyle(.titleAndIcon)
                    .frame(minWidth: 155)
                    .help("Detener y guardar la grabación; podrás procesarla cuando quieras")
                }
                .frame(height: 28)
                .fixedSize()
            case .preparing, .processing:
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(processingStage?.label ?? "Procesando…")
                        .font(.caption)
                    Button("Cancelar", action: cancelProcessing)
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                        .help("Cancelar la transcripción o generación de reportes en curso")
                }
            case .idle, .failed:
                Button(action: startRecording) {
                    Label("Nueva grabación", systemImage: "record.circle")
                }
                .buttonStyle(.glassProminent)
                .help("Iniciar una nueva grabación")
                .keyboardShortcut("n", modifiers: .command)
            }
        }
    }
}

private struct SessionRow: View {
    let session: MeetingSession
    let project: MeetingProject

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Circle()
                .fill(statusColor)
                .frame(width: 6, height: 6)
                .padding(.top, 6)

            // The dot sits optically beside the title while the details keep the title's edge.
            VStack(alignment: .leading, spacing: 5) {
                Text(session.title).font(.headline).lineLimit(1)
                HStack {
                    Text(session.startedAt, format: .dateTime.day().month(.abbreviated).hour().minute())
                    Spacer()
                    Text(session.duration.clock)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if !project.isDefault {
                    HStack(spacing: 2) {
                        Image(systemName: "folder")
                            .frame(width: 16, alignment: .leading)
                        Text(project.name)
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
                if session.status != .completed {
                    Label(session.status.label, systemImage: statusIcon)
                        .font(.caption2)
                        .foregroundStyle(statusColor)
                }
            }
        }
        .padding(.vertical, 4)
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
            Text("Tus reuniones, solo en tu Mac").font(.title2.bold())
            Text("Quipu mantiene el audio en tu Mac y lo transcribe localmente. Si eliges un proveedor de IA, el texto se envía para crear el reporte.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            HStack {
                Button("Importar audio", action: importAudio)
                Button("Iniciar grabación", action: start).buttonStyle(.borderedProminent)
            }
        }
    }
}

struct EmptyStateView: View {
    let title: String
    let systemImage: String
    var message: String? = nil

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage).font(.system(size: 34)).foregroundStyle(.secondary)
            Text(title).font(.headline)
            if let message {
                Text(message).font(.callout).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 320)
            }
        }
        .padding()
    }
}

#Preview {
    ContentView()
        .environmentObject(AppModel())
}
