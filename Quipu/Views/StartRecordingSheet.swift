import AppKit
import CoreGraphics
import SwiftUI

struct StartRecordingSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var title = ""
    @State private var participants = ""
    @State private var consentConfirmed = false
    @State private var showsSetupDetails = false
    @State private var options = RecordingOptions()
    @AppStorage("settingsSection") private var settingsSection = "transcription"
    @AppStorage("hasSeenRecordingSetupGuide") private var hasSeenRecordingSetupGuide = false
    @State private var microphoneGranted = false
    @State private var systemAudioGranted = false
    @State private var showsScreenPermissionPrompt = false

    var body: some View {
        VStack(spacing: 0) {
            RecordingSheetHeader()
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(24)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !hasSeenRecordingSetupGuide {
                        FirstRecordingGuide {
                            hasSeenRecordingSetupGuide = true
                        }
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(String(localized: "Título (opcional)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.caption.weight(.medium))
                            TextField(String(localized: "Ej. Reunión de equipo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $title)
                                .accessibilityIdentifier("recordingTitle")
                                .accessibilityLabel(String(localized: "Título (opcional)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text(String(localized: "Participantes, separados por comas", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.caption.weight(.medium))
                            TextField(String(localized: "Ej. Ana, Luis", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $participants)
                                .accessibilityLabel(String(localized: "Participantes, separados por comas", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        }
                        Picker(String(localized: "Proyecto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $projectID) {
                            ForEach(model.projects) { project in
                                Text(project.name).tag(project.id)
                            }
                        }

                        Divider()
                        VStack(alignment: .leading, spacing: 12) {
                            Text(String(localized: "Transcripción para esta grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.headline)
                            Picker(String(localized: "Motor final", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $options.transcriptionProvider) {
                                ForEach(TranscriptionProvider.batchProviders) { provider in
                                    Text(provider.batchModelName).tag(provider)
                                }
                            }
                            Picker(String(localized: "Idioma", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $options.transcriptionLanguage) {
                                ForEach(TranscriptionLanguage.allCases) { language in
                                    Text(language.name).tag(language)
                                }
                            }
                            Toggle(String(localized: "Transcribir en vivo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), isOn: liveEnabled)
                            if options.liveTranscriptionProvider != nil {
                                Picker(String(localized: "Motor en vivo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $options.liveTranscriptionProvider) {
                                    ForEach(TranscriptionProvider.liveProviders) { provider in
                                        Text(provider.liveModelName ?? provider.batchModelName).tag(Optional(provider))
                                    }
                                }
                                Picker(String(localized: "Al detener", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $options.liveTranscriptFinalization) {
                                    ForEach(LiveTranscriptFinalization.allCases) { option in
                                        Text(option.name).tag(option)
                                    }
                                }
                            }
                            Text(transcriptionNotice)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(String(localized: "Se parte de tus ajustes. Los cambios aquí solo se aplican a esta grabación.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .textFieldStyle(.roundedBorder)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(QuipuStyle.panel, in: RoundedRectangle(cornerRadius: 12))
                    .disabled(model.phase == .preparing)

                    RecordingReadinessBanner(
                        hasSetupIssue: hasSetupIssue,
                        needsPermissions: !microphoneGranted || !systemAudioGranted,
                        needsTranscription: !transcriptionReady,
                        needsAnalysis: !analysisReady
                    )

                    DisclosureGroup(
                        String(localized: "Configuración y permisos", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                        isExpanded: $showsSetupDetails
                    ) {
                        VStack(spacing: 12) {
                            PermissionsSummary(microphoneGranted: microphoneGranted, systemAudioGranted: systemAudioGranted)
                            RuntimeSummary(options: options).environmentObject(model)
                            if !transcriptionReady {
                                SettingsLink { Text(String(localized: "Configure transcription", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) }
                                    .simultaneousGesture(TapGesture().onEnded { settingsSection = "transcription" })
                            }
                            if !analysisReady {
                                SettingsLink { Text(String(localized: "Configure reports", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) }
                                    .simultaneousGesture(TapGesture().onEnded { settingsSection = "generativeAI" })
                            }
                        }
                    }

                }
                .padding(.horizontal, 24)
                .padding(.bottom, 20)
            }
            .clipped()

            Divider()
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: $consentConfirmed) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(String(localized: "Confirmo que avisaré a los participantes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).fontWeight(.medium)
                        Text(String(localized: "Obtén el consentimiento de todas las personas antes de grabar.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(String(localized: "Durante la grabación Quipu muestra un aviso visible. El tono de inicio es opcional en Ajustes.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .toggleStyle(.checkbox)
                .accessibilityIdentifier("recordingConsent")

                if model.phase == .preparing {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(model.processingStage?.label ?? String(localized: "Solicitando permisos…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .font(.callout)
                    }
                    .foregroundStyle(.secondary)
                }

                HStack {
                    Toggle(String(localized: "Conservar audio al terminar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), isOn: $options.keepAudioAfterProcessing)
                        .toggleStyle(.checkbox)
                    Spacer()
                    Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { dismiss() }
                        .accessibilityIdentifier("cancelRecording")
                        .disabled(model.phase == .preparing)
                    Button(String(localized: "Iniciar grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                        refreshPermissions()
                        // macOS shows its screen-recording prompt without waiting for an answer, and a
                        // grant only takes effect after Quipu relaunches. Ask before recording instead of
                        // silently starting with the microphone alone.
                        if systemAudioGranted {
                            beginRecording()
                        } else {
                            showsScreenPermissionPrompt = true
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("startRecording")
                    .disabled(!consentConfirmed || model.phase == .preparing)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(24)
        }
        .background(QuipuStyle.surface)
        .tint(QuipuStyle.accent)
        .frame(width: 620)
        .frame(height: 760)
        .onAppear {
            projectID = model.selectedProjectID ?? MeetingProject.defaultID
            options = model.defaultRecordingOptions
            refreshPermissions()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshPermissions() }
        }
        .alert(String(localized: "Falta el permiso de Grabación de pantalla", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), isPresented: $showsScreenPermissionPrompt) {
            Button(String(localized: "Abrir Ajustes del Sistema", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                // Registers Quipu in the Screen Recording list so the user can switch it on.
                _ = CGRequestScreenCaptureAccess()
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                    NSWorkspace.shared.open(url)
                }
            }
            Button(String(localized: "Grabar solo micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { beginRecording() }
            Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .cancel) {}
        } message: {
            Text(String(localized: "Sin este permiso Quipu solo grabará tu micrófono, no el audio de la llamada. Actívalo en Ajustes del Sistema y luego cierra y vuelve a abrir Quipu para que el cambio surta efecto.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
    }

    private func beginRecording() {
        let people = participants.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        Task {
            await model.startRecording(title: title, participants: people, projectID: projectID, options: options)
            if model.isRecording {
                hasSeenRecordingSetupGuide = true
                dismiss()
            }
        }
    }

    @State private var projectID = MeetingProject.defaultID

    private var hasSetupIssue: Bool {
        !microphoneGranted ||
        !systemAudioGranted ||
        !transcriptionReady ||
        !analysisReady
    }

    private func refreshPermissions() {
        microphoneGranted = model.microphonePermissionGranted
        systemAudioGranted = model.screenPermissionGranted
    }

    private var liveEnabled: Binding<Bool> {
        Binding(
            get: { options.liveTranscriptionProvider != nil },
            set: { options.liveTranscriptionProvider = $0 ? (model.liveTranscriptionProvider ?? TranscriptionProvider.liveProviders.first) : nil }
        )
    }

    private var transcriptionNotice: String {
        if let live = options.liveTranscriptionProvider {
            let notice = live.isCloud
                ? String(localized: "El audio se envía a \(live.vendorName) mientras grabas. Si la transcripción queda incompleta, se usa el motor final.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                : String(localized: "La transcripción en vivo se hace en esta Mac. Si queda incompleta, se usa el motor final.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            if options.transcriptionProvider.isCloud {
                return notice + " " + String(localized: "Al usar el motor final, el audio guardado se enviará a \(options.transcriptionProvider.vendorName).", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            }
            return notice
        }
        return options.transcriptionProvider.isCloud
            ? String(localized: "Al procesar, el audio se enviará a \(options.transcriptionProvider.vendorName).", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            : String(localized: "El audio se guarda en esta Mac. Podrás transcribirlo con el motor local cuando decidas procesarlo.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
    }

    private var transcriptionReady: Bool {
        model.transcriptionIsReady(for: options.transcriptionProvider, language: options.transcriptionLanguage) &&
            (options.liveTranscriptionProvider.map { model.liveTranscriptionIsReady(for: $0, language: options.transcriptionLanguage) } ?? true)
    }

    private var analysisReady: Bool {
        model.runtimeStatus.state(for: model.analysisProvider, configuration: model.customCLIConfiguration) == .ready
    }


}

private struct FirstRecordingGuide: View {
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "Prepara tu primera grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .font(.headline)
                .accessibilityIdentifier("firstRecordingGuide")
            Label(String(localized: "Permite el micrófono o el audio del sistema; basta con una fuente para grabar.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "1.circle")
            Label(String(localized: "Elige un motor local o en la nube. Puedes configurarlo después de grabar.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "2.circle")
            Label(String(localized: "Los reportes son opcionales y pueden configurarse más adelante.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "3.circle")
            HStack {
                SettingsLink {
                    Text(String(localized: "Abrir Ajustes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                }
                .accessibilityIdentifier("openRecordingSettings")
                Spacer()
                Button(String(localized: "Entendido", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: dismiss)
                    .accessibilityIdentifier("dismissRecordingGuide")
            }
        }
        .font(.callout)
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
    }
}

#Preview("First recording guide") {
    FirstRecordingGuide { }
        .padding()
        .frame(width: 620)
}

private struct RecordingReadinessBanner: View {
    let hasSetupIssue: Bool
    let needsPermissions: Bool
    let needsTranscription: Bool
    let needsAnalysis: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(
                needsPermissions ? String(localized: "Hay elementos por revisar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Todo listo para grabar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                systemImage: needsPermissions ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
            )
            .font(.callout.weight(.semibold))
            .foregroundStyle(needsPermissions ? .orange : .green)

            if hasSetupIssue {
                VStack(alignment: .leading, spacing: 4) {
                    if needsPermissions {
                        Label(String(localized: "Revisa los permisos de audio. Necesitas al menos una fuente para grabar.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "hand.raised")
                    }
                    if needsTranscription {
                        Label(String(localized: "Revisa los motores y las claves de transcripción seleccionados.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "waveform")
                    }
                    if needsAnalysis {
                        Label(String(localized: "Conecta el proveedor de IA para generar reportes.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "sparkles")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            } else {
                Text(String(localized: "El audio se guardará localmente y podrás procesarlo al terminar.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            hasSetupIssue ? Color.orange.opacity(0.08) : Color.green.opacity(0.08),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
    }
}

private struct RecordingSheetHeader: View {
    var body: some View {
        HStack {
            Image(systemName: "waveform.circle.fill")
                .font(.system(size: 34))
                .foregroundStyle(QuipuStyle.accent)
            VStack(alignment: .leading) {
                Text(String(localized: "Nueva grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title2.bold())
                Text(String(localized: "Elige cómo transcribir esta reunión antes de comenzar.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct RuntimeSummary: View {
    @EnvironmentObject private var model: AppModel
    let options: RecordingOptions

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                statusRow(String(localized: "Motor final", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), detail: options.transcriptionProvider.batchModelName, ready: model.transcriptionIsReady(for: options.transcriptionProvider, language: options.transcriptionLanguage))
                Spacer()
                Button {
                    Task { await model.refreshRuntimeStatus() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help(String(localized: "Volver a comprobar motores locales", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
            }
            statusRow(String(localized: "Reporte", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), detail: analysisDetail, ready: analysisReady)
            if let live = options.liveTranscriptionProvider {
                statusRow(String(localized: "En vivo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), detail: live.liveModelName ?? live.batchModelName, ready: model.liveTranscriptionIsReady(for: live, language: options.transcriptionLanguage))
            }
            if !model.transcriptionIsReady(for: options.transcriptionProvider, language: options.transcriptionLanguage) {
                Text(String(localized: "Puedes grabar. Antes de transcribir, configura el motor final en Ajustes → Transcripción.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
            if !analysisReady {
                Text(String(localized: "El proveedor seleccionado no está disponible. El audio podrá guardarse, pero el reporte requerirá iniciar sesión en la IA elegida.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
        }
        .quipuCard()
    }

    private func statusRow(_ title: String, detail: String, ready: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: ready ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(ready ? .green : .orange)
            Text(title).font(.caption.bold())
            Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    private var analysisReady: Bool {
        model.runtimeStatus.state(for: model.analysisProvider, configuration: model.customCLIConfiguration) == .ready
    }

    private var analysisDetail: String {
        let adapter = ProviderCatalog.analysisAdapter(for: model.analysisProvider)
        guard let diagnostics = adapter.cliDiagnostics else {
            return model.analysisProvider == .custom
                ? (model.customCLIConfiguration.validationMessage ?? String(localized: "CLI personalizado configurado", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                : model.analysisProvider.name
        }
        return providerDetail(
            adapter.state(model.runtimeStatus, model.customCLIConfiguration),
            ready: diagnostics.readyDescription,
            login: String(localized: "ejecuta ‘\(diagnostics.loginCommand)’", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
            missing: String(localized: "\(model.analysisProvider.name) no instalado", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        )
    }

    private func providerDetail(
        _ state: LocalRuntimeStatus.AIProviderState,
        ready: String,
        login: String,
        missing: String
    ) -> String {
        switch state {
        case .checking: String(localized: "comprobando…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .missing: missing
        case .loggedOut: login
        case .unavailable(let detail): String(localized: "no se pudo ejecutar: \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .ready: ready
        }
    }
}

private struct PermissionsSummary: View {
    let microphoneGranted: Bool
    let systemAudioGranted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "Fuentes de audio", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.caption.bold())
            PermissionRow(
                name: String(localized: "Micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                detail: String(localized: "Graba tu voz y los sonidos que lleguen a tu micrófono.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                granted: microphoneGranted,
                icon: "mic",
                settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
            )
            PermissionRow(
                name: String(localized: "Audio del sistema", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                detail: String(localized: "Graba el audio de las apps y llamadas en tu Mac.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                granted: systemAudioGranted,
                icon: "display",
                settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
            )
        }
        .quipuCard()
    }
}

private struct PermissionRow: View {
    let name: String
    let detail: String
    let granted: Bool
    let icon: String
    let settingsURL: String
    var requestAccess: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: granted ? "checkmark.circle.fill" : icon)
                .foregroundStyle(granted ? .green : .secondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.caption.weight(.medium))
                Text(granted ? String(localized: "Permitido · \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Se solicitará al iniciar · \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !granted {
                Button(String(localized: "Ajustes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                    requestAccess?()
                    guard let url = URL(string: settingsURL) else { return }
                    NSWorkspace.shared.open(url)
                }
                .controlSize(.small)
            }
        }
    }
}
