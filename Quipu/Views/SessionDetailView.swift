import SwiftUI

struct SessionDetailView: View {
    @EnvironmentObject private var model: AppModel
    let session: MeetingSession
    @State private var tab = DetailTab.report
    @State private var confirmDelete = false
    @State private var transcriptSearch = ""
    @State private var showingSpeakerManager = false
    @State private var showingReportPicker = false
    @State private var showingRenameSheet = false
    @State private var showingMergePicker = false
    @State private var showingSourcePicker = false

    enum DetailTab: String, CaseIterable {
        case report = "Reportes"
        case transcript = "Transcripción"
        case audio = "Audio"

        var systemImage: String {
            switch self {
            case .report: "doc.text"
            case .transcript: "text.quote"
            case .audio: "waveform"
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            SessionHeader(session: session, project: model.project(for: session))
            Divider()

            Group {
                switch tab {
                case .report:
                    ReportContent(
                        session: session,
                        processingStage: model.processingStage,
                        retranscribe: { Task { await model.retranscribe(session) } },
                        generateReport: { showingReportPicker = true },
                        showTranscript: { tab = .transcript },
                        cancelProcessing: { model.cancelProcessing() },
                        openFolder: { model.openFolder(session) },
                        copyError: { model.copyErrorMessage(for: session) }
                    )
                case .transcript:
                    TranscriptContent(
                        transcript: session.transcript,
                        diarizationStatus: session.diarizationStatus,
                        diarizationDetail: session.diarizationDetail,
                        detectedSpeakerCount: session.detectedSpeakerCount,
                        searchText: $transcriptSearch,
                        speakerChoices: speakerChoices,
                        canUndo: model.canUndoTranscript(in: session),
                        canRedo: model.canRedoTranscript(in: session),
                        editSegment: { segment, text in
                            Task { await model.editTranscriptSegment(in: session, id: segment.id, text: text) }
                        },
                        undo: { Task { await model.undoTranscriptEdit(in: session) } },
                        redo: { Task { await model.redoTranscriptEdit(in: session) } },
                        copyTranscript: { model.copyTranscript(session) },
                        copySegment: { segment in model.copyTranscriptSegment(segment) },
                        processRecording: { Task { await model.retranscribe(session) } }
                    ) { from, to in
                        Task { await model.renameSpeaker(in: session, from: from, to: to) }
                    }
                case .audio:
                    AudioContent(session: session) { model.openFolder(session) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.default, value: tab)
        }
        .navigationTitle(session.title)
        .sheet(isPresented: $showingSourcePicker) {
            TranscriptSourcePickerSheet(session: session) { mode in
                Task { await model.retranscribe(session, using: mode) }
            }
        }
        .sheet(isPresented: $showingMergePicker) {
            MergeRecordingPickerSheet(
                source: session,
                candidates: model.mergeCandidates(for: session)
            ) { other in
                Task { await model.merge(session, with: other) }
            }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Contenido", selection: $tab) {
                    ForEach(DetailTab.allCases, id: \.self) {
                        Label($0.rawValue, systemImage: $0.systemImage).tag($0)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .labelStyle(.iconOnly)
                .frame(width: 120)
                .help("Cambiar entre reportes, transcripción y audio")
            }
            ToolbarItemGroup {
                Button {
                    showingSourcePicker = true
                } label: {
                    Label(
                        session.status == .readyToProcess ? "Procesar grabación" :
                            (session.transcript == nil ? "Transcribir y generar" : "Reprocesar audio"),
                        systemImage: "waveform.and.mic"
                    )
                }
                .disabled(
                    model.isBusy ||
                    (session.microphoneFileName == nil && session.systemAudioFileName == nil)
                )
                .help(session.status == .readyToProcess
                    ? "Procesar esta grabación ahora"
                    : (session.transcript == nil ? "Elegir las pistas para transcribir" : "Elegir las pistas y limpiar duplicados"))

                Button {
                    showingReportPicker = true
                } label: {
                    Label("Generar reportes", systemImage: "doc.badge.plus")
                }
                .disabled(model.isBusy || session.transcript == nil)
                .help("Elegir plantillas para generar nuevos reportes")

                Menu {
                    Button("Reporte Markdown…") { model.exportReport(session) }
                        .disabled(session.reportRecords.isEmpty)
                    Button("Transcripción de texto…") { model.exportTranscript(session) }
                        .disabled(session.transcript == nil)
                    Button("Subtítulos SRT…") { model.exportSubtitles(session) }
                        .disabled(session.transcript == nil)
                    Button("Imprimir / Guardar como PDF…") { model.printReport(session) }
                        .disabled(session.reportRecords.isEmpty)
                    Divider()
                    Button("Copiar reporte") { model.copyReport(session) }
                        .disabled(session.reportRecords.isEmpty)
                } label: {
                    Label("Exportar", systemImage: "square.and.arrow.up")
                }
                .help("Exportar reporte, transcripción o subtítulos")

                Menu {
                    Button("Abrir carpeta") { model.openFolder(session) }

                    Button("Editar título…") { showingRenameSheet = true }
                        .disabled(model.isBusy)
                    Button("Unir con otra grabación…", systemImage: "rectangle.2.swap") {
                        showingMergePicker = true
                    }
                    .disabled(model.isBusy || model.mergeCandidates(for: session).isEmpty)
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
                    Button("Gestionar hablantes…") { showingSpeakerManager = true }
                        .disabled(session.transcript == nil)
                    Divider()
                    Button("Eliminar permanentemente", role: .destructive) {
                        confirmDelete = true
                    }
                } label: {
                    Label("Más", systemImage: "ellipsis.circle")
                }
                .help("Más acciones")
            }
        }
        .confirmationDialog(
            "¿Eliminar esta reunión permanentemente?",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("Eliminar reunión", role: .destructive) {
                Task { await model.delete(session) }
            }
        } message: {
            Text("Se eliminarán los reportes, la transcripción y los archivos de audio. Esta acción no se puede deshacer.")
        }
        .sheet(isPresented: $showingSpeakerManager) {
            SpeakerManagerSheet(speakers: speakerChoices) { mapping in
                await model.renameSpeakers(in: session, mapping: mapping)
            }
        }
        .sheet(isPresented: $showingReportPicker) {
            ReportTemplatePickerSheet(templates: model.reportTemplates) { templates, provider in
                showingReportPicker = false
                Task { await model.generateReports(session, templates: templates, provider: provider) }
            }
        }
        .sheet(isPresented: $showingRenameSheet) {
            RenameSessionSheet(session: session) { title in
                await model.rename(session, to: title)
            }
        }
    }

    private var speakerChoices: [String] {
        Array(Set(["Tú", "Hablante 1", "Hablante 2"] + session.participants +
            (session.transcript?.segments.map(\.speaker) ?? []))).sorted()
    }
}

private struct MergeRecordingPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let source: MeetingSession
    let candidates: [MeetingSession]
    let merge: (MeetingSession) -> Void
    @State private var selectedID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Unir grabaciones").font(.title2.bold())
            Text("Se creará una nueva reunión con las pistas en orden cronológico. Las dos grabaciones originales se conservan.")
                .foregroundStyle(.secondary)
            Text("Primera parte: \(source.title)")
                .font(.callout.weight(.medium))
            List(candidates, selection: $selectedID) { candidate in
                VStack(alignment: .leading, spacing: 3) {
                    Text(candidate.title)
                    Text("\(candidate.startedAt.formatted(date: .abbreviated, time: .shortened)) · \(candidate.duration.clock)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .tag(candidate.id)
            }
            .frame(height: 180)
            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }
                Button("Unir grabaciones") {
                    guard let selected = candidates.first(where: { $0.id == selectedID }) else { return }
                    dismiss()
                    merge(selected)
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedID == nil)
            }
        }
        .padding(24)
        .frame(width: 500)
    }
}

