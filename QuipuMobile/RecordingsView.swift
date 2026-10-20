import SwiftUI

struct RecordingsView: View {
    @EnvironmentObject private var model: MobileModel
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppLanguage.preferenceKey) private var language = AppLanguage.defaultLanguage.rawValue
    @State private var isPresentingSetup = false
    @State private var sessionToDelete: MeetingSession?

    var body: some View {
        NavigationStack {
            List {
                if !model.isICloudAvailable {
                    Section {
                        Label(String(localized: "iCloud no está disponible. Las grabaciones se quedan en este iPhone hasta que inicies sesión y actives iCloud Drive para Quipu.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "exclamationmark.icloud")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Section {
                    ForEach(model.sessions) { session in
                        RecordingRow(
                            session: session,
                            isCurrent: session.id == model.currentSessionID,
                            syncState: model.syncStates[session.id]
                        )
                        .swipeActions {
                            if session.id != model.currentSessionID {
                                Button(String(localized: "Eliminar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "trash") { sessionToDelete = session }
                                    .tint(.red)
                            }
                        }
                    }
                } footer: {
                    if !model.sessions.isEmpty {
                        Text(String(localized: "La transcripción y los reportes se generan en Quipu para Mac.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    }
                }
            }
            .overlay {
                if model.sessions.isEmpty {
                    ContentUnavailableView(
                        String(localized: "Sin grabaciones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                        systemImage: "waveform",
                        description: Text(String(localized: "Graba una reunión aquí y procésala después en Quipu para Mac.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    )
                }
            }
            .navigationTitle("Quipu")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker(String(localized: "Idioma", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $language) {
                            ForEach(AppLanguage.allCases) { option in
                                Text(option.name).tag(option.rawValue)
                            }
                        }
                    } label: {
                        Label(String(localized: "Idioma", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "globe")
                    }
                }
            }
            .refreshable { await model.sync() }
            .safeAreaInset(edge: .bottom) {
                RecorderBar(isPresentingSetup: $isPresentingSetup)
            }
        }
        .sheet(isPresented: $isPresentingSetup) {
            StartRecordingSheet()
        }
        .confirmationDialog(
            String(localized: "¿Eliminar esta grabación?", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
            isPresented: Binding(get: { sessionToDelete != nil }, set: { if !$0 { sessionToDelete = nil } }),
            titleVisibility: .visible,
            presenting: sessionToDelete
        ) { session in
            Button(String(localized: "Eliminar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .destructive) {
                Task { await model.delete(session) }
            }
        } message: { session in
            Text(model.syncStates[session.id] == .delivered
                 ? String(localized: "Se borrará de este iPhone. La copia de la Mac no cambia.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                 : String(localized: "La Mac todavía no la ha recibido: el audio se perderá.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        .alert("Quipu", isPresented: Binding(get: { model.alertMessage != nil }, set: { if !$0 { model.alertMessage = nil } })) {
            Button(String(localized: "Aceptar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .cancel) {}
        } message: {
            Text(model.alertMessage ?? "")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await model.sync() } }
        }
    }
}

private struct RecordingRow: View {
    let session: MeetingSession
    let isCurrent: Bool
    let syncState: MobileModel.SyncState?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(session.title)
                .font(.headline)
            if isCurrent {
                Label(String(localized: "Grabando", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "record.circle")
                    .font(.subheadline)
                    .foregroundStyle(.red)
            } else {
                Text(String(localized: "\(session.startedAt.appFormatted(date: .abbreviated, time: .shortened)) · \(Duration.seconds(session.duration).formatted(.time(pattern: .hourMinuteSecond)))", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let syncState {
                    Label(syncState.label, systemImage: syncState.symbol)
                        .font(.footnote)
                        .foregroundStyle(syncState == .delivered ? .green : .secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

private struct RecorderBar: View {
    @EnvironmentObject private var model: MobileModel
    @Binding var isPresentingSetup: Bool

    var body: some View {
        Group {
            if let startedAt = model.recordingStartedAt {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(timerInterval: startedAt...Date.distantFuture, countsDown: false)
                            .font(.title2.monospacedDigit().weight(.semibold))
                        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
                            ProgressView(value: Double(model.microphoneLevel))
                                .tint(model.isMuted ? .secondary : .green)
                        }
                    }
                    Button(model.isMuted ? String(localized: "Activar micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Silenciar micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: model.isMuted ? "mic.slash.fill" : "mic.fill") {
                        Task { await model.toggleMute() }
                    }
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .frame(width: 44, height: 44)
                    Button(String(localized: "Detener", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "stop.fill") {
                        Task { await model.stop() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                }
            } else {
                Button {
                    isPresentingSetup = true
                } label: {
                    Label(String(localized: "Nueva grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "record.circle")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(model.isStarting)
            }
        }
        .padding()
        .background(.bar)
    }
}

private struct StartRecordingSheet: View {
    @EnvironmentObject private var model: MobileModel
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var participants = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "Título (opcional)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $title)
                    TextField(String(localized: "Participantes, separados por comas", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $participants)
                } footer: {
                    Text(String(localized: "Avisa a los participantes de que la reunión se va a grabar. El iPhone solo capta lo que oye su micrófono.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                }
            }
            .navigationTitle(String(localized: "Nueva grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Grabar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                        let names = participants
                            .split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespaces) }
                            .filter { !$0.isEmpty }
                        dismiss()
                        Task { await model.start(title: title, participants: names) }
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
