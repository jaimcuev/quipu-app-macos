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

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                RecordingPrivacyBanner()
                HStack(spacing: 10) {
                    Text("Mostrar")
                        .fixedSize()
                        .layoutPriority(1)
                    Picker("Mostrar", selection: $filter) {
                        ForEach(SessionFilter.allCases) { filter in
                            Text("\(filter.title) (\(filter.count(in: model.sessions)))").tag(filter)
                        }
                    }
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)

                List(filteredSessions, selection: sessionSelection) { session in
                    SessionRow(session: session)
                        .tag(session.id)
                        .contextMenu {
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
                .overlay {
                    if filteredSessions.isEmpty {
                        if searchText.isEmpty {
                            if #available(macOS 14.0, *) {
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
                                EmptyStateView(
                                    title: "Sin reuniones",
                                    systemImage: "waveform.badge.mic",
                                    message: "Tus grabaciones aparecerán aquí y permanecerán en esta Mac."
                                )
                            }
                        } else if #available(macOS 14.0, *) {
                            ContentUnavailableView.search(text: searchText)
                        } else {
                            EmptyStateView(
                                title: "No hay resultados",
                                systemImage: "magnifyingglass",
                                message: "Prueba con otro título, participante o fragmento de transcripción."
                            )
                        }
                    }
                }
                .id(filter)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .layoutPriority(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .navigationTitle("Quipu")
            .navigationSplitViewColumnWidth(min: 250, ideal: 310)
        } detail: {
            if let session = model.selectedSession {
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
                    captureSilenceWarning: model.captureSilenceWarning,
                    startRecording: { model.isPresentingRecordingSetup = true },
                    stopRecording: { Task { await model.stopRecording() } },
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
        .task(id: model.sessions) {
            searchIndex = Self.buildSearchIndex(model.sessions)
        }
    }

    private var filteredSessions: [MeetingSession] {
        model.sessions.filter { session in
            filter.includes(session.status) && (
                searchText.isEmpty ||
                (searchIndex[session.id] ?? session.title).localizedCaseInsensitiveContains(searchText)
            )
        }
    }

    /// Precomputed per-session search haystack (title + participants + transcript text),
    /// rebuilt only when the session list changes instead of on every keystroke/render.
    private static func buildSearchIndex(_ sessions: [MeetingSession]) -> [UUID: String] {
        Dictionary(uniqueKeysWithValues: sessions.map { session in
            let haystack = ([session.title] + session.participants + [session.transcript?.plainText ?? ""])
                .joined(separator: "\n")
            return (session.id, haystack)
        })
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

                // A selection-backed AppKit list can write its binding while SwiftUI is
                // still reconciling the detail column. Defer the observable-object
                // mutation until that update has completed.
                Task { @MainActor in
                    model.selection = selection
                }
            }
        )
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

private struct RecordingControl: View {
    let phase: AppModel.RecordingPhase
    @ObservedObject var elapsedTimer: RecordingElapsedTimer
    let processingStage: ProcessingStage?
    let captureSilenceWarning: String?
    let startRecording: () -> Void
    let stopRecording: () -> Void
    let cancelProcessing: () -> Void

    var body: some View {
        Group {
            switch phase {
            case .recording:
                VStack(alignment: .trailing, spacing: 4) {
                    Button(action: stopRecording) {
                        Label("Detener \(elapsedTimer.value.clock)", systemImage: "stop.circle.fill")
                            .foregroundStyle(.red)
                    }
                    if let captureSilenceWarning {
                        Label(captureSilenceWarning, systemImage: "exclamationmark.triangle")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .frame(maxWidth: 320, alignment: .trailing)
                            .multilineTextAlignment(.trailing)
                    }
                }
                .help("Detener y guardar la grabación; podrás procesarla cuando quieras")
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
                if #available(macOS 26.0, *) {
                    Button(action: startRecording) {
                        Label("Nueva grabación", systemImage: "record.circle")
                    }
                    .buttonStyle(.glassProminent)
                    .help("Iniciar una nueva grabación")
                    .keyboardShortcut("n", modifiers: .command)
                } else {
                    Button(action: startRecording) {
                        Label("Nueva grabación", systemImage: "record.circle")
                    }
                    .buttonStyle(.borderedProminent)
                    .help("Iniciar una nueva grabación")
                    .keyboardShortcut("n", modifiers: .command)
                }
            }
        }
        .animation(.default, value: phase)
    }
}

private struct SessionRow: View {
    let session: MeetingSession

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 6, height: 6)
                Text(session.title).font(.headline).lineLimit(1)
            }
            HStack {
                Text(session.startedAt, format: .dateTime.day().month(.abbreviated).hour().minute())
                Spacer()
                Text(session.duration.clock)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            if session.status != .completed {
                Label(session.status.label, systemImage: statusIcon)
                    .font(.caption2)
                    .foregroundStyle(statusColor)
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
