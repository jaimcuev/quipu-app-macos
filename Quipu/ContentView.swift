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
    @State private var projectPendingDeletion: MeetingProject?
    @State private var organizationPendingDeletion: MeetingOrganization?
    @State private var selectedOrganizationID: UUID?
    @State private var isShowingOrganizationWorkspace = true

    var body: some View {
        NavigationSplitView {
            ProjectSidebar(
                selection: projectSelection,
                projects: model.projects,
                organizations: model.organizations,
                sharedOrganizationIDs: Set(model.cloudOrganizations.map(\.organizationID)),
                sessions: model.sessions,
                createProject: { isPresentingNewProject = true },
                editProject: { projectBeingEdited = $0 },
                deleteProject: { projectPendingDeletion = $0 },
                deleteOrganization: { organizationPendingDeletion = $0 }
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
                    HStack(alignment: .top) {
                        Text(selectedOrganization?.name ?? model.selectedProject?.name ?? String(localized: "Todas las reuniones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .font(.system(.title3, design: .rounded, weight: .bold))
                            .lineLimit(2)
                        Spacer(minLength: 0)
                        if let project = model.selectedProject, !project.isDefault, selectedOrganization == nil {
                            Button { projectBeingEdited = project } label: {
                                Image(systemName: "pencil")
                            }
                            .buttonStyle(.borderless)
                            .help(String(localized: "Editar proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .accessibilityLabel(String(localized: "Editar proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .accessibilityIdentifier("editProjectButton")
                        }
                    }
                    HStack {
                    Picker(String(localized: "Mostrar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $filter) {
                        ForEach(SessionFilter.allCases) { filter in
                            Text(String(localized: "\(filter.title) (\(filter.count(in: projectSessions)))", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).tag(filter)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()

                    if selectedOrganization != nil {
                        Button {
                            isShowingOrganizationWorkspace = true
                            model.selection = nil
                        } label: {
                            Label(String(localized: "Organigrama", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "person.3")
                        }
                        .accessibilityIdentifier("organizationChartButton")
                    }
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
            .navigationTitle(selectedOrganization?.name ?? model.selectedProject?.name ?? String(localized: "Todas las reuniones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
            .navigationSplitViewColumnWidth(min: 280, ideal: 360, max: 460)
        } detail: {
            if isShowingOrganizationWorkspace, let organization = selectedOrganization {
                OrganizationPeopleDirectory(organization: organization, project: nil)
                    .environmentObject(model)
                    .id(organization.id)
            } else if isShowingProjectWorkspace, let project = model.selectedProject {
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
        .sheet(item: $model.cloudShare) { presentation in
            CloudOrganizationShareView(presentation: presentation)
        }
        .sheet(item: $model.cloudJoin) { presentation in
            CloudOrganizationJoinView(presentation: presentation) { localID, matches, fieldMatches, preferLocalFields, resolvedFields in
                Task { await model.completeCloudJoin(presentation, localID: localID, matches: matches, fieldMatches: fieldMatches, preferLocalFields: preferLocalFields, resolvedFields: resolvedFields) }
            }
        }
        .sheet(item: $model.cloudConflict) { conflict in
            CloudConflictView(conflict: conflict) { useLocal in
                Task { await model.resolveCloudConflict(conflict, useLocal: useLocal) }
            }
        }
        .sheet(item: $sessionBeingRenamed) { session in
            RenameSessionSheet(session: session) { title in
                await model.rename(session, to: title)
            }
        }
        .sheet(isPresented: $isPresentingNewProject) {
            NewProjectSheet(organizations: model.organizations, sharedOrganizationIDs: Set(model.cloudOrganizations.map(\.organizationID))) { name, organizationName, organizationID in
                model.createProject(named: name, organizationName: organizationName, preferredOrganizationID: organizationID)
            }
        }
        .sheet(item: $projectBeingEdited) { project in
            EditProjectSheet(project: project, organizationName: model.organization(for: project)?.name ?? project.clientName ?? "", organizations: model.organizations, sharedOrganizationIDs: Set(model.cloudOrganizations.map(\.organizationID))) { name, organizationName, organizationID in
                model.updateProject(project, name: name, organizationName: organizationName, preferredOrganizationID: organizationID)
            }
        }
        .confirmationDialog(
            String(localized: "¿Eliminar este proyecto?", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
            isPresented: Binding(get: { projectPendingDeletion != nil }, set: { if !$0 { projectPendingDeletion = nil } }),
            presenting: projectPendingDeletion
        ) { project in
            Button(String(localized: "Eliminar proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .destructive) {
                Task { await model.deleteProject(project) }
            }
            Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .cancel) {}
        } message: { _ in
            Text(String(localized: "Las reuniones de este proyecto pasarán a Todas las reuniones. El audio, las transcripciones y los reportes se conservan.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        .confirmationDialog(
            String(localized: "¿Eliminar esta organización?", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
            isPresented: Binding(get: { organizationPendingDeletion != nil }, set: { if !$0 { organizationPendingDeletion = nil } }),
            presenting: organizationPendingDeletion
        ) { organization in
            Button(String(localized: "Eliminar organización", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .destructive) {
                model.deleteOrganization(organization.id)
                if selectedOrganizationID == organization.id {
                    selectedOrganizationID = nil
                    isShowingOrganizationWorkspace = false
                }
            }
            Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .cancel) {}
        } message: { organization in
            Text(model.cloudOrganizations.contains(where: { $0.organizationID == organization.id })
                 ? String(localized: "Esta organización está compartida. No se puede eliminar mientras el directorio siga disponible para las demás personas.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                 : String(localized: "Se eliminará el organigrama. Los proyectos quedarán sin organización y las reuniones no se borran.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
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
        .onChange(of: model.organizationToReveal) { _, organizationID in
            guard let organizationID else { return }
            Task { @MainActor in
                selectedOrganizationID = organizationID
                isShowingProjectWorkspace = false
                isShowingOrganizationWorkspace = true
                model.selection = nil
                model.selectedProjectID = nil
                model.organizationToReveal = nil
            }
        }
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
        if let organizationID = selectedOrganizationID {
            let ids = Set(model.projects.filter { $0.organizationID == organizationID }.map(\.id))
            return model.sessions.filter { ids.contains($0.projectID ?? MeetingProject.defaultID) }
        }
        guard let projectID = model.selectedProjectID else { return model.sessions }
        return model.sessions.filter { ($0.projectID ?? MeetingProject.defaultID) == projectID }
    }

    private var selectedOrganization: MeetingOrganization? {
        model.organizations.first { $0.id == selectedOrganizationID }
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
                isShowingOrganizationWorkspace = false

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
                selectedOrganizationID.map(ProjectSidebarSelection.organization) ?? model.selectedProjectID.map(ProjectSidebarSelection.project) ?? .allMeetings
            },
            set: { selection in
                guard let selection else { return }

                let projectID: UUID?
                switch selection {
                case .allMeetings:
                    projectID = nil
                case .project(let id):
                    projectID = id
                case .organization(let id):
                    isShowingProjectWorkspace = false
                    isShowingOrganizationWorkspace = true
                    Task { @MainActor in
                        selectedOrganizationID = id
                        model.selection = nil
                        model.selectedProjectID = nil
                    }
                    return
                }

                guard projectID != model.selectedProjectID || selectedOrganizationID != nil else { return }
                isShowingProjectWorkspace = false

                // Same as `sessionSelection`: the sidebar list writes this binding while SwiftUI
                // is still updating it, and publishing from there triggers "Publishing changes
                // from within view updates". Apply the change once that update has finished.
                Task { @MainActor in
                    selectedOrganizationID = nil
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
    case organization(UUID)
}

private struct ProjectSidebar: View {
    @Binding var selection: ProjectSidebarSelection?
    let projects: [MeetingProject]
    let organizations: [MeetingOrganization]
    let sharedOrganizationIDs: Set<UUID>
    let sessions: [MeetingSession]
    let createProject: () -> Void
    let editProject: (MeetingProject) -> Void
    let deleteProject: (MeetingProject) -> Void
    let deleteOrganization: (MeetingOrganization) -> Void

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
                    .contextMenu {
                        if !project.isDefault {
                            Button(String(localized: "Editar proyecto…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "pencil") {
                                editProject(project)
                            }
                            Button(String(localized: "Eliminar proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "trash", role: .destructive) {
                                deleteProject(project)
                            }
                        }
                    }
                }
            }
            Section(String(localized: "Organizaciones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                ForEach(organizations.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) { organization in
                    Label {
                        HStack {
                            Text(organization.name)
                            if organizations.filter({ $0.name.compare(organization.name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }).count > 1 {
                                Text(String(organization.id.uuidString.prefix(8))).font(.caption).foregroundStyle(.secondary)
                            }
                            if sharedOrganizationIDs.contains(organization.id) {
                                Image(systemName: "person.2.fill").foregroundStyle(.secondary)
                                    .help(String(localized: "Organización compartida", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            }
                        }
                    } icon: { Image(systemName: "building.2") }
                    .tag(ProjectSidebarSelection.organization(organization.id))
                    .contextMenu {
                        Button(String(localized: "Eliminar organización", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "trash", role: .destructive) {
                            deleteOrganization(organization)
                        }
                    }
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
                        if let organization = model.organization(for: project) {
                            Label(organization.name, systemImage: "building.2").font(.callout).foregroundStyle(.secondary)
                        } else if let clientName = project.clientName {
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
                case .people:
                    if let organization = model.organization(for: project) {
                        OrganizationPeopleDirectory(organization: organization, project: project)
                            .environmentObject(model)
                    } else {
                        ContentUnavailableView(String(localized: "Sin organización", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "building.2", description: Text(String(localized: "Asocia este proyecto a una organización para crear su organigrama.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)))
                    }
                case .questions:
                    ProjectQuestionsView(project: project)
                        .environmentObject(model)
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

private struct ProjectQuestionsView: View {
    @EnvironmentObject private var model: AppModel
    let project: MeetingProject
    @State private var question = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "Preguntar al proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.headline)
            Text(String(localized: "La respuesta usa las transcripciones originales de las reuniones del proyecto, no un resumen de resúmenes.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack {
                TextField(String(localized: "Pregunta sobre las reuniones de este proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $question)
                    .textFieldStyle(.roundedBorder)
                Button(String(localized: "Preguntar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                    let text = question
                    question = ""
                    Task { await model.askProjectQuestion(text, project: project) }
                }
                .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty || model.isAskingProjectQuestion)
            }
            if model.isAskingProjectQuestion { ProgressView().controlSize(.small) }
            if let answer = model.projectQuestionAnswer {
                Text(answer).textSelection(.enabled)
            }
            Spacer()
        }
        .padding(24)
    }
}

private enum ProjectWorkspacePage: String, CaseIterable, Identifiable {
    case current
    case history
    case people
    case questions

    var id: Self { self }
    var title: String {
        switch self {
        case .current: String(localized: "Contexto actual", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .history: String(localized: "Historial", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .people: String(localized: "Personas", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .questions: String(localized: "Preguntas", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }
    var symbol: String {
        switch self {
        case .current: "doc.text"
        case .history: "clock.arrow.circlepath"
        case .people: "person.3"
        case .questions: "questionmark.bubble"
        }
    }
}

private struct OrganizationPeopleDirectory: View {
    @EnvironmentObject private var model: AppModel
    let organization: MeetingOrganization
    let project: MeetingProject?
    @State private var personBeingEdited: OrganizationPerson?
    @State private var personPendingDeletion: OrganizationPerson?
    @State private var isCreatingPerson = false
    @State private var isAddingField = false
    @State private var isRenamingOrganization = false
    @State private var organizationName = ""

    private var directory: OrganizationDirectory? { model.organizationDirectories[organization.id] ?? OrganizationDirectory(id: organization.id) }

    private var people: [OrganizationPerson] { directory?.people ?? [] }
    @State private var showingChart = true
    private var visiblePeople: [OrganizationPerson] {
        guard let project else { return people }
        return people.filter { person in
            (person.projectIDs ?? []).contains(project.id) || sessions(for: person).contains { ($0.projectID ?? MeetingProject.defaultID) == project.id }
        }
    }

    private var orderedPeople: [(person: OrganizationPerson, depth: Int)] {
        let byManager = Dictionary(grouping: visiblePeople) { $0.managerID }
        var result: [(OrganizationPerson, Int)] = []
        var visited = Set<UUID>()
        func append(_ person: OrganizationPerson, depth: Int) {
            guard visited.insert(person.id).inserted else { return }
            result.append((person, depth))
            for child in (byManager[person.id] ?? []).sorted(by: { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) {
                append(child, depth: depth + 1)
            }
        }
        for root in (byManager[nil] ?? []).sorted(by: { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) {
            append(root, depth: 0)
        }
        for orphan in visiblePeople.sorted(by: { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) where !visited.contains(orphan.id) {
            append(orphan, depth: 0)
        }
        return result
    }

    private func sessions(for person: OrganizationPerson) -> [MeetingSession] {
        let projectIDs = Set(model.projects.filter { $0.organizationID == organization.id }.map(\.id))
        return model.sessions.filter { session in
            guard projectIDs.contains(session.projectID ?? MeetingProject.defaultID) else { return false }
            let links = model.participantLinks(for: session)
            if links.values.contains(person.id) { return true }
            return session.participants.contains { participant in
                participant.compare(person.name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
                    && !links.keys.contains { $0.compare(participant, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
            }
        }.sorted { $0.startedAt > $1.startedAt }
    }

    var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 14) {
                    if project == nil {
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(String(localized: "ORGANIZACIÓN", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                                    .font(.caption.weight(.semibold)).tracking(0.7).foregroundStyle(.secondary)
                                Text(organization.name).font(.title2.bold()).lineLimit(2)
                            }
                            Spacer(minLength: 8)
                            Button {
                                organizationName = organization.name
                                isRenamingOrganization = true
                            } label: {
                                Image(systemName: "pencil")
                            }
                            .help(String(localized: "Renombrar organización", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .accessibilityLabel(String(localized: "Renombrar organización", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .accessibilityIdentifier("renameOrganizationButton")
                            shareOrganizationButton
                        }
                    }
                    HStack(spacing: 10) {
                    Picker(String(localized: "Vista", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $showingChart) {
                        Text(String(localized: "Organigrama", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).tag(true)
                        Text(String(localized: "Lista", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).tag(false)
                    }.pickerStyle(.segmented).fixedSize()
                    Spacer(minLength: 4)
                    if project != nil { shareOrganizationButton }
                    if model.cloudOrganizations.contains(where: { $0.organizationID == organization.id }) {
                        Button {
                            Task { await model.syncCloudOrganization(organization.id, showConflict: true) }
                        } label: {
                            if model.cloudBusy.contains(organization.id) { ProgressView().controlSize(.small) }
                            else { Image(systemName: "arrow.triangle.2.circlepath") }
                        }
                        .help(String(localized: "Sincronizar organización", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .accessibilityLabel(String(localized: "Sincronizar organización", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .disabled(model.cloudBusy.contains(organization.id))
                    }
                    Button { isAddingField = true } label: { Image(systemName: "slider.horizontal.3") }
                        .help(String(localized: "Agregar campo personalizado", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .accessibilityLabel(String(localized: "Agregar campo personalizado", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    if !visiblePeople.isEmpty {
                        Button(String(localized: "Agregar persona", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "plus") { isCreatingPerson = true }
                            .buttonStyle(.borderedProminent)
                    }
                    }
                    if model.cloudOrganizations.contains(where: { $0.organizationID == organization.id }), model.cloudSyncIssues[organization.id] == nil {
                        Label(model.cloudBusy.contains(organization.id) ? String(localized: "Sincronizando…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Organización compartida", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "icloud")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 18)
                Divider()
                if let issue = model.cloudSyncIssues[organization.id] {
                    Label(issue, systemImage: "exclamationmark.icloud")
                        .font(.caption).foregroundStyle(.orange).padding(.horizontal, 18)
                }
                if model.cloudLegacyOrganizations.contains(organization.id) {
                    Label(String(localized: "Esta organización todavía contiene proyectos compartidos por una versión anterior. El propietario debe actualizar y sincronizar para retirarlos de iCloud.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "exclamationmark.icloud")
                        .font(.caption).foregroundStyle(.orange).padding(.horizontal, 18)
                }
                if visiblePeople.isEmpty {
                    ContentUnavailableView {
                        Label(String(localized: "Aún no hay personas", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "person.3")
                    } description: {
                        Text(String(localized: "Agrega una persona o vincula participantes desde una sesión.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    } actions: {
                        Button(String(localized: "Agregar persona", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "plus") { isCreatingPerson = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if showingChart {
                    ScrollView([.horizontal, .vertical]) {
                        VStack(alignment: .leading, spacing: 24) {
                            ForEach(visibleRoots) { person in
                                tree(person, visited: [])
                            }
                        }
                        .padding(24)
                    }
                } else {
                    List(orderedPeople, id: \.person.id) { row in
                        HStack(spacing: 12) {
                            Button { personBeingEdited = row.person } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "person.crop.circle.fill").font(.title2).foregroundStyle(QuipuStyle.accent)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(row.person.name).fontWeight(.semibold)
                                        Text([row.person.role, row.person.department].filter { !$0.isEmpty }.joined(separator: " · "))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .contextMenu { personContextMenu(row.person) }
                            .padding(.leading, CGFloat(row.depth) * 25)
                            Text(String(localized: "\(sessions(for: row.person).count) sesiones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                                .font(.caption).foregroundStyle(.secondary)
                            if let url = linkedInURL(row.person.linkedinURL) {
                                Link(destination: url) { Label("LinkedIn", systemImage: "arrow.up.right.square").labelStyle(.iconOnly) }
                                    .help(row.person.linkedinURL)
                            }
                        }
                    }
                    .listStyle(.inset)
                }
            }
            .alert(String(localized: "Renombrar organización", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), isPresented: $isRenamingOrganization) {
                TextField(String(localized: "Nombre de la organización", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $organizationName)
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .cancel) { }
                Button(String(localized: "Guardar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                    model.renameOrganization(organization.id, to: organizationName)
                }
            }
            .sheet(isPresented: $isCreatingPerson) {
                OrganizationPersonEditor(organizationID: organization.id, person: nil, people: people, projects: model.projects.filter { $0.organizationID == organization.id }, initialProjectID: project?.id, fields: directory?.customFields ?? []) { model.savePerson($0, in: organization.id) }
            }
            .sheet(item: $personBeingEdited) { person in
                OrganizationPersonEditor(
                    organizationID: organization.id,
                    person: person,
                    people: people,
                    projects: model.projects.filter { $0.organizationID == organization.id },
                    initialProjectID: nil,
                    fields: directory?.customFields ?? [],
                    savePerson: { model.savePerson($0, in: organization.id) },
                    deletePerson: { personPendingDeletion = person }
                )
            }
            .sheet(isPresented: $isAddingField) {
                CustomPersonFieldSheet(
                    fields: directory?.customFields ?? [],
                    add: { model.addCustomPersonField($0, to: organization.id) },
                    rename: { model.renameCustomPersonField($0, to: $1, in: organization.id) },
                    delete: { model.deleteCustomPersonField($0, in: organization.id) }
                )
            }
            .confirmationDialog(
                String(localized: "¿Eliminar a esta persona?", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                isPresented: Binding(get: { personPendingDeletion != nil }, set: { if !$0 { personPendingDeletion = nil } }),
                presenting: personPendingDeletion
            ) { person in
                Button(String(localized: "Eliminar persona", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .destructive) {
                    model.deletePerson(person.id, in: organization.id)
                }
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .cancel) {}
            } message: { person in
                Text(String(localized: "Se quitará a \(person.name) del organigrama. Las reuniones conservan el nombre del participante.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
            }
    }

    private func personContextMenu(_ person: OrganizationPerson) -> some View {
        Group {
            Button(String(localized: "Editar persona…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "pencil") {
                personBeingEdited = person
            }
            Button(String(localized: "Eliminar persona", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "trash", role: .destructive) {
                personPendingDeletion = person
            }
        }
    }

    private var shareOrganizationButton: some View {
        Button {
            Task { await model.shareOrganization(organization.id) }
        } label: {
            Label(model.cloudOrganizations.contains(where: { $0.organizationID == organization.id }) ? String(localized: "Compartida", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Compartir", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "person.badge.plus")
        }
        .help(String(localized: "Compartir o administrar el acceso a la organización", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        .accessibilityIdentifier("shareOrganizationButton")
        .disabled(model.cloudBusy.contains(organization.id))
    }

    private var visibleRoots: [OrganizationPerson] {
        let ids = Set(visiblePeople.map(\.id))
        return visiblePeople.filter { $0.managerID == nil || !ids.contains($0.managerID!) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func tree(_ person: OrganizationPerson, visited: Set<UUID>) -> AnyView {
        let children = visiblePeople.filter { $0.managerID == person.id && !visited.contains($0.id) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return AnyView(HStack(alignment: .center, spacing: 0) {
            Button { personBeingEdited = person } label: {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Image(systemName: "person.crop.circle.fill").font(.title2).foregroundStyle(QuipuStyle.accent)
                        Text(person.name).font(.headline).lineLimit(2)
                    }
                    if !person.role.isEmpty { Text(person.role).font(.callout) }
                    if !person.department.isEmpty { Text(person.department).font(.caption).foregroundStyle(.secondary) }
                    let count = sessions(for: person).count
                    if count > 0 {
                        Label(String(localized: "\(count) reuniones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "calendar")
                            .font(.caption2).foregroundStyle(.secondary).padding(.top, 3)
                    }
                }
                .frame(width: 175, alignment: .leading)
                .frame(minHeight: 56, alignment: .leading)
                .padding(12)
                .background(QuipuStyle.panel, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(QuipuStyle.accent.opacity(0.3)))
            }.buttonStyle(.plain)
            .contextMenu { personContextMenu(person) }
            if !children.isEmpty {
                Rectangle().fill(QuipuStyle.accent.opacity(0.5)).frame(width: 22, height: 1)
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(children) { child in
                        HStack(spacing: 0) {
                            Rectangle().fill(QuipuStyle.accent.opacity(0.5)).frame(width: 22, height: 1)
                            tree(child, visited: visited.union([person.id]))
                        }
                    }
                }
                .overlay(alignment: .leading) {
                    if children.count > 1 {
                        Rectangle().fill(QuipuStyle.accent.opacity(0.5)).frame(width: 1)
                            .padding(.vertical, 35)
                    }
                }
            }
        })
    }

    private func linkedInURL(_ rawValue: String) -> URL? {
        guard !rawValue.isEmpty else { return nil }
        let candidate = rawValue.contains("://") ? rawValue : "https://\(rawValue)"
        guard let url = URL(string: candidate), ["http", "https"].contains(url.scheme?.lowercased() ?? ""), url.host != nil else { return nil }
        return url
    }
}

private struct OrganizationPersonEditor: View {
    let organizationID: UUID
    let people: [OrganizationPerson]
    let projects: [MeetingProject]
    let fields: [PersonCustomField]
    let isNew: Bool
    let savePerson: (OrganizationPerson) -> Void
    var deletePerson: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var person: OrganizationPerson

    private var eligibleManagers: [OrganizationPerson] {
        people.filter { candidate in
            candidate.id != person.id && !managerChainContains(candidate, targetID: person.id, visited: [])
        }
    }

    private func managerChainContains(_ candidate: OrganizationPerson, targetID: UUID, visited: Set<UUID>) -> Bool {
        if candidate.id == targetID { return true }
        guard !visited.contains(candidate.id), let managerID = candidate.managerID,
              let manager = people.first(where: { $0.id == managerID }) else { return false }
        return managerChainContains(manager, targetID: targetID, visited: visited.union([candidate.id]))
    }

    init(organizationID: UUID, person: OrganizationPerson?, people: [OrganizationPerson], projects: [MeetingProject], initialProjectID: UUID?, fields: [PersonCustomField], savePerson: @escaping (OrganizationPerson) -> Void, deletePerson: (() -> Void)? = nil) {
        self.organizationID = organizationID
        self.people = people
        self.projects = projects
        self.fields = fields
        self.isNew = person == nil
        self.savePerson = savePerson
        self.deletePerson = deletePerson
        _person = State(initialValue: person ?? OrganizationPerson(name: "", projectIDs: initialProjectID.map { [$0] }))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(String(localized: isNew ? "Nueva persona" : "Perfil de persona", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title2.bold())
            Form {
                TextField(String(localized: "Nombre", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $person.name)
                TextField(String(localized: "Cargo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $person.role)
                TextField(String(localized: "Área o departamento", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $person.department)
                TextField(String(localized: "Correo electrónico", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: Binding(get: { person.email ?? "" }, set: { person.email = $0.isEmpty ? nil : $0 }))
                TextField("LinkedIn URL", text: $person.linkedinURL)
                if !projects.isEmpty {
                    Section(String(localized: "Proyectos", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                        ForEach(projects) { project in
                            Toggle(project.name, isOn: Binding(get: { (person.projectIDs ?? []).contains(project.id) }, set: { enabled in
                                var ids = person.projectIDs ?? []
                                ids.removeAll { $0 == project.id }
                                if enabled { ids.append(project.id) }
                                person.projectIDs = ids
                            }))
                        }
                    }
                }
                Picker(String(localized: "Reporta a", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $person.managerID) {
                    Text(String(localized: "Sin relación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).tag(Optional<UUID>.none)
                    ForEach(eligibleManagers) { candidate in
                        Text(candidate.name).tag(Optional(candidate.id))
                    }
                }
                ForEach(fields) { field in
                    TextField(field.name, text: Binding(get: { person.customValues[field.id, default: ""] }, set: { person.customValues[field.id] = $0 }))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(localized: "Notas", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    TextEditor(text: $person.notes).frame(minHeight: 70)
                }
            }
            HStack {
                if !isNew, let deletePerson {
                    Button(String(localized: "Eliminar persona", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .destructive) {
                        dismiss()
                        deletePerson()
                    }
                }
                Spacer()
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { dismiss() }
                Button(String(localized: "Guardar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                    savePerson(person)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled(person.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 510, height: 600)
    }
}

private struct CustomPersonFieldSheet: View {
    let fields: [PersonCustomField]
    let add: (String) -> Void
    let rename: (UUID, String) -> Void
    let delete: (UUID) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var fieldBeingRenamed: PersonCustomField?
    @State private var renamedField = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(String(localized: "Campos personalizados", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title2.bold())
            Text(String(localized: "El campo aparecerá en todos los perfiles de esta organización.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).foregroundStyle(.secondary)
            if !fields.isEmpty {
                ForEach(fields) { field in
                    HStack {
                        Text(field.name)
                        Spacer()
                        Button(String(localized: "Renombrar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                            fieldBeingRenamed = field
                            renamedField = field.name
                        }
                        .buttonStyle(.borderless)
                        Button(String(localized: "Eliminar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .destructive) {
                            delete(field.id)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            TextField(String(localized: "Nombre del campo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $name)
            HStack {
                Spacer()
                Button(String(localized: "Cerrar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { dismiss() }
                Button(String(localized: "Agregar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                    add(name)
                    name = ""
                }
                .buttonStyle(.borderedProminent).disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(22).frame(width: 420)
        .alert(String(localized: "Renombrar campo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), isPresented: Binding(get: { fieldBeingRenamed != nil }, set: { if !$0 { fieldBeingRenamed = nil } })) {
            TextField(String(localized: "Nombre del campo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $renamedField)
            Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .cancel) { fieldBeingRenamed = nil }
            Button(String(localized: "Guardar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                if let fieldBeingRenamed { rename(fieldBeingRenamed.id, renamedField) }
                fieldBeingRenamed = nil
            }
        }
    }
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
    let organizations: [MeetingOrganization]
    let sharedOrganizationIDs: Set<UUID>
    let create: (String, String?, UUID?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var organizationName = ""
    @State private var selectedOrganizationID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(String(localized: "Nuevo proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title2.bold())
            Text(String(localized: "Agrupa las llamadas de un mismo cliente, equipo o iniciativa.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .foregroundStyle(.secondary)
            TextField(String(localized: "Nombre del proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $name)
                .onSubmit(save)
            HStack {
                TextField(String(localized: "Organización (opcional)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $organizationName)
                    .onSubmit(save)
                    .onChange(of: organizationName) { _, value in
                        if let selectedOrganizationID, organizations.first(where: { $0.id == selectedOrganizationID })?.name != value {
                            self.selectedOrganizationID = nil
                        }
                    }
                if !organizations.isEmpty {
                    Menu {
                        Button(String(localized: "Sin organización", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { organizationName = ""; selectedOrganizationID = nil }
                        Divider()
                        ForEach(organizations.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) { organization in
                            Button {
                                organizationName = organization.name
                                selectedOrganizationID = organization.id
                            } label: {
                                let title = organizations.filter { $0.name.compare(organization.name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }.count > 1
                                    ? "\(organization.name) · \(organization.id.uuidString.prefix(8))" : organization.name
                                if sharedOrganizationIDs.contains(organization.id) {
                                    Label(title, systemImage: "person.2.fill")
                                } else {
                                    Text(title)
                                }
                            }
                        }
                    } label: { Image(systemName: "chevron.down.circle") }
                        .menuStyle(.borderlessButton).fixedSize()
                        .help(String(localized: "Elegir una organización existente", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                }
            }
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
        create(name, organizationName, selectedOrganizationID)
        dismiss()
    }
}

private struct EditProjectSheet: View {
    let project: MeetingProject
    let organizations: [MeetingOrganization]
    let sharedOrganizationIDs: Set<UUID>
    let saveProject: (String, String?, UUID?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var organizationName: String
    @State private var selectedOrganizationID: UUID?

    init(project: MeetingProject, organizationName: String, organizations: [MeetingOrganization], sharedOrganizationIDs: Set<UUID>, saveProject: @escaping (String, String?, UUID?) -> Void) {
        self.project = project
        self.organizations = organizations
        self.sharedOrganizationIDs = sharedOrganizationIDs
        self.saveProject = saveProject
        _name = State(initialValue: project.name)
        _organizationName = State(initialValue: organizationName)
        _selectedOrganizationID = State(initialValue: project.organizationID)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(String(localized: "Editar proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title2.bold())
            TextField(String(localized: "Nombre del proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $name)
                .onSubmit(save)
            HStack {
                TextField(String(localized: "Organización (opcional)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $organizationName)
                    .onSubmit(save)
                    .onChange(of: organizationName) { _, value in
                        if let selectedOrganizationID, organizations.first(where: { $0.id == selectedOrganizationID })?.name != value {
                            self.selectedOrganizationID = nil
                        }
                    }
                if !organizations.isEmpty {
                    Menu {
                        Button(String(localized: "Sin organización", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { organizationName = ""; selectedOrganizationID = nil }
                        Divider()
                        ForEach(organizations.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) { organization in
                            Button {
                                organizationName = organization.name
                                selectedOrganizationID = organization.id
                            } label: {
                                let title = organizations.filter { $0.name.compare(organization.name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }.count > 1
                                    ? "\(organization.name) · \(organization.id.uuidString.prefix(8))" : organization.name
                                if sharedOrganizationIDs.contains(organization.id) {
                                    Label(title, systemImage: "person.2.fill")
                                } else {
                                    Text(title)
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "chevron.down.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help(String(localized: "Elegir una organización existente", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                }
            }
            Text(String(localized: "Elige una organización existente o escribe un nombre nuevo.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .font(.caption).foregroundStyle(.secondary)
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
        saveProject(name, organizationName, selectedOrganizationID)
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
                    Text(String(localized: "Grabación en curso. Avisa a las personas presentes.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .font(.caption)
                        .foregroundStyle(.red)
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