private struct TranscriptSourcePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let session: MeetingSession
    let process: (TranscriptSourceMode) -> Void
    @State private var selection: TranscriptSourceMode = .bothDeduplicated

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Reprocesar audio").font(.title2.bold())
            Text("Elige qué pistas usar. Tus archivos originales no se modifican.")
                .foregroundStyle(.secondary)
            Picker("Fuentes", selection: $selection) {
                ForEach(availableModes) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.radioGroup)
            Text(selection.detail).font(.callout).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }
                Button("Reprocesar") {
                    dismiss()
                    process(selection)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 470)
    }

    private var availableModes: [TranscriptSourceMode] {
        TranscriptSourceMode.allCases.filter { mode in
            switch mode {
            case .systemOnly: session.systemAudioFileName != nil
            case .microphoneOnly: session.microphoneFileName != nil
            case .bothDeduplicated, .both: session.systemAudioFileName != nil && session.microphoneFileName != nil
            }
        }
    }
}

private struct SessionHeader: View {
    let session: MeetingSession
    let project: MeetingProject

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                Text(session.startedAt.formatted(date: .long, time: .shortened))
                    .foregroundStyle(.secondary)
                HStack(spacing: 14) {
                    Label(session.duration.clock, systemImage: "clock")
                    Label(participantsText, systemImage: "person.2")
                    if !project.isDefault {
                        Label(project.name, systemImage: "folder")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if let message = session.errorMessage,
                   session.status == .readyToProcess {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            StatusBadge(status: session.status)
        }
        .padding([.horizontal, .top])
        .padding(.bottom, 14)
    }

    private var participantsText: String {
        session.participants.isEmpty ? "Sin participantes" : session.participants.formatted()
    }
}

private struct ReportContent: View {
    @EnvironmentObject private var model: AppModel
    let session: MeetingSession
    let processingStage: ProcessingStage?
    let retranscribe: () -> Void
    let generateReport: () -> Void
    let showTranscript: () -> Void
    let cancelProcessing: () -> Void
    let openFolder: () -> Void
    let copyError: () -> Void
    @State private var selectedReportID: UUID?
    @State private var selectedTemplateKey: String?

