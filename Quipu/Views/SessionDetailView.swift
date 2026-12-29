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
    @State private var showingParticipantsEditor = false

    enum DetailTab: String, CaseIterable {
        case report = "Reportes"
        case transcript = "Transcripción"
        case notes = "Notas"
        case questions = "Preguntas"
        case audio = "Audio"

        var title: String {
            switch self {
            case .report: String(localized: "Reportes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .transcript: String(localized: "Transcripción", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .notes: String(localized: "Notas", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .questions: String(localized: "Preguntas", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .audio: String(localized: "Audio", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            }
        }

        var systemImage: String {
            switch self {
            case .report: "doc.text"
            case .transcript: "text.quote"
            case .notes: "note.text"
            case .questions: "questionmark.bubble"
            case .audio: "waveform"
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            SessionHeader(session: session, project: model.project(for: session))
            HStack(spacing: 22) {
                ForEach(DetailTab.allCases, id: \.self) { item in
                    Button { tab = item } label: {
                        VStack(spacing: 10) {
                            Label(item.title, systemImage: item.systemImage)
                                .font(.callout.weight(tab == item ? .semibold : .regular))
                                .foregroundStyle(tab == item ? Color.primary : Color.secondary)
                            Rectangle()
                                .fill(tab == item ? QuipuStyle.accent : .clear)
                                .frame(height: 2)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(tab == item ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .background(QuipuStyle.surface)
            Divider()

            Group {
                if model.recordingSessionID == session.id, model.liveTranscript.isActive {
                    LiveTranscriptPanel(
                        feed: model.liveTranscript,
                        providerName: model.analysisProvider.name,
                        notes: session.personalNotes ?? "",
                        saveNotes: { text in Task { await model.updatePersonalNotes(text, in: session) } },
                        ask: { model.askLiveQuestion($0) },
                        copy: { model.copyText($0) }
                    )
                } else {
                    switch tab {
                    case .report:
                        ReportContent(
                            session: session,
                            processingStage: model.processingStage,
                            retranscribe: { showingSourcePicker = true },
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
                            processRecording: { showingSourcePicker = true }
                        ) { from, to in
                            Task { await model.renameSpeaker(in: session, from: from, to: to) }
                        }
                    case .notes:
                        SessionNotesEditor(session: session)
                    case .questions:
                        SessionQuestionsView(session: session)
                    case .audio:
                        AudioContent(session: session) { model.openFolder(session) }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.default, value: tab)
        }
        .background(QuipuStyle.surface)
        .tint(QuipuStyle.accent)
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
            ToolbarItemGroup {
                Button {
                    showingSourcePicker = true
                } label: {
                    Label(
                        session.status == .readyToProcess ? String(localized: "Procesar grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) :
                            (session.transcript == nil ? String(localized: "Transcribir y generar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Reprocesar audio", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)),
                        systemImage: "waveform.and.mic"
                    )
                }
                .disabled(
                    model.isBusy ||
                    (session.microphoneFileName == nil && session.systemAudioFileName == nil)
                )
                .help(session.status == .readyToProcess
                    ? String(localized: "Procesar esta grabación ahora", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                    : (session.transcript == nil ? String(localized: "Elegir las pistas para transcribir", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "Elegir las pistas y limpiar duplicados", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)))

                Button {
                    showingReportPicker = true
                } label: {
                    Label(String(localized: "Generar reportes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "doc.badge.plus")
                }
                .disabled(model.isBusy || session.transcript == nil)
                .help(String(localized: "Elegir plantillas para generar nuevos reportes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))

                Menu {
                    Button(String(localized: "Reporte Markdown…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { model.exportReport(session) }
                        .disabled(session.reportRecords.isEmpty)
                    Button(String(localized: "Transcripción de texto…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { model.exportTranscript(session) }
                        .disabled(session.transcript == nil)
                    Button(String(localized: "Subtítulos SRT…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { model.exportSubtitles(session) }
                        .disabled(session.transcript == nil)
                    Button(String(localized: "Imprimir / Guardar como PDF…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { model.printReport(session) }
                        .disabled(session.reportRecords.isEmpty)
                    Divider()
                    Button(String(localized: "Copiar reporte", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { model.copyReport(session) }
                        .disabled(session.reportRecords.isEmpty)
                } label: {
                    Label(String(localized: "Exportar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "square.and.arrow.up")
                }
                .help(String(localized: "Exportar reporte, transcripción o subtítulos", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))

                Menu {
                    Button(String(localized: "Abrir carpeta", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { model.openFolder(session) }

                    Button(String(localized: "Editar participantes…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "person.2") {
                        showingParticipantsEditor = true
                    }

                    Button(String(localized: "Editar título…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { showingRenameSheet = true }
                        .disabled(model.isBusy)
                    Button(String(localized: "Unir con otra grabación…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "rectangle.2.swap") {
                        showingMergePicker = true
                    }
                    .disabled(model.isBusy || model.mergeCandidates(for: session).isEmpty)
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
                    Button(String(localized: "Gestionar hablantes…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { showingSpeakerManager = true }
                        .disabled(session.transcript == nil)
                    Divider()
                    Button(String(localized: "Eliminar permanentemente", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .destructive) {
                        confirmDelete = true
                    }
                } label: {
                    Label(String(localized: "Más", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "ellipsis.circle")
                }
                .help(String(localized: "Más acciones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
            }
        }
        .confirmationDialog(
            String(localized: "¿Eliminar esta reunión permanentemente?", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button(String(localized: "Eliminar reunión", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .destructive) {
                Task { await model.delete(session) }
            }
        } message: {
            Text(String(localized: "Se eliminarán los reportes, la transcripción y los archivos de audio. Esta acción no se puede deshacer.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
        .sheet(isPresented: $showingSpeakerManager) {
            SpeakerManagerSheet(speakers: speakerChoices) { mapping in
                await model.renameSpeakers(in: session, mapping: mapping)
            }
        }
        .sheet(isPresented: $showingParticipantsEditor) {
            let organizationID = model.project(for: session).organizationID
            SessionParticipantsSheet(
                session: session,
                people: organizationID.map { model.people(in: $0) } ?? [],
                initialLinks: model.participantLinks(for: session),
                hasOrganization: organizationID != nil,
                createPerson: { name in organizationID.flatMap { model.createPerson(named: name, in: $0) } }
            ) { names, links in
                await model.updateParticipants(session, names: names, personIDsByName: links)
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
        Array(Set([TranscriptSpeaker.microphone, TranscriptSpeaker.generic(1), TranscriptSpeaker.generic(2)] + session.participants +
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
            Text(String(localized: "Unir grabaciones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title2.bold())
            Text(String(localized: "Se creará una nueva reunión con las pistas en orden cronológico. Las dos grabaciones originales se conservan.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .foregroundStyle(.secondary)
            Text(String(localized: "Primera parte: \(source.title)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .font(.callout.weight(.medium))
            List(candidates, selection: $selectedID) { candidate in
                VStack(alignment: .leading, spacing: 3) {
                    Text(candidate.title)
                    Text(String(localized: "\(candidate.startedAt.appFormatted(date: .abbreviated, time: .shortened)) · \(candidate.duration.clock)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .tag(candidate.id)
            }
            .frame(height: 180)
            HStack {
                Spacer()
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { dismiss() }
                Button(String(localized: "Unir grabaciones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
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
    @EnvironmentObject private var model: AppModel
    let session: MeetingSession
    let process: (TranscriptSourceMode) -> Void
    @State private var selection: TranscriptSourceMode = .bothDeduplicated

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(String(localized: "Reprocesar audio", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title2.bold())
            Text(String(localized: "Elige qué pistas usar. Tus archivos originales no se modifican.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .foregroundStyle(.secondary)
            Picker(String(localized: "Fuentes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $selection) {
                ForEach(availableModes) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.radioGroup)
            Text(selection.detail).font(.callout).foregroundStyle(.secondary)
            let provider = session.recordingOptions?.transcriptionProvider ?? model.transcriptionProvider
            if provider.isCloud {
                Label(String(localized: "Audio will be sent to \(provider.vendorName) for transcription.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "arrow.up.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { dismiss() }
                Button(String(localized: "Reprocesar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                    dismiss()
                    process(selection)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("confirmProcessAudio")
            }
        }
        .padding(24)
        .frame(width: 470)
        .onAppear {
            if !availableModes.contains(selection), let first = availableModes.first { selection = first }
        }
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
                Text(session.startedAt.appFormatted(date: .abbreviated, time: .shortened).uppercased())
                    .font(.caption.weight(.semibold))
                    .tracking(0.7)
                    .foregroundStyle(.secondary)
                Text(session.title)
                    .font(.system(.title2, design: .default, weight: .bold))
                    .textSelection(.enabled)
                    .padding(.vertical, 3)
                HStack(spacing: 14) {
                    Label(session.duration.clock, systemImage: "clock")
                    if !session.participants.isEmpty {
                        Label(participantsText, systemImage: "person.2")
                    }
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
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 18)
        .background(QuipuStyle.surface)
    }

    private var participantsText: String {
        session.participants.isEmpty ? String(localized: "Sin participantes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : session.participants.formatted()
    }
}

/// The transcript streamed while this meeting is being recorded. Committed phrases are final
/// for the session; the italic lines are what each source is saying right now. Questions
/// about the meeting so far are answered by the report provider and discarded on stop.
private struct LiveTranscriptPanel: View {
    @ObservedObject var feed: LiveTranscriptFeed
    let providerName: String
    let notes: String
    let saveNotes: (String) -> Void
    let ask: (String) -> Void
    let copy: (String) -> Void
    @State private var search = ""
    @State private var question = ""
    @State private var draftNotes = ""

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            transcript
            Divider()
            notesEditor
            Divider()
            questions
        }
        .onAppear { draftNotes = notes }
    }

    private var notesEditor: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(String(localized: "Notas personales", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.caption.weight(.medium))
            TextEditor(text: $draftNotes)
                .frame(minHeight: 56, maxHeight: 90)
                .onChange(of: draftNotes) { saveNotes(draftNotes) }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .foregroundStyle(.red)
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "Transcripción en vivo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.headline)
                if let engine = feed.engine {
                    Text(feed.capturedSeconds > 0
                        ? String(localized: "\(engine) · audio enviado \(feed.sentSeconds.clock) de \(feed.capturedSeconds.clock) grabados", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                        : engine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .help(String(localized: "Solo se envían los tramos con voz de cada fuente; el proveedor cobra por el audio enviado.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                }
            }
            Spacer()
            TextField(String(localized: "Buscar en lo dicho", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $search)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 200)
            sourceState(String(localized: "Micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "mic", state: feed.microphoneState)
            sourceState(String(localized: "Sistema", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "speaker.wave.2", state: feed.systemAudioState)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private var isSearching: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }

    private var visibleSegments: [TranscriptSegment] {
        guard isSearching else { return feed.segments }
        let term = search.trimmingCharacters(in: .whitespaces)
        return feed.segments.filter {
            $0.text.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) != nil ||
                $0.speaker.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if isSearching {
                        Text(visibleSegments.isEmpty ? String(localized: "Sin coincidencias", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : String(localized: "\(visibleSegments.count) coincidencias", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if feed.segments.isEmpty && feed.microphonePartial.isEmpty && feed.systemAudioPartial.isEmpty {
                        Text(String(localized: "Esperando que alguien hable…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 40)
                    }
                    ForEach(visibleSegments) { segment in
                        line(speaker: segment.speaker, time: segment.startTime.timestamp, text: segment.text)
                    }
                    if !isSearching {
                        if !feed.microphonePartial.isEmpty {
                            line(speaker: TranscriptSpeaker.microphone, time: nil, text: feed.microphonePartial, isPartial: true)
                        }
                        if !feed.systemAudioPartial.isEmpty {
                            line(speaker: TranscriptSpeaker.generic(1), time: nil, text: feed.systemAudioPartial, isPartial: true)
                        }
                    }
                    Color.clear.frame(height: 1).id(Self.bottomID)
                }
                .padding(20)
                .frame(maxWidth: 820, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: feed.segments.count) { followIfLive(proxy) }
            .onChange(of: feed.microphonePartial) { followIfLive(proxy) }
            .onChange(of: feed.systemAudioPartial) { followIfLive(proxy) }
        }
    }

    private func followIfLive(_ proxy: ScrollViewProxy) {
        guard !isSearching else { return }
        proxy.scrollTo(Self.bottomID, anchor: .bottom)
    }

    private var questions: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !feed.questions.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(feed.questions) { item in
                                questionCard(item).id(item.id)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 240)
                    .onChange(of: feed.questions.count) {
                        if let last = feed.questions.last { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
            HStack(spacing: 8) {
                TextField(String(localized: "Pregunta sobre la reunión: ¿qué se acordó?, ¿qué preguntó Ana?…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $question)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(submit)
                Button(String(localized: "Preguntar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: submit)
                    .buttonStyle(.borderedProminent)
                    .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Text(String(localized: "Responde \(providerName) con lo transcrito hasta ahora y el contexto del proyecto. Las preguntas se guardan con la reunión.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: 820)
        .frame(maxWidth: .infinity)
    }

    private func submit() {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        ask(text)
        question = ""
    }

    private func questionCard(_ item: LiveQuestion) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.question).fontWeight(.semibold)
                Spacer()
                Text(item.askedAt.clock).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            switch item.state {
            case .pending:
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(String(localized: "Consultando…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).foregroundStyle(.secondary)
                }
            case .answered(let answer):
                Text(answer).textSelection(.enabled)
                Button(String(localized: "Copiar respuesta", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { copy(answer) }
                    .buttonStyle(.borderless)
                    .font(.caption)
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .font(.callout)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private static let bottomID = "live-transcript-bottom"

    private func line(speaker: String, time: String?, text: String, isPartial: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(speaker).font(.caption.weight(.semibold))
                if let time {
                    Text(time).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            Text(text)
                .italic(isPartial)
                .foregroundStyle(isPartial ? .secondary : .primary)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func sourceState(_ title: String, systemImage: String, state: LiveTranscriptionState?) -> some View {
        if let state {
            Label(state.label, systemImage: systemImage)
                .font(.caption)
                .foregroundStyle(color(for: state))
                .lineLimit(1)
                .help(String(localized: "\(title): \(state.label)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        }
    }

    private func color(for state: LiveTranscriptionState) -> Color {
        switch state {
        case .live: .green
        case .connecting, .reconnecting: .orange
        case .failed: .red
        case .finished: .secondary
        }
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
    @State private var collapsedSections: Set<UUID> = []
    @State private var activeSection: UUID?

    var body: some View {
        if let record = selectedRecord {
            GeometryReader { geometry in
            ScrollViewReader { proxy in
            HStack(alignment: .top, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    let report = record.report
                    VStack(alignment: .leading, spacing: 8) {
                        ViewThatFits(in: .horizontal) {
                            reportMetadata(record: record, showsEngine: true)
                            reportMetadata(record: record, showsEngine: false)
                        }
                    }

                    let isGeneralTemplate = record.templateID == ReportTemplate.general.id || record.templateID == ReportTemplate.generalSpanish.id
                    let highlights = isGeneralTemplate ? report.sections.filter { ["decisions", "tasks"].contains($0.key) && (!$0.items.isEmpty || !$0.text.isEmpty) } : []
                    if !highlights.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(String(localized: "Decisions and tasks", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.headline)
                            ForEach(highlights) { section in
                                VStack(alignment: .leading, spacing: 4) {
                                    Button(section.title) {
                                        collapsedSections.remove(section.id)
                                        proxy.scrollTo(section.id, anchor: .top)
                                    }.buttonStyle(.link)
                                    ForEach(Array(section.items.prefix(3).enumerated()), id: \.offset) { _, item in
                                        Text("• " + item).lineLimit(2)
                                    }
                                    if section.kind == .text && !section.text.isEmpty {
                                        Text(section.text).lineLimit(3)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .quipuCard()
                    }
                    ForEach(report.sections) { section in
                        DisclosureGroup(isExpanded: Binding(
                            get: { !collapsedSections.contains(section.id) },
                            set: { expanded in
                                if expanded { collapsedSections.remove(section.id) }
                                else { collapsedSections.insert(section.id) }
                            }
                        )) {
                        Group {
                            switch section.kind {
                            case .text:
                                ReportSection(title: "", items: [section.text], bullets: false)
                            case .list:
                                ReportSection(title: "", items: section.items)
                            }
                        }
                        .padding(.leading, 12)
                        } label: {
                            Text(section.title).font(.system(.headline, design: .default, weight: .semibold))
                        }
                        .padding(.top, 8)
                        .background(GeometryReader { sectionGeometry in
                            Color.clear.preference(key: ReportSectionPositionKey.self, value: [section.id: sectionGeometry.frame(in: .named("reportScroll")).minY])
                        })
                        .id(section.id)
                        Divider().opacity(0.45)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
                .frame(maxWidth: 800, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                        HStack(spacing: 8) {
                            if reportGroups.count > 1 {
                                Picker(String(localized: "Reporte", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: templateSelection) {
                                    ForEach(reportGroups) { group in
                                        Text(group.templateName).tag(group.id)
                                    }
                                }
                                .labelsHidden()
                                .frame(maxWidth: 230, alignment: .leading)
                            } else if let group = selectedGroup {
                                Label(group.templateName, systemImage: "doc.text")
                                    .font(.callout.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                            }
                            if session.status == .processing {
                                ProgressView().controlSize(.small)
                            }
                            Spacer(minLength: 8)
                            if geometry.size.width < 850, record.report.sections.count > 1 {
                                Menu {
                                    ForEach(record.report.sections) { section in
                                        Button(section.title) {
                                            collapsedSections.remove(section.id)
                                            activeSection = section.id
                                            withAnimation { proxy.scrollTo(section.id, anchor: .top) }
                                        }
                                    }
                                } label: {
                                    if geometry.size.width < 650 {
                                        Image(systemName: "list.bullet.indent")
                                    } else {
                                        Label(String(localized: "Sections", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "list.bullet.indent")
                                    }
                                }
                                .accessibilityLabel(String(localized: "Sections", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                                .accessibilityIdentifier("reportSectionsMenu")
                                .fixedSize()
                            }
                            Menu {
                                Menu(String(localized: "Regenerar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                                    ForEach(MeetingAnalysisProvider.allCases) { provider in
                                        Button(providerMenuLabel(provider)) {
                                            Task { await model.regenerateReport(session, record: record, provider: provider) }
                                        }
                                    }
                                }
                                Button(String(localized: "Copiar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { model.copyReport(record, from: session) }
                                Button(String(localized: "Exportar Markdown…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { model.exportReport(record, from: session) }
                                Button(String(localized: "Imprimir / Guardar como PDF…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { model.printReport(record, from: session) }
                                Divider()
                                Button(String(localized: "Eliminar reporte", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), role: .destructive) {
                                    Task { await model.deleteReport(record, from: session) }
                                }
                            } label: {
                                if geometry.size.width < 650 {
                                    Image(systemName: "ellipsis.circle")
                                } else {
                                    Label(String(localized: "Acciones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "ellipsis.circle")
                                }
                            }
                            .accessibilityLabel(String(localized: "Acciones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .menuStyle(.borderlessButton)
                            .fixedSize()
                            .help(String(localized: "Regenerar, copiar o exportar este reporte", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        }
                .controlSize(.small)
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
                .background(QuipuStyle.surface)
                .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.10)).frame(height: 1) }
            }
            .coordinateSpace(name: "reportScroll")
            .onPreferenceChange(ReportSectionPositionKey.self) { positions in
                let visible = positions.filter { $0.value <= 100 }.max { $0.value < $1.value }
                activeSection = visible?.key ?? positions.min { $0.value < $1.value }?.key
            }
            if geometry.size.width >= 850, record.report.sections.count > 1 {
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(String(localized: "On this page", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale).uppercased())
                            .font(.caption2.weight(.semibold))
                            .tracking(1)
                            .foregroundStyle(.secondary)
                            .padding(.bottom, 8)
                        ForEach(record.report.sections) { section in
                            Button {
                                collapsedSections.remove(section.id)
                                activeSection = section.id
                                withAnimation { proxy.scrollTo(section.id, anchor: .top) }
                            } label: {
                                HStack(alignment: .top, spacing: 8) {
                                    RoundedRectangle(cornerRadius: 1.5)
                                        .fill(activeSection == section.id ? QuipuStyle.accent : .clear)
                                        .frame(width: 3, height: 16)
                                        .accessibilityHidden(true)
                                    Text(section.title)
                                        .font(.caption.weight(activeSection == section.id ? .semibold : .regular))
                                        .foregroundStyle(activeSection == section.id ? Color.primary : Color.secondary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.vertical, 6)
                                .padding(.horizontal, 7)
                                .background(activeSection == section.id ? QuipuStyle.accent.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(width: 200)
                .background(QuipuStyle.surface.opacity(0.65))
                .accessibilityIdentifier("reportSectionSidebar")
            }
            }
            }
            }
        } else if session.status == .processing {
            ProcessingStateView(stage: processingStage, cancel: cancelProcessing)
        } else if session.status == .readyToProcess {
            VStack(spacing: 12) {
                EmptyStateView(
                    title: String(localized: "Grabación lista", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                    systemImage: "pause.circle",
                    message: String(localized: "El audio está guardado. Puedes iniciar otra reunión o procesar esta cuando te convenga.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                )
                Button(String(localized: "Procesar grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: retranscribe)
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("processRecording")
            }
        } else if session.status == .failed {
            VStack(spacing: 12) {
                EmptyStateView(
                    title: String(localized: "No se pudo procesar la reunión", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                    systemImage: "exclamationmark.triangle",
                    message: failureMessage
                )
                HStack {
                    if hasRecoverableAudio {
                        Button(String(localized: "Volver a transcribir", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: retranscribe)
                            .buttonStyle(.borderedProminent)
                    }
                    Button(String(localized: "Abrir carpeta", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: openFolder)
                    if session.errorMessage != nil {
                        Button(String(localized: "Copiar detalle", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: copyError)
                    }
                }
            }
        } else {
            VStack(spacing: 12) {
                EmptyStateView(
                    title: String(localized: "Aún no hay reportes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                    systemImage: "doc.badge.plus",
                    message: session.transcript == nil
                        ? String(localized: "Primero debe completarse la transcripción.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                        : String(localized: "Elige una o varias plantillas para analizar esta reunión.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                )
                if session.transcript == nil {
                    Button(String(localized: "Ver transcripción", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: showTranscript)
                        .buttonStyle(.borderedProminent)
                } else {
                    Button(String(localized: "Generar reportes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: generateReport)
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    private func reportMetadata(record: MeetingReportRecord, showsEngine: Bool) -> some View {
        HStack(spacing: 10) {
            if (selectedGroup?.records.count ?? 0) > 1 {
                Picker(String(localized: "Versión", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: reportSelection) {
                    ForEach(selectedGroup?.records ?? []) { item in
                        Text(versionLabel(for: item)).tag(item.id)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            Text(record.generatedAt.appFormatted(date: .abbreviated, time: .shortened))
            if showsEngine, let engine = record.report.engine {
                Text("·")
                Text(engine).lineLimit(1)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: true, vertical: false)
    }

    private var selectedRecord: MeetingReportRecord? {
        selectedGroup?.records.first { $0.id == selectedReportID } ?? selectedGroup?.records.first
    }

    private var hasRecoverableAudio: Bool {
        session.microphoneFileName != nil || session.systemAudioFileName != nil
    }

    private var failureMessage: String {
        let message = session.errorMessage ?? String(localized: "No se pudo completar el procesamiento de esta reunión.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        guard !hasRecoverableAudio else { return message }
        return String(localized: "\(message)\n\nNo hay archivos de audio disponibles para volver a transcribir esta reunión.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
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
        model.runtimeStatus.state(for: provider, configuration: model.customCLIConfiguration) == .ready ? provider.name : String(localized: "\(provider.name) (no disponible)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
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
        return String(localized: "Versión \(version)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
    }
}

private struct ReportSectionPositionKey: PreferenceKey {
    static var defaultValue: [UUID: CGFloat] = [:]
    static func reduce(value: inout [UUID: CGFloat], nextValue: () -> [UUID: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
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
            Text(String(localized: "Generar reportes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title2.bold())
            Text(String(localized: "Puedes ejecutar varias plantillas sobre la misma transcripción.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .foregroundStyle(.secondary)
            Picker(String(localized: "Motor", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $selectedProvider) {
                ForEach(MeetingAnalysisProvider.allCases) { provider in
                    Text(providerLabel(provider)).tag(provider)
                }
            }
            .onAppear { selectedProvider = model.analysisProvider }
            Label(String(localized: "The transcript is sent to the selected tool; that tool may send it to its provider.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "arrow.up.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
            List(templates) { template in
                Toggle(isOn: selectionBinding(for: template.id)) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(template.name).fontWeight(.medium)
                            if template.isBuiltIn {
                                Text(String(localized: "Incluida", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.caption2).foregroundStyle(.secondary)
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
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { dismiss() }
                Button(String(localized: "Generar \(selectedIDs.count) reportes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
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
        model.runtimeStatus.state(for: provider, configuration: model.customCLIConfiguration) == .ready ? provider.name : String(localized: "\(provider.name) (no disponible)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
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
            let visibleSegments = filteredSegments(from: transcript)
            // Keep the scrolling path deliberately lightweight. A transcript can have thousands
            // of segments, and applying text selection plus AppKit menus/buttons to every row
            // makes `List` spend substantial time creating and updating controls while scrolling.
            List(visibleSegments, selection: $selectedSegmentID) { segment in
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
                        copiedMessage = String(localized: "Segmento copiado", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                    }
                )
                .tag(segment.id)
            }
            .overlay {
                if visibleSegments.isEmpty {
                    ContentUnavailableView(
                        String(localized: "No matching segments", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                        systemImage: "text.magnifyingglass",
                        description: Text(String(localized: "Try a different search or speaker.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    )
                }
            }
            .safeAreaInset(edge: .top) {
                VStack(spacing: 0) {
                    if let diarizationStatus, !diarizationStatus.isSuccessful {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle")
                            VStack(alignment: .leading, spacing: 3) {
                                Text(diarizationStatus.label).font(.caption.weight(.semibold))
                                if let detectedSpeakerCount {
                                    Text(String(localized: "· \(detectedSpeakerCount) hablantes detectados", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.caption)
                                }
                                if let diarizationDetail { Text(diarizationDetail).font(.caption).lineLimit(2) }
                            }
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(.orange)
                        .padding(.bottom, 10)
                    }
                    HStack(spacing: 12) {
                        Menu {
                            Button(String(localized: "Todos los hablantes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                                selectedSpeaker = nil
                            }
                            Divider()
                            ForEach(Array(Set(transcript.segments.map { TranscriptSpeaker.canonical($0.speaker) })).sorted(), id: \.self) { speaker in
                                Button {
                                    selectedSpeaker = speaker
                                } label: {
                                    if selectedSpeaker == speaker {
                                        Label(TranscriptSpeaker.display(speaker), systemImage: "checkmark")
                                    } else {
                                        Text(TranscriptSpeaker.display(speaker))
                                    }
                                }
                            }
                        } label: {
                            Label(selectedSpeaker.map { TranscriptSpeaker.display($0) } ?? String(localized: "Todos los hablantes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "person.2")
                        }
                        .help(String(localized: "Filtrar segmentos por hablante", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))

                        Spacer(minLength: 8)
                        if let copiedMessage { Text(copiedMessage).font(.caption).foregroundStyle(.secondary) }
                        Button(String(localized: "Copiar transcripción", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "doc.on.doc") {
                            copyTranscript()
                            copiedMessage = String(localized: "Transcripción copiada", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                        }
                        Menu {
                            Button(String(localized: "Deshacer", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "arrow.uturn.backward", action: undo)
                                .disabled(!canUndo)
                                .keyboardShortcut("z", modifiers: .command)
                            Button(String(localized: "Rehacer", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "arrow.uturn.forward", action: redo)
                                .disabled(!canRedo)
                                .keyboardShortcut("z", modifiers: [.command, .shift])
                            Divider()
                            Button(String(localized: "Copiar segmento", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "doc.on.doc") {
                                guard let selectedSegmentID,
                                      let segment = transcript.segments.first(where: { $0.id == selectedSegmentID }) else { return }
                                copySegment(segment)
                                copiedMessage = String(localized: "Segmento copiado", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                            }
                            .disabled(selectedSegmentID == nil)
                            .keyboardShortcut("c", modifiers: .command)
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .accessibilityLabel(String(localized: "Opciones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    }
                    .font(.callout)
                    .controlSize(.small)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background(QuipuStyle.surface)
                .overlay(alignment: .bottom) { Divider() }
            }
            .safeAreaInset(edge: .bottom) {
                Text(String(localized: "Motor: \(transcript.engine)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(8)
                    .frame(maxWidth: .infinity)
                    .background(.bar)
            }
            .searchable(text: $searchText, prompt: String(localized: "Buscar en la transcripción", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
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
                    title: String(localized: "Sin transcripción", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                    systemImage: "text.quote",
                    message: String(localized: "Procesa la grabación para revisar, buscar y corregir la conversación.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
                )
                Button(String(localized: "Procesar grabación", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: processRecording)
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private func filteredSegments(from transcript: MeetingTranscript) -> [TranscriptSegment] {
        transcript.segments.filter { segment in
            let matchesSpeaker = selectedSpeaker.map { TranscriptSpeaker.canonical(segment.speaker) == $0 } ?? true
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
                .font(.caption.monospacedDigit().weight(.medium))
                .foregroundStyle(.secondary)
                .frame(width: 54, height: 26)
                .background(QuipuStyle.panel, in: RoundedRectangle(cornerRadius: 7))
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(speakerColor)
                        .frame(width: 7, height: 7)
                        .accessibilityHidden(true)
                    speakerLabel
                        .font(.caption.bold())
                        .fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(speakerColor)
                }
                HStack(alignment: .top, spacing: 6) {
                    transcriptText
                    Spacer(minLength: 0)
                    if isSelected {
                        actionButtons
                    }
                }
            }
        }
        .frame(maxWidth: 800, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var speakerLabel: some View {
        if isSelected {
            Menu(TranscriptSpeaker.display(segment.speaker)) {
                ForEach(speakerChoices, id: \.self) { name in
                    Button(name) { renameSpeaker(segment.speaker, name) }
                }
            }
            .menuStyle(.borderlessButton)
        } else {
            Text(TranscriptSpeaker.display(segment.speaker))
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
        let palette: [Color] = [QuipuStyle.accent, .teal, .indigo, .brown]
        return palette[abs(hash) % palette.count]
    }

    private var actionButtons: some View {
        HStack(spacing: 6) {
            Button(action: edit) {
                Image(systemName: "pencil")
            }
            .buttonStyle(.borderless)
            .help(String(localized: "Editar este segmento", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
            Button(action: copy) {
                Image(systemName: "doc.on.doc")
            }
            .buttonStyle(.borderless)
            .help(String(localized: "Copiar este segmento", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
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
            Text(String(localized: "Editar segmento \(segment.startTime.timestamp)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.headline)
            TextEditor(text: $text).font(.body).frame(minHeight: 140)
            HStack {
                Spacer()
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { dismiss() }
                Button(String(localized: "Guardar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { save(); dismiss() }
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
            Text(String(localized: "Fuentes de audio", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .font(.headline)
            AudioFileRow(
                title: String(localized: "Micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                fileName: session.microphoneFileName,
                validation: validation(for: session.microphoneFileName),
                icon: "mic"
            )
            AudioFileRow(
                title: String(localized: "Audio del sistema", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale),
                fileName: session.systemAudioFileName,
                validation: validation(for: session.systemAudioFileName),
                icon: "speaker.wave.2"
            )
            Text(String(localized: "Las fuentes se guardan por separado dentro de la carpeta local de esta sesión.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .font(.caption)
                .foregroundStyle(.secondary)
            Button(String(localized: "Mostrar archivos en Finder", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: openFolder)
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: 760, alignment: .leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
            Text(stage?.label ?? String(localized: "Procesando reunión…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.headline)
            Text(String(localized: "Puedes seguir usando Quipu; la reunión se actualizará al terminar.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .font(.callout)
                .foregroundStyle(.secondary)
            Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: cancel)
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
        VStack(alignment: .leading, spacing: 12) {
            if !title.isEmpty { Text(title).font(.title3.bold()) }
            if items.isEmpty || items.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                Text(String(localized: "No se identificaron elementos.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if !bullets, items.count == 1, let entries = numberedEntries(in: items[0]) {
                ForEach(entries.indices, id: \.self) { index in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(entries[index].marker)
                            .monospacedDigit()
                            .foregroundStyle(QuipuStyle.accent)
                            .frame(minWidth: 24, alignment: .trailing)
                        Text(entries[index].text).lineSpacing(5).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                ForEach(items.indices, id: \.self) { index in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        if bullets {
                            Text("•")
                                .foregroundStyle(QuipuStyle.accent)
                                .accessibilityHidden(true)
                        }
                        Text(items[index]).lineSpacing(5).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Some providers return ordered lists in a text section. Only interpret a complete,
    /// consecutive sequence starting at 1; otherwise leave the original text untouched.
    private func numberedEntries(in text: String) -> [(marker: String, text: String)]? {
        guard let pattern = try? NSRegularExpression(pattern: #"(?<!\S)([0-9]{1,3})([.)])\s+"#) else { return nil }
        let fullRange = NSRange(text.startIndex..., in: text)
        let matches = pattern.matches(in: text, range: fullRange)
        guard matches.count >= 2,
              let firstRange = Range(matches[0].range, in: text),
              text[..<firstRange.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }

        var entries: [(marker: String, text: String)] = []
        for (index, match) in matches.enumerated() {
            guard let numberRange = Range(match.range(at: 1), in: text),
                  Int(text[numberRange]) == index + 1,
                  let matchRange = Range(match.range, in: text),
                  let markerRange = Range(NSRange(location: match.range.location, length: match.range(at: 2).location + match.range(at: 2).length - match.range.location), in: text) else { return nil }
            let end = index + 1 < matches.count ? Range(matches[index + 1].range, in: text)!.lowerBound : text.endIndex
            let body = text[matchRange.upperBound..<end].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !body.isEmpty else { return nil }
            entries.append((String(text[markerRange]), body))
        }
        return entries
    }
}

private struct AudioFileRow: View {
    let title: String
    let fileName: String?
    let validation: AudioFileValidation?
    let icon: String

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(QuipuStyle.accent)
                .frame(width: 42, height: 42)
                .background(QuipuStyle.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).fontWeight(.semibold)
                Text(fileName ?? String(localized: "No conservado", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.caption).foregroundStyle(.secondary)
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
        if let duration = validation.duration { detail += String(localized: " · \(duration.clock)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) }
        if let byteCount = validation.byteCount { detail += String(localized: " · \(ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file))", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) }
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
            Text(String(localized: "Gestionar hablantes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.title2.bold())
            Text(String(localized: "Los cambios se aplicarán a todos los segmentos de cada hablante.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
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
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { dismiss() }
                Button(String(localized: "Guardar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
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

private struct SessionParticipantsSheet: View {
    let session: MeetingSession
    let people: [OrganizationPerson]
    let initialLinks: [String: UUID]
    let hasOrganization: Bool
    let createPerson: (String) -> UUID?
    let saveParticipants: ([String], [String: UUID]) async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var participants: [ParticipantDraft]
    @State private var availablePeople: [OrganizationPerson]

    private struct ParticipantDraft: Identifiable {
        var id = UUID()
        var name: String
        var personID: UUID?
    }

    init(session: MeetingSession, people: [OrganizationPerson], initialLinks: [String: UUID], hasOrganization: Bool, createPerson: @escaping (String) -> UUID?, saveParticipants: @escaping ([String], [String: UUID]) async -> Void) {
        self.session = session
        self.people = people
        self.initialLinks = initialLinks
        self.hasOrganization = hasOrganization
        self.createPerson = createPerson
        self.saveParticipants = saveParticipants
        _participants = State(initialValue: session.participants.map { name in
            ParticipantDraft(name: name, personID: initialLinks.first(where: { $0.key.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame })?.value)
        })
        _availablePeople = State(initialValue: people)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(String(localized: "Participantes de la sesión", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .font(.title2.bold())
            Text(String(localized: "Registra quién participó y vincula cada nombre con su perfil. Estas asociaciones quedan en esta Mac.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .foregroundStyle(.secondary)
            if !hasOrganization {
                Label(String(localized: "Asocia el proyecto a una organización para vincular perfiles.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "building.2")
                    .font(.callout).foregroundStyle(.secondary)
            }
            List {
                ForEach($participants) { $participant in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            TextField(String(localized: "Nombre del participante", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $participant.name)
                            if participant.personID == nil && !participant.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Button(String(localized: "Crear perfil", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                                    if let personID = createPerson(participant.name) {
                                        participant.personID = personID
                                        if !availablePeople.contains(where: { $0.id == personID }) {
                                            availablePeople.append(OrganizationPerson(id: personID, name: participant.name))
                                        }
                                    }
                                }
                                .disabled(!hasOrganization)
                            }
                            Button {
                                participants.removeAll { $0.id == participant.id }
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help(String(localized: "Quitar participante", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                            .accessibilityLabel(String(localized: "Quitar participante", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                        }
                        Picker(String(localized: "Vincular con perfil", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), selection: $participant.personID) {
                            Text(String(localized: "Sin vincular", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).tag(Optional<UUID>.none)
                            ForEach(availablePeople) { person in
                                Text([person.name, person.email ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")).tag(Optional(person.id))
                            }
                        }
                        .disabled(availablePeople.isEmpty)
                    }
                    .padding(.vertical, 4)
                }
                .onDelete { participants.remove(atOffsets: $0) }
            }
            Button(String(localized: "Agregar participante", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), systemImage: "plus") {
                participants.append(ParticipantDraft(name: "", personID: nil))
            }
            HStack {
                Spacer()
                Button(String(localized: "Cancelar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) { dismiss() }
                Button(String(localized: "Guardar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                    let names = participants.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                    var links: [String: UUID] = [:]
                    for participant in participants {
                        let name = participant.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !name.isEmpty, let personID = participant.personID { links[name] = personID }
                    }
                    Task {
                        await saveParticipants(names, links)
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 560, height: 560)
    }
}

private struct SessionNotesEditor: View {
    @EnvironmentObject private var model: AppModel
    let session: MeetingSession
    @State private var notes = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(String(localized: "Notas personales", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.headline)
            Text(String(localized: "Estas notas se guardan con la reunión y se incluyen en el informe como dato no confiable.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                .font(.caption)
                .foregroundStyle(.secondary)
            TextEditor(text: $notes)
                .font(.body)
            Button(String(localized: "Guardar notas", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) {
                Task { await model.updatePersonalNotes(notes, in: session) }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(24)
        .onAppear { notes = session.personalNotes ?? "" }
        .onChange(of: session.personalNotes) { notes = session.personalNotes ?? "" }
    }
}

private struct SessionQuestionsView: View {
    @EnvironmentObject private var model: AppModel
    let session: MeetingSession
    @State private var question = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "Preguntas de la reunión", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).font(.headline)
            if session.transcript == nil {
                Text(String(localized: "Transcribe la reunión para preguntar sobre el texto final.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    .foregroundStyle(.secondary)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(session.questions ?? []) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.question).fontWeight(.semibold)
                            switch item.state {
                            case .pending: Text(String(localized: "Consultando…", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)).foregroundStyle(.secondary)
                            case .answered(let answer): Text(answer).textSelection(.enabled)
                            case .failed(let message): Text(message).foregroundStyle(.orange)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                TextField(String(localized: "Pregunta sobre esta reunión", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), text: $question)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(submit)
                Button(String(localized: "Preguntar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale), action: submit)
                    .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty || session.transcript == nil)
            }
        }
        .padding(24)
    }

    private func submit() {
        let text = question
        question = ""
        Task { await model.askSessionQuestion(text, session: session) }
    }
}
