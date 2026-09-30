import AppKit
import SwiftUI

struct PreferencesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selection = SettingsSection.general

    var body: some View {
        HStack(spacing: 0) {
            SettingsSidebar(selection: $selection)
                .frame(width: 200)

            Divider()

            VStack(spacing: 0) {
                HStack {
                    Text(selection.title)
                        .font(.title2.bold())
                    Spacer()
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)

                Divider()

                Group {
                    switch selection {
                    case .general:
                        GeneralSettingsView()
                    case .permissions:
                        PermissionsSettingsView()
                    case .templates:
                        ReportTemplatesSettingsView()
                    }
                }
                .environmentObject(model)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 900, idealWidth: 960, minHeight: 640, idealHeight: 720)
    }
}

/// Fixed, non-collapsible sidebar for the settings window — a `NavigationSplitView`
/// sidebar would add macOS's automatic collapse toggle, which has no purpose here.
private struct SettingsSidebar: View {
    @Binding var selection: SettingsSection

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(SettingsSection.allCases) { section in
                Button {
                    selection = section
                } label: {
                    HStack(spacing: 8) {
                        SettingsIconBadge(systemImage: section.systemImage, tint: section.tint)
                        Text(section.title)
                            .foregroundStyle(.primary)
                        Spacer()
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(
                        selection == section ? Color.accentColor.opacity(0.18) : .clear,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.top, 18)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(.thinMaterial)
    }
}

private enum SettingsSection: String, CaseIterable, Identifiable {
    case general
    case permissions
    case templates

    var id: Self { self }

    var title: String {
        switch self {
        case .general: "General"
        case .permissions: "Permisos"
        case .templates: "Plantillas"
        }
    }

    var systemImage: String {
        switch self {
        case .general: "gearshape.fill"
        case .permissions: "hand.raised.fill"
        case .templates: "doc.text.fill"
        }
    }

    var tint: Color {
        switch self {
        case .general: .gray
        case .permissions: .green
        case .templates: .blue
        }
    }
}

/// Small colored rounded-square icon badge, matching macOS System Settings' sidebar style.
private struct SettingsIconBadge: View {
    let systemImage: String
    let tint: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(tint.gradient)
            .frame(width: 22, height: 22)
            .overlay {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
            }
    }
}

/// A titled card used to group related controls on a settings page.
private struct SettingsGroup<Content: View, Trailing: View>: View {
    let title: String
    let systemImage: String
    let tint: Color
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    init(
        title: String,
        systemImage: String,
        tint: Color,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() },
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                SettingsIconBadge(systemImage: systemImage, tint: tint)
                Text(title).font(.headline)
                Spacer()
                trailing()
            }
            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(.separator.opacity(0.5), lineWidth: 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct GeneralSettingsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                SettingsGroup(title: "Privacidad y almacenamiento", systemImage: "lock.shield.fill", tint: .green) {
                    Toggle("Conservar audio después de procesar", isOn: $model.keepAudioAfterProcessing)
                    Text("Al desactivar esta opción, Quipu elimina los archivos de audio al finalizar el procesamiento. Los reportes y la transcripción se conservan en esta Mac.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                SettingsGroup(title: "Motor de reportes", systemImage: "sparkles", tint: .purple) {
                    LabeledContent("Proveedor") {
                        Picker("Proveedor", selection: $model.analysisProvider) {
                            ForEach(MeetingAnalysisProvider.allCases) { provider in
                                Text(provider.name).tag(provider)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                    Text("Quipu requiere que el proveedor elegido esté instalado y autenticado para generar reportes.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                SettingsGroup(
                    title: "Estado de IA y motores",
                    systemImage: "cpu.fill",
                    tint: .orange,
                    trailing: {
                        Button {
                            Task { await model.refreshRuntimeStatus() }
                        } label: {
                            Label("Comprobar", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.borderless)
                        .font(.callout)
                    }
                ) {
                    VStack(spacing: 4) {
                        SimpleStatusRow(
                            name: "Transcripción local (Whisper)",
                            ready: model.runtimeStatus.whisperReady
                        )
                        Divider().padding(.leading, 26)
                        SimpleStatusRow(
                            name: "Identificación de hablantes (pyannote)",
                            ready: model.runtimeStatus.diarizationReady
                        )
                        Divider().padding(.leading, 26)
                        ProviderStatusRow(
                            name: "Codex CLI",
                            state: model.runtimeStatus.codex,
                            path: model.runtimeStatus.codexExecutablePath,
                            loginCommand: "codex login"
                        )
                        Divider().padding(.leading, 26)
                        ProviderStatusRow(
                            name: "Claude CLI",
                            state: model.runtimeStatus.claude,
                            path: model.runtimeStatus.claudeExecutablePath,
                            loginCommand: "claude auth login"
                        )
                        Divider().padding(.leading, 26)
                        ProviderStatusRow(
                            name: "IBM Bob CLI",
                            state: model.runtimeStatus.bob,
                            path: model.runtimeStatus.bobExecutablePath,
                            loginCommand: "bob --accept-license"
                        )
                    }
                }

                if needsLocalSetup {
                    LocalSetupGuide(
                        needsWhisper: !model.runtimeStatus.whisperReady,
                        needsDiarization: !model.runtimeStatus.diarizationReady
                    )
                }

                SettingsGroup(title: "IBM Bob CLI", systemImage: "key.fill", tint: .indigo) {
                    BobAPIKeyField()
                }

                SettingsGroup(title: "Hugging Face", systemImage: "person.2.fill", tint: .teal) {
                    Text("Necesario solo para descargar el modelo de identificación de hablantes (pyannote) la primera vez. La diarización en sí corre 100% local en esta Mac.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    HFTokenField()
                }
            }
            .padding(24)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
    }

    private var needsLocalSetup: Bool {
        !model.runtimeStatus.whisperReady || !model.runtimeStatus.diarizationReady
    }
}

/// Shows only when a local engine needs attention, so the normal settings view stays focused.
private struct LocalSetupGuide: View {
    let needsWhisper: Bool
    let needsDiarization: Bool
    @State private var copied = false

    var body: some View {
        SettingsGroup(title: "Configurar esta Mac", systemImage: "wrench.and.screwdriver.fill", tint: .orange) {
            Text("Quipu no instala software en segundo plano. Copia una guía para configurarlo en Terminal o pégala en tu IA de confianza.")
                .font(.callout)
                .foregroundStyle(.secondary)

            if needsWhisper {
                setupItem(
                    title: "Transcripción local",
                    detail: "Necesitas Whisper y un modelo una sola vez. Sin ellos puedes grabar, pero no transcribir."
                )
            }

            if needsDiarization {
                if needsWhisper { Divider() }
                setupItem(
                    title: "Identificación de hablantes",
                    detail: "Es opcional. Requiere un entorno local de pyannote, una cuenta de Hugging Face y aceptar la licencia del modelo."
                )
            }

            HStack {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(setupGuide, forType: .string)
                    copied = true
                } label: {
                    Label(copied ? "Guía copiada" : "Copiar guía de instalación", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.borderedProminent)

                Spacer()

                Text("No compartas tu token de Hugging Face.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func setupItem(title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(.orange)
                .frame(width: 16)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).fontWeight(.medium)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var setupGuide: String {
        var sections = ["""
        Ayúdame a configurar Quipu en mi Mac. Explícame cada paso antes de que yo ejecute comandos y no cambies otras configuraciones de mi equipo.
        """]

        if needsWhisper {
            sections.append("""
            Para la transcripción local, instalar whisper.cpp con Homebrew y descargar el modelo multilingüe en esta ruta:

            brew install whisper-cpp
            mkdir -p "$HOME/Library/Application Support/Quipu/Models"
            curl -L 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.bin' -o "$HOME/Library/Application Support/Quipu/Models/ggml-small.bin"
            """)
        }

        if needsDiarization {
            sections.append("""
            Para la identificación local de hablantes (opcional), primero debo aceptar la licencia de pyannote/speaker-diarization-3.1 en Hugging Face. Después ayúdame a crear el entorno virtual de Quipu en "$HOME/Library/Application Support/Quipu/pyannote-venv", instalar pyannote.audio y guardar mi token de Hugging Face únicamente en el campo de Ajustes de Quipu. No me pidas que pegue el token aquí.
            """)
        }

        sections.append("Al terminar, indícame cómo verificar cada componente en Quipu → Ajustes → General.")
        return sections.joined(separator: "\n\n")
    }
}

private struct PermissionsSettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var microphoneGranted = false
    @State private var screenCaptureGranted = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                SettingsGroup(
                    title: "Permisos de captura",
                    systemImage: "hand.raised.fill",
                    tint: .green,
                    trailing: {
                        Button {
                            refreshPermissionStatus()
                        } label: {
                            Label("Actualizar", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.borderless)
                        .font(.callout)
                    }
                ) {
                    Text("Consulta qué puede usar Quipu en esta Mac o cambia los permisos cuando lo necesites. Los cambios se hacen en Ajustes del Sistema de macOS.")
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    PermissionSettingsRow(
                        title: "Micrófono",
                        detail: "Permite grabar tu voz y el sonido que llegue a tu micrófono.",
                        isGranted: microphoneGranted,
                        settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
                    )

                    Divider()

                    PermissionSettingsRow(
                        title: "Grabación de pantalla",
                        detail: "Permite capturar el audio de las apps y llamadas en tu Mac.",
                        isGranted: screenCaptureGranted,
                        settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
                    )
                }

                SettingsGroup(title: "Desactivar permisos", systemImage: "pause.circle.fill", tint: .orange) {
                    Text("Para quitar un permiso temporalmente, abre Gestionar en la fila correspondiente y desactiva Quipu. Vuelve a activarlo allí cuando quieras grabar otra vez.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(24)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .onAppear(perform: refreshPermissionStatus)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshPermissionStatus()
        }
    }

    private func refreshPermissionStatus() {
        microphoneGranted = model.microphonePermissionGranted
        screenCaptureGranted = model.screenPermissionGranted
    }
}

private struct PermissionSettingsRow: View {
    let title: String
    let detail: String
    let isGranted: Bool
    let settingsURL: String

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: isGranted ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.title3)
                .foregroundStyle(isGranted ? .green : .orange)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(title).fontWeight(.medium)
                Text(isGranted ? "Permitido · \(detail)" : "No permitido · \(detail)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 12)

            Button("Gestionar") {
                guard let url = URL(string: settingsURL) else { return }
                NSWorkspace.shared.open(url)
            }
            .controlSize(.small)
        }
    }
}

private struct ReportTemplatesSettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selectedTemplateID: UUID? = ReportTemplate.general.id
    @State private var editingTemplate: ReportTemplate?

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                List(model.reportTemplates, selection: $selectedTemplateID) { template in
                    HStack(spacing: 10) {
                        SettingsIconBadge(
                            systemImage: template.isBuiltIn ? "lock.fill" : "doc.text.fill",
                            tint: template.isBuiltIn ? .gray : .blue
                        )
                        VStack(alignment: .leading, spacing: 2) {
                            Text(template.name).fontWeight(.medium)
                            Text(template.isBuiltIn ? "Incluida" : "Personalizada")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tag(template.id)
                    .padding(.vertical, 4)
                }
                Divider()
                Button {
                    editingTemplate = ReportTemplate(name: "", instructions: "")
                } label: {
                    Label("Nueva plantilla", systemImage: "plus")
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .padding(12)
            }
            .frame(minWidth: 220, idealWidth: 250, maxWidth: 300)

            if let template = selectedTemplate {
                TemplateDetailView(
                    template: template,
                    edit: { editingTemplate = template },
                    duplicate: { duplicate(template) },
                    delete: { delete(template) }
                )
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "doc.text")
                        .font(.system(size: 34))
                        .foregroundStyle(.secondary)
                    Text("Selecciona una plantilla").font(.headline)
                    Text("Aquí podrás revisar sus instrucciones y usarla como referencia.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .sheet(item: $editingTemplate) { template in
            ReportTemplateEditor(template: template) { value in
                model.saveReportTemplate(value)
                selectedTemplateID = value.id
                editingTemplate = nil
            }
        }
    }

    private var selectedTemplate: ReportTemplate? {
        model.reportTemplates.first { $0.id == selectedTemplateID }
    }

    private func duplicate(_ template: ReportTemplate) {
        editingTemplate = ReportTemplate(
            name: "Copia de \(template.name)",
            instructions: template.instructions,
            sections: template.sections
        )
    }

    private func delete(_ template: ReportTemplate) {
        model.deleteReportTemplate(template)
        selectedTemplateID = ReportTemplate.general.id
    }
}

private struct TemplateDetailView: View {
    let template: ReportTemplate
    let edit: () -> Void
    let duplicate: () -> Void
    let delete: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(template.name).font(.title2.bold())
                        Label(
                            template.isBuiltIn ? "Plantilla incluida · Solo lectura" : "Plantilla personalizada",
                            systemImage: template.isBuiltIn ? "lock.fill" : "pencil"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Duplicar", action: duplicate)
                    if !template.isBuiltIn {
                        Button("Editar", action: edit)
                        Button("Eliminar", role: .destructive, action: delete)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Instrucciones").font(.headline)
                    Text(template.instructions)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .quipuCard()
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Secciones del reporte").font(.headline)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(template.sections) { section in
                            HStack {
                                Text(section.title)
                                Spacer()
                                Text(section.kind == .text ? "Texto" : "Lista")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .quipuCard()
                }

                if template.isBuiltIn {
                    Label(
                        "Duplica esta plantilla para usarla como base sin modificar la versión incluida.",
                        systemImage: "lightbulb"
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(28)
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
    }
}

private struct ReportTemplateEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var template: ReportTemplate
    let save: (ReportTemplate) -> Void

    init(template: ReportTemplate, save: @escaping (ReportTemplate) -> Void) {
        _template = State(initialValue: template)
        self.save = save
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(template.name.isEmpty ? "Nueva plantilla" : "Editar plantilla")
                .font(.title2.bold())
            Form {
                TextField("Nombre", text: $template.name)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Instrucciones")
                    TextEditor(text: $template.instructions)
                        .font(.body)
                        .frame(minHeight: 150)
                        .overlay {
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(.separator, lineWidth: 1)
                        }
                    Text("Describe el enfoque, la audiencia y la información que debe priorizar el reporte.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Secciones del reporte")
                        Spacer()
                        Button {
                            addSection()
                        } label: {
                            Label("Agregar sección", systemImage: "plus")
                        }
                        .buttonStyle(.borderless)
                    }
                    ForEach($template.sections) { $section in
                        HStack(spacing: 8) {
                            TextField("Título de la sección", text: $section.title)
                            Picker("", selection: $section.kind) {
                                Text("Texto").tag(ReportSectionKind.text)
                                Text("Lista").tag(ReportSectionKind.list)
                            }
                            .labelsHidden()
                            .frame(width: 90)
                            Button(role: .destructive) {
                                template.sections.removeAll { $0.id == section.id }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .disabled(template.sections.count <= 1)
                        }
                    }
                    Text("Cada sección se le pide al modelo con este título, como texto libre o como lista de viñetas.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }
                Button("Guardar") { save(template) }
                    .buttonStyle(.borderedProminent)
                    .disabled(
                        template.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        template.instructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                        template.sections.isEmpty ||
                        template.sections.contains { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                    )
            }
        }
        .padding(24)
        .frame(width: 640, height: 620)
    }

    private func addSection() {
        let key = ReportSectionSpec.uniqueKey(from: "Nueva sección", excluding: Set(template.sections.map(\.key)))
        template.sections.append(ReportSectionSpec(key: key, title: "Nueva sección", kind: .list))
    }
}

private struct BobAPIKeyField: View {
    @State private var input: String = ""
    @State private var isConfigured = RuntimeDiagnosticsService.bobAPIKey() != nil
    @State private var isEditing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if isConfigured && !isEditing {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.system(size: 14))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("API key")
                        Text("Configurada · Necesaria para generar reportes con IBM Bob CLI")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Reemplazar") { isEditing = true }
                        .buttonStyle(.borderless)
                    Button("Eliminar", role: .destructive) {
                        KeychainService().removeValue(forAccount: RuntimeDiagnosticsService.bobAPIKeyAccount)
                        isConfigured = false
                    }
                    .buttonStyle(.borderless)
                }
            } else {
                Text("API key")
                HStack(spacing: 8) {
                    SecureField("Pega tu API key de IBM Bob CLI", text: $input)
                        .textFieldStyle(.roundedBorder)
                    Button("Guardar") {
                        KeychainService().set(input, forAccount: RuntimeDiagnosticsService.bobAPIKeyAccount)
                        input = ""
                        isConfigured = true
                        isEditing = false
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(input.isEmpty)
                    if isEditing {
                        Button("Cancelar") { isEditing = false }
                            .buttonStyle(.borderless)
                    }
                }
                Text("Necesaria para generar reportes con IBM Bob CLI. Se guarda de forma segura en el llavero de macOS.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct HFTokenField: View {
    @State private var input: String = ""
    @State private var isConfigured = RuntimeDiagnosticsService.hfToken() != nil
    @State private var isEditing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if isConfigured && !isEditing {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.system(size: 14))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Access token")
                        Text("Configurado · Necesario para descargar el modelo de diarización")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Reemplazar") { isEditing = true }
                        .buttonStyle(.borderless)
                    Button("Eliminar", role: .destructive) {
                        KeychainService().removeValue(forAccount: RuntimeDiagnosticsService.hfTokenAccount)
                        isConfigured = false
                    }
                    .buttonStyle(.borderless)
                }
            } else {
                Text("Access token")
                HStack(spacing: 8) {
                    SecureField("Pega tu token de Hugging Face (hf_...)", text: $input)
                        .textFieldStyle(.roundedBorder)
                    Button("Guardar") {
                        KeychainService().set(input, forAccount: RuntimeDiagnosticsService.hfTokenAccount)
                        input = ""
                        isConfigured = true
                        isEditing = false
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(input.isEmpty)
                    if isEditing {
                        Button("Cancelar") { isEditing = false }
                            .buttonStyle(.borderless)
                    }
                }
                Text("Requiere haber aceptado la licencia de pyannote/speaker-diarization-3.1 en huggingface.co. Se guarda de forma segura en el llavero de macOS.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Compact readiness row for local components without a login flow (e.g. Whisper).
private struct SimpleStatusRow: View {
    let name: String
    let ready: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: ready ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(ready ? .green : .orange)
                .font(.system(size: 14))
                .frame(width: 16)
            Text(name)
            Spacer()
            Text(ready ? "Lista" : "Requiere configuración")
                .font(.caption.weight(.medium))
                .foregroundStyle(ready ? .green : .secondary)
        }
        .padding(.vertical, 9)
    }
}

private struct ProviderStatusRow: View {
    let name: String
    let state: LocalRuntimeStatus.AIProviderState
    let path: String?
    let loginCommand: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: state == .ready ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(state == .ready ? .green : .orange)
                .font(.system(size: 14))
                .frame(width: 16)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                if state == .loggedOut {
                    Text(loginCommand)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                } else if case .unavailable(let detail) = state {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                } else if state == .ready, let path {
                    Text(path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer()

            Text(status)
                .font(.caption.weight(.medium))
                .foregroundStyle(state == .ready ? .green : .secondary)
        }
        .padding(.vertical, 9)
    }

    private var status: String {
        switch state {
        case .checking: "Comprobando…"
        case .missing: "No instalado"
        case .loggedOut: "Falta iniciar sesión"
        case .unavailable: "No se pudo ejecutar"
        case .ready: "Disponible"
        }
    }
}