    var body: some View {
        if let record = selectedRecord {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    let report = record.report
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            HStack(spacing: 12) {
                                Text("Reporte")
                                    .foregroundStyle(.secondary)
                                Picker("Reporte", selection: templateSelection) {
                                    ForEach(reportGroups) { group in
                                        Text(group.templateName).tag(group.id)
                                    }
                                }
                                .labelsHidden()
                                .fixedSize()

                                Text("Versión")
                                    .foregroundStyle(.secondary)
                                Picker("Versión", selection: reportSelection) {
                                    ForEach(selectedGroup?.records ?? []) { item in
                                        Text(versionLabel(for: item)).tag(item.id)
                                    }
                                }
                                .labelsHidden()
                                .fixedSize()
                            }
                            if session.status == .processing {
                                ProgressView().controlSize(.small)
                            }
                            Spacer()
                            Menu {
                                Menu("Regenerar") {
                                    ForEach(MeetingAnalysisProvider.allCases) { provider in
                                        Button(providerMenuLabel(provider)) {
                                            Task { await model.regenerateReport(session, record: record, provider: provider) }
                                        }
                                    }
                                }
                                Button("Copiar") { model.copyReport(record, from: session) }
                                Button("Exportar Markdown…") { model.exportReport(record, from: session) }
                                Button("Imprimir / Guardar como PDF…") { model.printReport(record, from: session) }
                                Divider()
                                Button("Eliminar reporte", role: .destructive) {
                                    Task { await model.deleteReport(record, from: session) }
                                }
                            } label: {
                                Label("Acciones", systemImage: "ellipsis.circle")
                            }
                            .menuStyle(.borderlessButton)
                            .fixedSize()
                            .help("Regenerar, copiar o exportar este reporte")
                        }
                        Divider()
                        HStack(spacing: 12) {
                            Label(record.templateName, systemImage: "doc.text")
                            Text(record.generatedAt.formatted(date: .abbreviated, time: .shortened))
                            if let engine = report.engine {
                                Label("Generado con \(engine)", systemImage: "sparkles")
                            }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    .quipuCard()

                    ForEach(report.sections) { section in
                        switch section.kind {
                        case .text:
                            ReportSection(title: section.title, items: [section.text], bullets: false)
                        case .list:
                            ReportSection(title: section.title, items: section.items)
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: 760, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        } else if session.status == .processing {
            ProcessingStateView(stage: processingStage, cancel: cancelProcessing)
        } else if session.status == .readyToProcess {
            VStack(spacing: 12) {
                EmptyStateView(
                    title: "Grabación lista",
                    systemImage: "pause.circle",
                    message: "El audio está guardado. Puedes iniciar otra reunión o procesar esta cuando te convenga."
                )
                Button("Procesar grabación", action: retranscribe)
                    .buttonStyle(.borderedProminent)
            }
        } else if session.status == .failed {
            VStack(spacing: 12) {
                EmptyStateView(
                    title: "No se pudo procesar la reunión",
                    systemImage: "exclamationmark.triangle",
                    message: failureMessage
                )
                HStack {
                    if hasRecoverableAudio {
                        Button("Volver a transcribir", action: retranscribe)
                            .buttonStyle(.borderedProminent)
                    }
                    Button("Abrir carpeta", action: openFolder)
                    if session.errorMessage != nil {
                        Button("Copiar detalle", action: copyError)
                    }
                }
            }
        } else {
            VStack(spacing: 12) {
                EmptyStateView(
                    title: "Aún no hay reportes",
                    systemImage: "doc.badge.plus",
                    message: session.transcript == nil
                        ? "Primero debe completarse la transcripción."
                        : "Elige una o varias plantillas para analizar esta reunión."
                )
                if session.transcript == nil {
                    Button("Ver transcripción", action: showTranscript)
                        .buttonStyle(.borderedProminent)
                } else {
                    Button("Generar reportes", action: generateReport)
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    private var selectedRecord: MeetingReportRecord? {
        selectedGroup?.records.first { $0.id == selectedReportID } ?? selectedGroup?.records.first
    }

    private var hasRecoverableAudio: Bool {
        session.microphoneFileName != nil || session.systemAudioFileName != nil
    }

    private var failureMessage: String {
        let message = session.errorMessage ?? "No se pudo completar el procesamiento de esta reunión."
        guard !hasRecoverableAudio else { return message }
        return "\(message)\n\nNo hay archivos de audio disponibles para volver a transcribir esta reunión."
    }

    private var selectedGroup: ReportGroup? {
        if let selectedTemplateKey,
           let group = reportGroups.first(where: { $0.id == selectedTemplateKey }) {
            return group
        }
        if let selectedReportID,
           let group = reportGroups.first(where: { group in group.records.contains(where: { $0.id == selectedReportID }) }) {
            return group
        }
        return reportGroups.first
    }

    private func providerMenuLabel(_ provider: MeetingAnalysisProvider) -> String {
        model.runtimeStatus.state(for: provider) == .ready ? provider.name : "\(provider.name) (no disponible)"
    }

    private var reportSelection: Binding<UUID> {
        Binding(
            get: { selectedRecord?.id ?? UUID() },
            set: { selectedReportID = $0 }
        )
    }

    private var templateSelection: Binding<String> {
        Binding(
            get: { selectedGroup?.id ?? "" },
            set: { templateKey in
                selectedTemplateKey = templateKey
                selectedReportID = reportGroups.first(where: { $0.id == templateKey })?.records.first?.id
            }
        )
    }

    private var reportGroups: [ReportGroup] {
        let groupedRecords = Dictionary(grouping: session.reportRecords, by: reportKey(for:))
        return groupedRecords.compactMap { key, records in
            guard let firstRecord = records.first else { return nil }
            return ReportGroup(
                id: key,
                templateName: firstRecord.templateName,
                records: records.sorted { lhs, rhs in
                    lhs.generatedAt == rhs.generatedAt
                        ? lhs.id.uuidString > rhs.id.uuidString
                        : lhs.generatedAt > rhs.generatedAt
                }
            )
        }
        .sorted { lhs, rhs in
            let lhsDate = lhs.records.first?.generatedAt ?? .distantPast
            let rhsDate = rhs.records.first?.generatedAt ?? .distantPast
            return lhsDate == rhsDate
                ? lhs.templateName.localizedCaseInsensitiveCompare(rhs.templateName) == .orderedAscending
                : lhsDate > rhsDate
        }
    }

    private func reportKey(for record: MeetingReportRecord) -> String {
        record.templateName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    private func versionLabel(for record: MeetingReportRecord) -> String {
        let version = (selectedGroup?.records.firstIndex(where: { $0.id == record.id }) ?? 0) + 1
        return "Versión \(version)"
    }
}

private struct ReportGroup: Identifiable {
    let id: String
    let templateName: String
    let records: [MeetingReportRecord]
}

private struct ReportTemplatePickerSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let templates: [ReportTemplate]
    let generate: ([ReportTemplate], MeetingAnalysisProvider) -> Void
    @State private var selectedIDs: Set<UUID>
    @State private var selectedProvider: MeetingAnalysisProvider

    init(templates: [ReportTemplate], generate: @escaping ([ReportTemplate], MeetingAnalysisProvider) -> Void) {
        self.templates = templates
        self.generate = generate
        _selectedIDs = State(initialValue: [ReportTemplate.general.id])
        _selectedProvider = State(initialValue: .codex)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Generar reportes").font(.title2.bold())
            Text("Puedes ejecutar varias plantillas sobre la misma transcripción.")
                .foregroundStyle(.secondary)
            Picker("Motor", selection: $selectedProvider) {
                ForEach(MeetingAnalysisProvider.allCases) { provider in
                    Text(providerLabel(provider)).tag(provider)
                }
            }
            .onAppear { selectedProvider = model.analysisProvider }
            List(templates) { template in
                Toggle(isOn: selectionBinding(for: template.id)) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(template.name).fontWeight(.medium)
                            if template.isBuiltIn {
                                Text("Incluida").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                        Text(template.instructions)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                .toggleStyle(.checkbox)
                .padding(.vertical, 4)
            }
            .frame(minHeight: 220)
            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }
                Button("Generar \(selectedIDs.count == 1 ? "reporte" : "reportes")") {
                    generate(templates.filter { selectedIDs.contains($0.id) }, selectedProvider)
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedIDs.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 520, height: 400)
    }

    private func selectionBinding(for id: UUID) -> Binding<Bool> {
        Binding(
            get: { selectedIDs.contains(id) },
            set: { selected in
                if selected { selectedIDs.insert(id) } else { selectedIDs.remove(id) }
            }
        )
    }

    private func providerLabel(_ provider: MeetingAnalysisProvider) -> String {
        model.runtimeStatus.state(for: provider) == .ready ? provider.name : "\(provider.name) (no disponible)"
    }
}

private struct TranscriptContent: View {
    let transcript: MeetingTranscript?
    let diarizationStatus: SpeakerDiarizationStatus?
    let diarizationDetail: String?
    let detectedSpeakerCount: Int?
    @Binding var searchText: String
    let speakerChoices: [String]
    let canUndo: Bool
    let canRedo: Bool
    let editSegment: (TranscriptSegment, String) -> Void
    let undo: () -> Void
    let redo: () -> Void
    let copyTranscript: () -> Void
    let copySegment: (TranscriptSegment) -> Void
    let processRecording: () -> Void
    let renameSpeaker: (String, String) -> Void
    @State private var editingSegment: TranscriptSegment?
    @State private var editedText = ""
    @State private var copiedMessage: String?
    @State private var selectedSegmentID: UUID?
    @State private var appliedSearchText = ""
    @State private var searchTask: Task<Void, Never>?
    @State private var selectedSpeaker: String?

    var body: some View {
        if let transcript {
            // Keep the scrolling path deliberately lightweight. A transcript can have thousands
            // of segments, and applying text selection plus AppKit menus/buttons to every row
            // makes `List` spend substantial time creating and updating controls while scrolling.
            List(filteredSegments(from: transcript), selection: $selectedSegmentID) { segment in
                TranscriptSegmentRow(
                    segment: segment,
                    isSelected: selectedSegmentID == segment.id,
                    speakerChoices: speakerChoices,
                    renameSpeaker: renameSpeaker,
                    edit: {
                        editingSegment = segment
                        editedText = segment.text
                    },
                    copy: {
                        copySegment(segment)
                        copiedMessage = "Segmento copiado"
                    }
                )
                .tag(segment.id)
            }
            .safeAreaInset(edge: .top) {
                VStack(spacing: 0) {
                    if let diarizationStatus {
                        HStack(spacing: 8) {
                            Image(systemName: diarizationStatus.isSuccessful ? "person.2.badge.gearshape" : "exclamationmark.triangle")
                            Text(diarizationStatus.label).font(.caption.bold())
                            if let detectedSpeakerCount { Text("· \(detectedSpeakerCount) detectado\(detectedSpeakerCount == 1 ? "" : "s")").font(.caption) }
                            if let diarizationDetail { Text("— \(diarizationDetail)").font(.caption).lineLimit(2) }
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(diarizationStatus.isSuccessful ? Color.secondary : Color.orange)
                    }
                    HStack {
                        Button("Deshacer", systemImage: "arrow.uturn.backward", action: undo)
                            .disabled(!canUndo)
                            .keyboardShortcut("z", modifiers: .command)
                        Button("Rehacer", systemImage: "arrow.uturn.forward", action: redo)
                            .disabled(!canRedo)
                            .keyboardShortcut("z", modifiers: [.command, .shift])
                        Button("Copiar segmento", systemImage: "doc.on.doc") {
                            guard let selectedSegmentID,
                                  let segment = transcript.segments.first(where: { $0.id == selectedSegmentID }) else { return }
                            copySegment(segment)
                            copiedMessage = "Segmento copiado"
                        }
                        .disabled(selectedSegmentID == nil)
                        .keyboardShortcut("c", modifiers: .command)
                        Button("Copiar transcripción", systemImage: "doc.on.doc") {
                            copyTranscript()
                            copiedMessage = "Transcripción copiada"
                        }
                        Menu {
                            Button("Todos los hablantes") {
                                selectedSpeaker = nil
                            }
                            Divider()
                            ForEach(speakerChoices, id: \.self) { speaker in
                                Button {
                                    selectedSpeaker = speaker
                                } label: {
                                    if selectedSpeaker == speaker {
                                        Label(speaker, systemImage: "checkmark")
                                    } else {
                                        Text(speaker)
                                    }
                                }
                            }
                        } label: {
                            Label(selectedSpeaker ?? "Todos los hablantes", systemImage: "person.2")
                        }
                        .help("Filtrar segmentos por hablante")
                        Spacer()
                        if let copiedMessage { Text(copiedMessage).foregroundStyle(.secondary) }
                    }
                    .font(.caption)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(.bar)
            }
            .safeAreaInset(edge: .bottom) {
                Text("Motor: \(transcript.engine)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(8)
                    .frame(maxWidth: .infinity)
                    .background(.bar)
            }
            .searchable(text: $searchText, prompt: "Buscar en la transcripción")
            .onChange(of: searchText) { _, value in
                // Filtering the complete transcript on every keystroke competes with scrolling.
                // A short debounce makes normal typing and clearing the query substantially
                // smoother without making search feel delayed.
                searchTask?.cancel()
                searchTask = Task {
                    try? await Task.sleep(nanoseconds: 180_000_000)
                    guard !Task.isCancelled else { return }
                    appliedSearchText = value
                }
            }
            .onDisappear { searchTask?.cancel() }
            .sheet(item: $editingSegment) { segment in
                TranscriptSegmentEditor(
                    segment: segment,
                    text: $editedText,
                    save: { editSegment(segment, editedText) }
                )
            }
        } else {
            VStack(spacing: 12) {
                EmptyStateView(
                    title: "Sin transcripción",
                    systemImage: "text.quote",
                    message: "Procesa la grabación para revisar, buscar y corregir la conversación."
                )
                Button("Procesar grabación", action: processRecording)
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private func filteredSegments(from transcript: MeetingTranscript) -> [TranscriptSegment] {
        transcript.segments.filter { segment in
            let matchesSpeaker = selectedSpeaker.map { segment.speaker == $0 } ?? true
            let matchesSearch = appliedSearchText.isEmpty ||
                segment.speaker.localizedCaseInsensitiveContains(appliedSearchText) ||
                segment.text.localizedCaseInsensitiveContains(appliedSearchText)
            return matchesSpeaker && matchesSearch
        }
    }

}

/// A deliberately small transcript row. Native menus, text selection and action buttons are
/// created only for the selected segment so scrolling through long calls remains inexpensive.
private struct TranscriptSegmentRow: View {
    let segment: TranscriptSegment
    let isSelected: Bool
    let speakerChoices: [String]
    let renameSpeaker: (String, String) -> Void
    let edit: () -> Void
    let copy: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text(segment.startTime.timestamp)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 42, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                speakerLabel
                    .font(.caption.bold())
                    .fixedSize()
                    .foregroundStyle(speakerColor)
                HStack(alignment: .top, spacing: 6) {
                    transcriptText
                    Spacer(minLength: 0)
                    if isSelected {
                        actionButtons
                    }
                }
            }
        }
        .padding(.vertical, 5)
    }

    @ViewBuilder
    private var speakerLabel: some View {
        if isSelected {
            Menu(segment.speaker) {
                ForEach(speakerChoices, id: \.self) { name in
                    Button(name) { renameSpeaker(segment.speaker, name) }
                }
            }
            .menuStyle(.borderlessButton)
        } else {
            Text(segment.speaker)
        }
    }

    @ViewBuilder
    private var transcriptText: some View {
        if isSelected {
            Text(segment.text).textSelection(.enabled)
        } else {
            Text(segment.text)
        }
    }

    private var speakerColor: Color {
        let hash = segment.speaker.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
        let palette: [Color] = [.blue, .green, .orange, .purple, .pink, .teal]
        return palette[abs(hash) % palette.count]
    }

    private var actionButtons: some View {
        HStack(spacing: 6) {
            Button(action: edit) {
                Image(systemName: "pencil")
            }
            .buttonStyle(.borderless)
            .help("Editar este segmento")
            Button(action: copy) {
                Image(systemName: "doc.on.doc")
            }
            .buttonStyle(.borderless)
            .help("Copiar este segmento")
        }
    }
}

private struct TranscriptSegmentEditor: View {
    @Environment(\.dismiss) private var dismiss
    let segment: TranscriptSegment
    @Binding var text: String
    let save: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Editar segmento \(segment.startTime.timestamp)").font(.headline)
            TextEditor(text: $text).font(.body).frame(minHeight: 140)
            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }
                Button("Guardar") { save(); dismiss() }
                    .buttonStyle(.borderedProminent)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}

private struct AudioContent: View {
    let session: MeetingSession
    let openFolder: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            AudioFileRow(
                title: "Micrófono",
                fileName: session.microphoneFileName,
                validation: validation(for: session.microphoneFileName),
                icon: "mic"
            )
            AudioFileRow(
                title: "Audio del sistema",
                fileName: session.systemAudioFileName,
                validation: validation(for: session.systemAudioFileName),
                icon: "speaker.wave.2"
            )
            Text("Las fuentes se guardan por separado dentro de la carpeta local de esta sesión.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Button("Mostrar archivos en Finder", action: openFolder)
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: 560, alignment: .leading)
        .frame(maxWidth: .infinity)
    }

    private func validation(for fileName: String?) -> AudioFileValidation? {
        guard let fileName else { return nil }
        return session.audioValidations?.first { $0.fileName == fileName }
    }
}

private struct ProcessingStateView: View {
    let stage: ProcessingStage?
    let cancel: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text(stage?.label ?? "Procesando reunión…").font(.headline)
            Text("Puedes seguir usando Quipu; la reunión se actualizará al terminar.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("Cancelar", action: cancel)
        }
    }
}

private struct StatusBadge: View {
    let status: MeetingSession.Status

    var body: some View {
        Text(status.label)
            .font(.caption.bold())
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(color.opacity(0.12), in: Capsule())
            .foregroundStyle(color)
    }

    private var color: Color {
        switch status {
        case .completed: .green
        case .failed, .recording: .red
        case .readyToProcess: .blue
        case .processing: .orange
        }
    }
}

private struct ReportSection: View {
    let title: String
    let items: [String]
    var bullets = true

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(title).font(.title3.bold())
            if items.isEmpty {
                Text("No se identificaron elementos.").foregroundStyle(.secondary)
            } else {
                ForEach(items.indices, id: \.self) { index in
                    HStack(alignment: .top) {
                        if bullets { Text("•").foregroundStyle(.secondary) }
                        Text(items[index]).textSelection(.enabled)
                    }
                }
            }
        }
    }
}

private struct AudioFileRow: View {
    let title: String
    let fileName: String?
    let validation: AudioFileValidation?
    let icon: String

    var body: some View {
        HStack {
            Image(systemName: icon).frame(width: 24).foregroundStyle(.tint)
            VStack(alignment: .leading) {
                Text(title).fontWeight(.medium)
                Text(fileName ?? "No conservado").font(.caption).foregroundStyle(.secondary)
                if let validation {
                    Text(validationDetail(validation))
                        .font(.caption)
                        .foregroundStyle(validation.status.isUsable ? Color.secondary : Color.orange)
                }
            }
            Spacer()
            Image(systemName: validationIcon)
                .foregroundStyle(validationColor)
        }
        .quipuCard()
    }

    private var validationIcon: String {
        guard let validation else { return fileName == nil ? "minus.circle" : "questionmark.circle" }
        return validation.status.isUsable ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
    }

    private var validationColor: Color {
        guard let validation else { return fileName == nil ? .secondary : .secondary }
        return validation.status.isUsable ? .green : .orange
    }

    private func validationDetail(_ validation: AudioFileValidation) -> String {
        var detail = validation.status.label
        if let duration = validation.duration { detail += " · \(duration.clock)" }
        if let byteCount = validation.byteCount { detail += " · \(ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file))" }
        return detail
    }
}

private struct SpeakerManagerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let speakers: [String]
    let rename: ([String: String]) async -> Void
    @State private var replacements: [String: String]

    init(speakers: [String], rename: @escaping ([String: String]) async -> Void) {
        self.speakers = speakers
        self.rename = rename
        _replacements = State(initialValue: Dictionary(uniqueKeysWithValues: speakers.map { ($0, $0) }))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Gestionar hablantes").font(.title2.bold())
            Text("Los cambios se aplicarán a todos los segmentos de cada hablante.")
                .foregroundStyle(.secondary)
            Form {
                ForEach(speakers, id: \.self) { speaker in
                    TextField(speaker, text: Binding(
                        get: { replacements[speaker] ?? speaker },
                        set: { replacements[speaker] = $0 }
                    ))
                }
            }
            HStack {
                Spacer()
                Button("Cancelar") { dismiss() }
                Button("Guardar") {
                    Task {
                        let mapping = Dictionary(uniqueKeysWithValues: speakers.compactMap { speaker -> (String, String)? in
                            let replacement = (replacements[speaker] ?? speaker)
                                .trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !replacement.isEmpty, replacement != speaker else { return nil }
                            return (speaker, replacement)
                        })
                        await rename(mapping)
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 420)
    }
}
