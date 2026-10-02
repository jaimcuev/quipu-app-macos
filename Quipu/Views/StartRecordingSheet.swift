import AppKit
import SwiftUI

struct StartRecordingSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var participants = ""
    @State private var consentConfirmed = false
    @State private var showsSetupDetails = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            RecordingSheetHeader()

            Form {
                TextField("Título (opcional)", text: $title)
                TextField("Participantes, separados por comas", text: $participants)
                Picker("Proyecto", selection: $projectID) {
                    ForEach(model.projects) { project in
                        Text(project.name).tag(project.id)
                    }
                }
            }
            .formStyle(.grouped)

            RecordingReadinessBanner(
                hasSetupIssue: hasSetupIssue,
                needsPermissions: !model.microphonePermissionGranted || !model.screenPermissionGranted,
                needsTranscription: !model.runtimeStatus.whisperReady,
                needsAnalysis: !analysisReady
            )

            DisclosureGroup(
                "Configuración y permisos",
                isExpanded: setupDetailsBinding
            ) {
                VStack(spacing: 12) {
                    PermissionsSummary().environmentObject(model)
                    RuntimeSummary().environmentObject(model)
                }
                .padding(.top, 8)
            }

            Toggle(isOn: $consentConfirmed) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Confirmo que avisaré a los participantes").fontWeight(.medium)
                    Text("Obtén el consentimiento de todas las personas antes de grabar.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.checkbox)

            if !consentConfirmed {
                Text("Marca la confirmación para continuar.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if model.phase == .preparing {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(model.processingStage?.label ?? "Solicitando permisos…")
                        .font(.callout)
                }
                .foregroundStyle(.secondary)
            }

            HStack {
                Toggle("Conservar audio al terminar", isOn: $model.keepAudioAfterProcessing)
                    .toggleStyle(.checkbox)
                Spacer()
                Button("Cancelar") { dismiss() }
                    .disabled(model.phase == .preparing)
                Button("Iniciar grabación") {
                    let people = participants.split(separator: ",")
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                    Task {
                        await model.startRecording(title: title, participants: people, projectID: projectID)
                        if model.isRecording { dismiss() }
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!consentConfirmed || model.phase == .preparing)
            }
        }
        .padding(24)
        .frame(width: 540)
        .onAppear {
            projectID = model.selectedProjectID ?? MeetingProject.defaultID
        }
    }

    @State private var projectID = MeetingProject.defaultID

    private var hasSetupIssue: Bool {
        !model.microphonePermissionGranted ||
        !model.screenPermissionGranted ||
        !model.runtimeStatus.whisperReady ||
        !analysisReady
    }

    private var analysisReady: Bool {
        switch model.analysisProvider {
        case .codex: model.runtimeStatus.codex == .ready
        case .claude: model.runtimeStatus.claude == .ready
        case .bob: model.runtimeStatus.bob == .ready
        }
    }

    private var setupDetailsBinding: Binding<Bool> {
        Binding(
            get: { hasSetupIssue || showsSetupDetails },
            set: { showsSetupDetails = $0 }
        )
    }
}

private struct RecordingReadinessBanner: View {
    let hasSetupIssue: Bool
    let needsPermissions: Bool
    let needsTranscription: Bool
    let needsAnalysis: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(
                hasSetupIssue ? "Hay elementos por revisar" : "Todo listo para grabar",
                systemImage: hasSetupIssue ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
            )
            .font(.callout.weight(.semibold))
            .foregroundStyle(hasSetupIssue ? .orange : .green)

            if hasSetupIssue {
                VStack(alignment: .leading, spacing: 4) {
                    if needsPermissions {
                        Label("Concede acceso al micrófono y a la grabación de pantalla.", systemImage: "hand.raised")
                    }
                    if needsTranscription {
                        Label("Instala la transcripción local para procesar el audio.", systemImage: "waveform")
                    }
                    if needsAnalysis {
                        Label("Conecta el proveedor de IA para generar reportes.", systemImage: "sparkles")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            } else {
                Text("El audio se guardará localmente y podrás procesarlo al terminar.")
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
                .foregroundStyle(.tint)
            VStack(alignment: .leading) {
                Text("Nueva grabación").font(.title2.bold())
                Text("El audio se transcribe en esta Mac; el reporte puede usar la IA elegida.")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct RuntimeSummary: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                statusRow("Transcripción", detail: whisperDetail, ready: model.runtimeStatus.whisperReady)
                Spacer()
                Button {
                    Task { await model.refreshRuntimeStatus() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Volver a comprobar motores locales")
            }
            statusRow("Reporte", detail: analysisDetail, ready: analysisReady)
            if !model.runtimeStatus.whisperReady {
                Text("Puedes grabar, pero el procesamiento no podrá completar la transcripción hasta instalar whisper.cpp y un modelo local.")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
            if !analysisReady {
                Text("El proveedor seleccionado no está disponible. El audio podrá guardarse, pero el reporte requerirá iniciar sesión en la IA elegida.")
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

    private var whisperDetail: String {
        guard model.runtimeStatus.whisperExecutablePath != nil else { return "whisper.cpp no instalado" }
        guard let size = model.runtimeStatus.whisperModelSize else { return "modelo no encontrado" }
        if size <= 100_000_000 { return "modelo descargándose" }
        let modelSize = ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
        return model.runtimeStatus.whisperVADModelPath == nil ? modelSize : "\(modelSize) · detección de voz"
    }

    private var analysisReady: Bool {
        switch model.analysisProvider {
        case .codex: model.runtimeStatus.codex == .ready
        case .claude: model.runtimeStatus.claude == .ready
        case .bob: model.runtimeStatus.bob == .ready
        }
    }

    private var analysisDetail: String {
        switch model.analysisProvider {
        case .codex:
            return providerDetail(
                model.runtimeStatus.codex,
                ready: "Codex · gpt-5.6-luna · esfuerzo bajo",
                login: "ejecuta ‘codex login’",
                missing: "Codex CLI no instalado"
            )
        case .claude:
            return providerDetail(
                model.runtimeStatus.claude,
                ready: "Claude CLI · esfuerzo bajo",
                login: "ejecuta ‘claude auth login’",
                missing: "Claude CLI no instalado"
            )
        case .bob:
            return providerDetail(
                model.runtimeStatus.bob,
                ready: "IBM Bob CLI",
                login: "ejecuta ‘bob --accept-license’",
                missing: "IBM Bob CLI no instalado"
            )
        }
    }

    private func providerDetail(
        _ state: LocalRuntimeStatus.AIProviderState,
        ready: String,
        login: String,
        missing: String
    ) -> String {
        switch state {
        case .checking: "comprobando…"
        case .missing: missing
        case .loggedOut: login
        case .unavailable(let detail): "no se pudo ejecutar: \(detail)"
        case .ready: ready
        }
    }
}

private struct PermissionsSummary: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Fuentes de audio").font(.caption.bold())
            PermissionRow(
                name: "Micrófono",
                detail: "Graba tu voz y los sonidos que lleguen a tu micrófono.",
                granted: model.microphonePermissionGranted,
                icon: "mic",
                settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
            )
            PermissionRow(
                name: "Audio del sistema",
                detail: "Graba el audio de las apps y llamadas en tu Mac.",
                granted: model.screenPermissionGranted,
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
                Text(granted ? "Permitido · \(detail)" : "Se solicitará al iniciar · \(detail)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !granted {
                Button("Ajustes") {
                    requestAccess?()
                    guard let url = URL(string: settingsURL) else { return }
                    NSWorkspace.shared.open(url)
                }
                .controlSize(.small)
            }
        }
    }
}
