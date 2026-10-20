import AppKit
import SwiftUI

struct PreferencesView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage("settingsSection") private var selection = SettingsSection.transcription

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
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
                .padding(.vertical, 16)

                Divider()

                Group {
                    switch selection {
                    case .language:
                        LanguageSettingsView()
                    case .generativeAI:
                        GenerativeAISettingsView()
                    case .transcription:
                        TranscriptionSettingsView()
                    case .permissions:
                        PermissionsSettingsView()
                    case .templates:
                        ReportTemplatesSettingsView()
                    }
                }
                .environmentObject(model)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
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
    case language
    case transcription
    case generativeAI
    case permissions
    case templates

    var id: Self { self }

    var title: String {
        switch self {
        case .language: String(localized: "Idioma", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .generativeAI: String(localized: "IA generativa", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .transcription: String(localized: "Transcripción", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .permissions: String(localized: "Permisos", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .templates: String(localized: "Plantillas", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }

    var systemImage: String {
        switch self {
        case .language: "globe"
        case .generativeAI: "sparkles"
        case .transcription: "waveform"
        case .permissions: "hand.raised.fill"
        case .templates: "doc.text.fill"
        }
    }

    var tint: Color {
        switch self {
        case .language: .teal
        case .generativeAI: .purple
        case .transcription: .red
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

private struct LanguageSettingsView: View {
    @AppStorage(AppLanguage.preferenceKey) private var language = AppLanguage.defaultLanguage.rawValue

    var body: some View {
        ScrollView {
            SettingsGroup(title: String(localized: "Idioma de la interfaz", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "globe", tint: .teal) {
                Picker(String(localized: "Idioma", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $language) {
                    ForEach(AppLanguage.allCases) { option in
                        Text(option.name).tag(option.rawValue)
                    }
                }
                .pickerStyle(.menu)
                Text(String(localized: "El cambio se aplica inmediatamente a ventanas, menús y mensajes de Quipu.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text(String(localized: "El idioma del audio se elige en Transcripción. Los títulos, las transcripciones, las plantillas y los reportes existentes conservan su contenido.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .padding(24)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
    }
}

private struct GenerativeAISettingsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text(String(localized: "Elige la IA para reportes, consultas en vivo y contexto de proyectos. La transcripción de audio se configura en Transcripción.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                SettingsGroup(title: String(localized: "Motor de reportes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "sparkles", tint: .purple) {
                    LabeledContent(String(localized: "Proveedor", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                        Picker(String(localized: "Proveedor", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $model.analysisProvider) {
                            ForEach(MeetingAnalysisProvider.allCases) { provider in
                                Text(provider.name).tag(provider)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                    Text(String(localized: "Quipu requiere que el proveedor elegido esté instalado y autenticado para generar reportes.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                SettingsGroup(
                    title: String(localized: "Proveedores conectados", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                    systemImage: "terminal.fill",
                    tint: .purple,
                    trailing: {
                        Button(String(localized: "Comprobar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { Task { await model.refreshRuntimeStatus() } }
                            .buttonStyle(.borderless)
                    }
                ) {
                    VStack(spacing: 4) {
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
                    Text(String(localized: "Codex y Claude usan la sesión de sus CLI. IBM Bob requiere una API key, que puedes guardar abajo.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                SettingsGroup(title: "IBM Bob CLI", systemImage: "key.fill", tint: .indigo) {
                    BobAPIKeyField()
                }

                CustomCLISettingsFields()
            }
            .padding(24)
            .frame(maxWidth: 640, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
    }
}

private struct CustomCLISettingsFields: View {
    @EnvironmentObject private var model: AppModel
    @State private var expanded = false

    var body: some View {
        SettingsGroup(title: String(localized: "CLI personalizado", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "terminal.fill", tint: .gray) {
            DisclosureGroup(String(localized: "Configuración avanzada", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        TextField(String(localized: "Ruta del ejecutable", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $model.customCLIConfiguration.executablePath)
                            .textFieldStyle(.roundedBorder)
                        Button(String(localized: "Elegir…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { chooseExecutable() }
                    }
                    Text(String(localized: "Argumentos · uno por línea", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.callout)
                    TextEditor(text: $model.customCLIConfiguration.argumentsText)
                        .font(.system(.caption, design: .monospaced))
                        .frame(height: 80)
                        .border(.separator)
                    Text(String(localized: "El programa recibe el texto y el esquema del reporte por la entrada estándar y debe responder únicamente con JSON por la salida estándar. Cada línea se pasa como un argumento literal. Usa un CLI ya autenticado o un adaptador propio.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let message = model.customCLIConfiguration.validationMessage {
                        Label(message, systemImage: "info.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Label(String(localized: "Ejecutable encontrado · la conexión se verificará al generar un reporte", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "checkmark.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 10)
            }
            .onAppear { expanded = model.analysisProvider == .custom }
        }
    }

    private func chooseExecutable() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "Elige el CLI o adaptador que generará los reportes.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        if panel.runModal() == .OK, let url = panel.url {
            model.customCLIConfiguration.executablePath = url.path
        }
    }
}

/// Shows only when a local engine needs attention, so the normal settings view stays focused.
private struct LocalSetupGuide: View {
    let needsWhisper: Bool
    let needsDiarization: Bool
    @State private var copied = false

    var body: some View {
        SettingsGroup(title: String(localized: "Configurar esta Mac", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "wrench.and.screwdriver.fill", tint: .orange) {
            Text(String(localized: "Quipu no instala software en segundo plano. Copia una guía para configurarlo en Terminal o pégala en tu IA de confianza.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .font(.callout)
                .foregroundStyle(.secondary)

            if needsWhisper {
                setupItem(
                    title: String(localized: "Transcripción local", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                    detail: String(localized: "Necesitas Whisper y un modelo una sola vez. Sin ellos puedes grabar, pero no transcribir.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                )
            }

            if needsDiarization {
                if needsWhisper { Divider() }
                setupItem(
                    title: String(localized: "Identificación de hablantes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                    detail: String(localized: "Es opcional. Requiere un entorno local de pyannote, una cuenta de Hugging Face y aceptar la licencia del modelo.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                )
            }

            HStack {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(setupGuide, forType: .string)
                    copied = true
                } label: {
                    Label(copied ? String(localized: "Guía copiada", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Copiar guía de instalación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.borderedProminent)

                Spacer()

                Text(String(localized: "No compartas tu token de Hugging Face.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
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
        var sections = [String(localized: """
        Ayúdame a configurar Quipu en mi Mac. Explícame cada paso antes de que yo ejecute comandos y no cambies otras configuraciones de mi equipo.
        """, bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)]

        if needsWhisper {
            sections.append(String(localized: """
            Para la transcripción local, instalar whisper.cpp con Homebrew y descargar el modelo multilingüe en esta ruta:

            brew install whisper-cpp
            mkdir -p "$HOME/Library/Application Support/Quipu/Models"
            curl -L 'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.bin' -o "$HOME/Library/Application Support/Quipu/Models/ggml-small.bin"
            """, bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }

        if needsDiarization {
            sections.append(String(localized: """
            Para la identificación local de hablantes (opcional), primero debo aceptar la licencia de pyannote/speaker-diarization-3.1 en Hugging Face. Después ayúdame a crear el entorno virtual de Quipu en "$HOME/Library/Application Support/Quipu/pyannote-venv", instalar pyannote.audio y guardar mi token de Hugging Face únicamente en el campo de Ajustes de Quipu. No me pidas que pegue el token aquí.
            """, bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }

        sections.append(String(localized: "Al terminar, indícame cómo verificar cada componente en Quipu → Ajustes → Transcripción.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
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
                    title: String(localized: "Permisos de captura", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                    systemImage: "hand.raised.fill",
                    tint: .green,
                    trailing: {
                        Button {
                            refreshPermissionStatus()
                        } label: {
                            Label(String(localized: "Actualizar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.borderless)
                        .font(.callout)
                    }
                ) {
                    Text(String(localized: "Consulta qué puede usar Quipu en esta Mac o cambia los permisos cuando lo necesites. Los cambios se hacen en Ajustes del Sistema de macOS.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .font(.callout)
                        .foregroundStyle(.secondary)

                    PermissionSettingsRow(
                        title: String(localized: "Micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                        detail: String(localized: "Permite grabar tu voz y el sonido que llegue a tu micrófono.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                        isGranted: microphoneGranted,
                        settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
                    )

                    Divider()

                    PermissionSettingsRow(
                        title: String(localized: "Grabación de pantalla", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                        detail: String(localized: "Permite capturar el audio de las apps y llamadas en tu Mac.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                        isGranted: screenCaptureGranted,
                        settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
                    )
                }

                SettingsGroup(title: String(localized: "Desactivar permisos", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "pause.circle.fill", tint: .orange) {
                    Text(String(localized: "Para quitar un permiso temporalmente, abre Gestionar en la fila correspondiente y desactiva Quipu. Vuelve a activarlo allí cuando quieras grabar otra vez.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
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
                Text(isGranted ? String(localized: "Permitido · \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "No permitido · \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 12)

            Button(String(localized: "Gestionar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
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
                            Text(template.isBuiltIn ? String(localized: "Incluida", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Personalizada", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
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
                    Label(String(localized: "Nueva plantilla", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "plus")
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
                    Text(String(localized: "Selecciona una plantilla", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.headline)
                    Text(String(localized: "Aquí podrás revisar sus instrucciones y usarla como referencia.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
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
            name: String(localized: "Copia de \(template.name)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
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
                            template.isBuiltIn ? String(localized: "Plantilla incluida · Solo lectura", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Plantilla personalizada", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                            systemImage: template.isBuiltIn ? "lock.fill" : "pencil"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(String(localized: "Duplicar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: duplicate)
                    if !template.isBuiltIn {
                        Button(String(localized: "Editar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: edit)
                        Button(String(localized: "Eliminar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .destructive, action: delete)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text(String(localized: "Instrucciones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.headline)
                    Text(template.instructions)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .quipuCard()
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text(String(localized: "Secciones del reporte", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.headline)
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(template.sections) { section in
                            HStack {
                                Text(section.title)
                                Spacer()
                                Text(section.kind == .text ? String(localized: "Texto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Lista", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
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
                        String(localized: "Duplica esta plantilla para usarla como base sin modificar la versión incluida.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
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
            Text(template.name.isEmpty ? String(localized: "Nueva plantilla", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Editar plantilla", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .font(.title2.bold())
            Form {
                TextField(String(localized: "Nombre", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $template.name)
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(localized: "Instrucciones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    TextEditor(text: $template.instructions)
                        .font(.body)
                        .frame(minHeight: 150)
                        .overlay {
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(.separator, lineWidth: 1)
                        }
                    Text(String(localized: "Describe el enfoque, la audiencia y la información que debe priorizar el reporte.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(String(localized: "Secciones del reporte", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        Spacer()
                        Button {
                            addSection()
                        } label: {
                            Label(String(localized: "Agregar sección", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "plus")
                        }
                        .buttonStyle(.borderless)
                    }
                    ForEach($template.sections) { $section in
                        HStack(spacing: 8) {
                            TextField(String(localized: "Título de la sección", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $section.title)
                            Picker("", selection: $section.kind) {
                                Text(String(localized: "Texto", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).tag(ReportSectionKind.text)
                                Text(String(localized: "Lista", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).tag(ReportSectionKind.list)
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
                    Text(String(localized: "Cada sección se le pide al modelo con este título, como texto libre o como lista de viñetas.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { dismiss() }
                Button(String(localized: "Guardar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { save(template) }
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
        let key = ReportSectionSpec.uniqueKey(from: String(localized: "Nueva sección", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), excluding: Set(template.sections.map(\.key)))
        template.sections.append(ReportSectionSpec(key: key, title: String(localized: "Nueva sección", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), kind: .list))
    }
}

private struct TranscriptionSettingsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text(String(localized: "Estos son los valores predeterminados. Puedes cambiarlos solo para una reunión al iniciar la grabación.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                SettingsGroup(title: String(localized: "Grabación y almacenamiento", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "externaldrive.fill", tint: .green) {
                    Toggle(String(localized: "Conservar audio después de procesar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), isOn: $model.keepAudioAfterProcessing)
                    Text(String(localized: "Al desactivar esta opción, Quipu elimina los archivos de audio al finalizar el procesamiento. Los reportes y la transcripción se conservan en esta Mac.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                SettingsGroup(title: String(localized: "Transcripción final", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "text.quote", tint: .blue) {
                    LabeledContent(String(localized: "Motor", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                        Picker(String(localized: "Motor", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $model.transcriptionProvider) {
                            ForEach(TranscriptionProvider.batchProviders) { provider in
                                Text(provider.batchModelName).tag(provider)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                    LabeledContent(String(localized: "Idioma", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                        Picker(String(localized: "Idioma", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $model.transcriptionLanguage) {
                            ForEach(TranscriptionLanguage.allCases) { language in
                                Text(language.name).tag(language)
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                    Text(model.transcriptionProvider.isCloud
                        ? String(localized: "Transcribe los archivos grabados al procesar la reunión. El audio se envía a \(model.transcriptionProvider.vendorName); el idioma solo aplica a este motor.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                        : String(localized: "Transcribe los archivos grabados al procesar la reunión, sin que el audio salga de esta Mac. Usa el idioma de reconocimiento seleccionado.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                SettingsGroup(title: String(localized: "Transcripción en vivo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "dot.radiowaves.left.and.right", tint: .red) {
                    LabeledContent(String(localized: "Durante la grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                        Picker(String(localized: "Durante la grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $model.liveTranscriptionProvider) {
                            Text(String(localized: "Desactivada", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).tag(TranscriptionProvider?.none)
                            ForEach(TranscriptionProvider.liveProviders) { provider in
                                Text(provider.liveModelName ?? provider.batchModelName).tag(Optional(provider))
                            }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .fixedSize()
                    }
                    if model.liveTranscriptionProvider != nil {
                        LabeledContent(String(localized: "Al detener", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                            Picker(String(localized: "Al detener", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $model.liveTranscriptFinalization) {
                                ForEach(LiveTranscriptFinalization.allCases) { option in
                                    Text(option.name).tag(option)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                        }
                        Text(String(localized: "Muestra el texto mientras hablan. El audio se sigue guardando en esta Mac: si la conexión falla y la transcripción en vivo queda incompleta, Quipu transcribe la grabación con el motor final al detenerla.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Label(String(localized: "El micrófono y el audio del sistema se envían a \(model.liveTranscriptionProvider?.vendorName ?? "ElevenLabs") mientras grabas.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "icloud.and.arrow.up")
                            .font(.callout)
                            .foregroundStyle(.orange)
                    } else {
                        Text(String(localized: "Elige un proveedor compatible con streaming para ver la transcripción mientras grabas.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }

                SettingsGroup(title: "ElevenLabs", systemImage: "key.fill", tint: .indigo) {
                    ElevenLabsAPIKeyField()
                }

                SettingsGroup(
                    title: String(localized: "Motores locales", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                    systemImage: "cpu.fill",
                    tint: .orange,
                    trailing: {
                        Button(String(localized: "Comprobar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { Task { await model.refreshRuntimeStatus() } }
                            .buttonStyle(.borderless)
                    }
                ) {
                    SimpleStatusRow(name: String(localized: "Transcripción local (Whisper)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), ready: model.runtimeStatus.whisperReady)
                    Divider()
                    SimpleStatusRow(name: String(localized: "Identificación de hablantes (pyannote)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), ready: model.runtimeStatus.diarizationReady)
                }
                if !model.runtimeStatus.whisperReady || !model.runtimeStatus.diarizationReady {
                    LocalSetupGuide(
                        needsWhisper: !model.runtimeStatus.whisperReady,
                        needsDiarization: !model.runtimeStatus.diarizationReady
                    )
                }

                SettingsGroup(title: String(localized: "Hugging Face", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "person.2.fill", tint: .teal) {
                    Text(String(localized: "Necesario solo para descargar el modelo de identificación de hablantes (pyannote) la primera vez. La diarización en sí corre 100% local en esta Mac.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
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
}

private struct ElevenLabsAPIKeyField: View {
    @State private var input: String = ""
    @State private var isConfigured = ElevenLabsAPI.isConfigured
    @State private var isEditing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if isConfigured && !isEditing {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.system(size: 14))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "API key", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        Text(String(localized: "Configurada · Necesaria para Scribe v2 y Scribe v2 Realtime", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(String(localized: "Reemplazar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { isEditing = true }
                        .buttonStyle(.borderless)
                    Button(String(localized: "Eliminar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .destructive) {
                        KeychainService().removeValue(forAccount: ElevenLabsAPI.apiKeyAccount)
                        isConfigured = false
                    }
                    .buttonStyle(.borderless)
                }
            } else {
                Text(String(localized: "API key", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                HStack(spacing: 8) {
                    SecureField(String(localized: "Pega tu API key de ElevenLabs", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $input)
                        .textFieldStyle(.roundedBorder)
                    Button(String(localized: "Guardar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                        KeychainService().set(input.trimmingCharacters(in: .whitespacesAndNewlines), forAccount: ElevenLabsAPI.apiKeyAccount)
                        input = ""
                        isConfigured = true
                        isEditing = false
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if isEditing {
                        Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { isEditing = false }
                            .buttonStyle(.borderless)
                    }
                }
                Text(String(localized: "Necesaria para transcribir con Scribe v2 (grabación) o Scribe v2 Realtime (en vivo). Se guarda de forma segura en el llavero de macOS.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct BobAPIKeyField: View {
    @State private var input: String = ""
    @State private var isConfigured = KeychainService().containsValue(forAccount: RuntimeDiagnosticsService.bobAPIKeyAccount) ||
        ProcessInfo.processInfo.environment[RuntimeDiagnosticsService.bobAPIKeyAccount]?.isEmpty == false
    @State private var isEditing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if isConfigured && !isEditing {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.system(size: 14))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "API key", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        Text(String(localized: "Configurada · Necesaria para generar reportes con IBM Bob CLI", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(String(localized: "Reemplazar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { isEditing = true }
                        .buttonStyle(.borderless)
                    Button(String(localized: "Eliminar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .destructive) {
                        KeychainService().removeValue(forAccount: RuntimeDiagnosticsService.bobAPIKeyAccount)
                        isConfigured = false
                    }
                    .buttonStyle(.borderless)
                }
            } else {
                Text(String(localized: "API key", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                HStack(spacing: 8) {
                    SecureField(String(localized: "Pega tu API key de IBM Bob CLI", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $input)
                        .textFieldStyle(.roundedBorder)
                    Button(String(localized: "Guardar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                        KeychainService().set(input, forAccount: RuntimeDiagnosticsService.bobAPIKeyAccount)
                        input = ""
                        isConfigured = true
                        isEditing = false
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(input.isEmpty)
                    if isEditing {
                        Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { isEditing = false }
                            .buttonStyle(.borderless)
                    }
                }
                Text(String(localized: "Necesaria para generar reportes con IBM Bob CLI. Se guarda de forma segura en el llavero de macOS.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct HFTokenField: View {
    @State private var input: String = ""
    @State private var isConfigured = KeychainService().containsValue(forAccount: RuntimeDiagnosticsService.hfTokenAccount) ||
        ProcessInfo.processInfo.environment[RuntimeDiagnosticsService.hfTokenAccount]?.isEmpty == false
    @State private var isEditing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if isConfigured && !isEditing {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .font(.system(size: 14))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: "Access token", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        Text(String(localized: "Configurado · Necesario para descargar el modelo de diarización", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(String(localized: "Reemplazar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { isEditing = true }
                        .buttonStyle(.borderless)
                    Button(String(localized: "Eliminar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .destructive) {
                        KeychainService().removeValue(forAccount: RuntimeDiagnosticsService.hfTokenAccount)
                        isConfigured = false
                    }
                    .buttonStyle(.borderless)
                }
            } else {
                Text(String(localized: "Access token", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                HStack(spacing: 8) {
                    SecureField(String(localized: "Pega tu token de Hugging Face (hf_...)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $input)
                        .textFieldStyle(.roundedBorder)
                    Button(String(localized: "Guardar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                        KeychainService().set(input, forAccount: RuntimeDiagnosticsService.hfTokenAccount)
                        input = ""
                        isConfigured = true
                        isEditing = false
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(input.isEmpty)
                    if isEditing {
                        Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { isEditing = false }
                            .buttonStyle(.borderless)
                    }
                }
                Text(String(localized: "Requiere haber aceptado la licencia de pyannote/speaker-diarization-3.1 en huggingface.co. Se guarda de forma segura en el llavero de macOS.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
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
            Text(ready ? String(localized: "Listo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Requiere configuración", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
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
        case .checking: String(localized: "Comprobando…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .missing: String(localized: "No instalado", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .loggedOut: String(localized: "Falta iniciar sesión", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .unavailable: String(localized: "No se pudo ejecutar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .ready: String(localized: "Disponible", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }
}
