import Foundation

/// Defines which saved capture tracks participate when a meeting is transcribed again.
/// The preferred mode for a shared room keeps the call track and removes echoed phrases
/// from the microphone track.
enum TranscriptSourceMode: String, CaseIterable, Identifiable, Sendable {
    case systemOnly
    case microphoneOnly
    case bothDeduplicated
    case both

    var id: String { rawValue }

    var title: String {
        switch self {
        case .systemOnly: String(localized: "Solo audio del sistema", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .microphoneOnly: String(localized: "Solo micrófono", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .bothDeduplicated: String(localized: "Ambas pistas · eliminar repeticiones", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .both: String(localized: "Ambas pistas · sin filtrar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }

    var detail: String {
        switch self {
        case .systemOnly: String(localized: "Recomendado si el micrófono también captó el altavoz.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .microphoneOnly: String(localized: "Usa únicamente lo recogido por tu micrófono.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .bothDeduplicated: String(localized: "Conserva intervenciones únicas del micrófono y prioriza el audio de la llamada cuando se repite una frase.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .both: String(localized: "Mantiene todas las frases de las dos pistas.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }
}

/// Immutable provenance for a unified meeting. Keeping this in metadata makes the generated
/// session auditable without ever changing or deleting its original recordings.
struct RecordingPart: Codable, Hashable, Sendable, Identifiable {
    var id: UUID
    var title: String
    var duration: TimeInterval
}

/// Stable analysis-provider identifier; presentation metadata is declared in one list.
struct MeetingAnalysisProvider: RawRepresentable, CaseIterable, Identifiable, Hashable, Sendable {
    let rawValue: String
    init?(rawValue: String) { self.rawValue = rawValue }

    static let codex = Self(rawValue: "codex")!
    static let claude = Self(rawValue: "claude")!
    static let bob = Self(rawValue: "bob")!
    static let custom = Self(rawValue: "custom")!

    struct Description {
        let id: MeetingAnalysisProvider
        let name: String
    }
    static var descriptions: [Description] {
        [Description(id: .codex, name: "Codex CLI"),
         Description(id: .claude, name: "Claude CLI"),
         Description(id: .bob, name: "IBM Bob CLI"),
         Description(id: .custom, name: String(localized: "CLI personalizado", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))]
    }
    static var allCases: [Self] { descriptions.map(\.id) }
    var id: Self { self }
    var name: String { Self.descriptions.first { $0.id == self }?.name ?? rawValue }
}

enum SpeakerActivitySource: String, Codable, Hashable, Sendable {
    case accessibility
    case captions
    case inferred
}

struct SpeakerActivityEvent: Codable, Hashable, Sendable {
    var timestamp: TimeInterval
    var speakers: [String]
    var source: SpeakerActivitySource
    var confidence: Double
}

enum ReportSectionKind: String, Codable, Hashable, Sendable {
    case text
    case list
}

/// Defines one section a template asks the analysis engine to fill in.
/// `key` is the stable JSON field name sent to and expected back from the model;
/// `title` is what's shown in the UI and in exported markdown.
struct ReportSectionSpec: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var key: String
    var title: String
    var kind: ReportSectionKind

    init(id: UUID = UUID(), key: String, title: String, kind: ReportSectionKind) {
        self.id = id
        self.key = key
        self.title = title
        self.kind = kind
    }

    /// The sections every template had before templates could define their own —
    /// used as the default for `.general` and for templates saved before this feature existed.
    static let defaultSections: [ReportSectionSpec] = [
        ReportSectionSpec(key: "executiveSummary", title: "Executive summary", kind: .text),
        ReportSectionSpec(key: "topics", title: "Topics discussed", kind: .list),
        ReportSectionSpec(key: "decisions", title: "Decisions", kind: .list),
        ReportSectionSpec(key: "tasks", title: "Tasks and owners", kind: .list),
        ReportSectionSpec(key: "commitments", title: "Dates and commitments", kind: .list),
        ReportSectionSpec(key: "risks", title: "Risks and open issues", kind: .list),
        ReportSectionSpec(key: "nextSteps", title: "Next steps", kind: .list)
    ]

    /// Derives a stable JSON key from a section title (e.g. "Riesgos legales" -> "riesgosLegales"),
    /// falling back to a UUID-based key if the title has no usable characters.
    static func key(from title: String) -> String {
        let words = title
            .folding(options: [.diacriticInsensitive], locale: .current)
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        guard !words.isEmpty else { return "section\(UUID().uuidString.prefix(8))" }
        let head = words[0].lowercased()
        let tail = words.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst().lowercased() }
        return ([head] + tail).joined()
    }

    /// Like `key(from:)`, but appends a numeric suffix if needed so it doesn't collide with
    /// an already-used key — two sections can't share the JSON field the model fills in.
    static func uniqueKey(from title: String, excluding existingKeys: Set<String>) -> String {
        let base = key(from: title)
        guard existingKeys.contains(base) else { return base }
        var suffix = 2
        while existingKeys.contains("\(base)\(suffix)") { suffix += 1 }
        return "\(base)\(suffix)"
    }
}

struct ReportTemplate: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    var instructions: String
    var isBuiltIn: Bool
    var sections: [ReportSectionSpec]

    init(
        id: UUID = UUID(),
        name: String,
        instructions: String,
        isBuiltIn: Bool = false,
        sections: [ReportSectionSpec] = ReportSectionSpec.defaultSections
    ) {
        self.id = id
        self.name = name
        self.instructions = instructions
        self.isBuiltIn = isBuiltIn
        self.sections = sections
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, instructions, isBuiltIn, sections
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        instructions = try container.decode(String.self, forKey: .instructions)
        isBuiltIn = try container.decodeIfPresent(Bool.self, forKey: .isBuiltIn) ?? false
        // Templates saved before custom sections existed have no `sections` key.
        sections = try container.decodeIfPresent([ReportSectionSpec].self, forKey: .sections)
            ?? ReportSectionSpec.defaultSections
    }

    static let generalSpanish = ReportTemplate(
        id: UUID(uuidString: "B8743F4B-015E-4E58-9474-E6816F108880")!,
        name: "Reporte general (español)",
        instructions: "Redacta el reporte en español. Resume los temas principales y destaca decisiones, tareas, responsables, fechas, riesgos y próximos pasos.",
        isBuiltIn: true,
        sections: zip(ReportSectionSpec.defaultSections, ["Resumen ejecutivo", "Temas tratados", "Decisiones", "Tareas y responsables", "Fechas y compromisos", "Riesgos y asuntos pendientes", "Próximos pasos"]).map {
            ReportSectionSpec(key: $0.0.key, title: $0.1, kind: $0.0.kind)
        }
    )

    static let general = ReportTemplate(
        id: UUID(uuidString: "73A1C33D-99C6-4F65-8D29-DB4BA57194FC")!,
        name: "General report",
        instructions: "Summarize the main topics and highlight decisions, tasks, owners, dates, risks, and next steps.",
        isBuiltIn: true,
        sections: ReportSectionSpec.defaultSections
    )

    static let followUpSpanish = ReportTemplate(
        id: UUID(uuidString: "C1A0F0A1-6B2E-4D77-9C3A-1F8E2B4D6A90")!,
        name: "Seguimiento (español)",
        instructions: "Redacta en español un borrador de seguimiento para enviar después de la reunión. Incluye un saludo breve, los acuerdos, las tareas con responsable y fecha cuando existan, y los puntos abiertos. No inventes destinatarios ni compromisos.",
        isBuiltIn: true,
        sections: [
            ReportSectionSpec(key: "greeting", title: "Saludo", kind: .text),
            ReportSectionSpec(key: "agreements", title: "Acuerdos", kind: .list),
            ReportSectionSpec(key: "tasks", title: "Tareas y responsables", kind: .list),
            ReportSectionSpec(key: "openItems", title: "Pendientes", kind: .list),
            ReportSectionSpec(key: "closing", title: "Cierre", kind: .text)
        ]
    )

    static let followUp = ReportTemplate(
        id: UUID(uuidString: "A9D4E2C8-1B70-4F35-8E21-7C6A5D4B3F10")!,
        name: "Follow-up draft",
        instructions: "Write a follow-up draft to send after the meeting. Include a short greeting, the agreements, tasks with owners and dates when stated, and open items. Do not invent recipients or commitments.",
        isBuiltIn: true,
        sections: [
            ReportSectionSpec(key: "greeting", title: "Greeting", kind: .text),
            ReportSectionSpec(key: "agreements", title: "Agreements", kind: .list),
            ReportSectionSpec(key: "tasks", title: "Tasks and owners", kind: .list),
            ReportSectionSpec(key: "openItems", title: "Open items", kind: .list),
            ReportSectionSpec(key: "closing", title: "Closing", kind: .text)
        ]
    )

    static var builtIns: [ReportTemplate] { [.general, .generalSpanish, .followUp, .followUpSpanish] }
}

struct MeetingReportRecord: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var templateID: UUID?
    var templateName: String
    var templateInstructions: String?
    var generatedAt: Date = .now
    var report: MeetingReport
}

enum SpeakerDiarizationStatus: String, Codable, Hashable, Sendable {
    case applied
    case notNeeded
    case unavailable
    case failed
    case noSpeakersDetected

    var label: String {
        switch self {
        case .applied: String(localized: "Hablantes identificados", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .notNeeded: String(localized: "Identificación de hablantes no necesaria", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .unavailable: String(localized: "Identificación de hablantes no disponible", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .failed: String(localized: "No se pudo identificar hablantes", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .noSpeakersDetected: String(localized: "No se detectaron hablantes distintos", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }

    var isSuccessful: Bool { self == .applied || self == .notNeeded }
}

enum AudioFileValidationStatus: String, Codable, Hashable, Sendable {
    case valid
    case missing
    case empty
    case unreadable

    var label: String {
        switch self {
        case .valid: String(localized: "Lista para procesar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .missing: String(localized: "Archivo no encontrado", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .empty: String(localized: "Sin audio utilizable", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .unreadable: String(localized: "No se puede abrir", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }

    var isUsable: Bool { self == .valid }
}

struct AudioFileValidation: Codable, Hashable, Sendable {
    var fileName: String
    var status: AudioFileValidationStatus
    var duration: TimeInterval?
    var byteCount: Int64?
}

/// A question about a meeting, asked while recording or afterwards. Saved with the session.
struct LiveQuestion: Identifiable, Equatable, Codable, Hashable, Sendable {
    enum State: Equatable, Codable, Hashable, Sendable {
        case pending
        case answered(String)
        case failed(String)

        private enum CodingKeys: String, CodingKey { case kind, text }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            switch try container.decode(String.self, forKey: .kind) {
            case "answered": self = .answered(try container.decode(String.self, forKey: .text))
            case "failed": self = .failed(try container.decode(String.self, forKey: .text))
            default: self = .pending
            }
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            switch self {
            case .pending:
                try container.encode("pending", forKey: .kind)
            case .answered(let text):
                try container.encode("answered", forKey: .kind)
                try container.encode(text, forKey: .text)
            case .failed(let text):
                try container.encode("failed", forKey: .kind)
                try container.encode(text, forKey: .text)
            }
        }
    }

    var id: UUID
    var question: String
    var askedAt: TimeInterval
    var state: State

    init(id: UUID = UUID(), question: String, askedAt: TimeInterval, state: State = .pending) {
        self.id = id
        self.question = question
        self.askedAt = askedAt
        self.state = state
    }
}

struct MeetingSession: Identifiable, Codable, Hashable, Sendable {
    enum Status: String, Codable, Sendable {
        case recording
        case readyToProcess
        case processing
        case completed
        case failed

        var label: String {
            switch self {
            case .recording: String(localized: "Grabando", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .readyToProcess: String(localized: "Lista para procesar", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .processing: String(localized: "Procesando", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .completed: String(localized: "Completada", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .failed: String(localized: "Error", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            }
        }
    }

    var id: UUID
    /// Nil is intentionally treated as `MeetingProject.defaultID` for sessions saved before
    /// projects existed.
    var projectID: UUID?
    var title: String
    var startedAt: Date
    var duration: TimeInterval
    var participants: [String]
    var status: Status
    var microphoneFileName: String?
    var systemAudioFileName: String?
    /// Wall-clock markers captured immediately after each recorder starts. They let the
    /// transcript place independently-recorded sources on the same meeting timeline.
    var microphoneStartedAt: Date?
    var systemAudioStartedAt: Date?
    var recordingOptions: RecordingOptions?
    var recordingParts: [RecordingPart]?
    var audioValidations: [AudioFileValidation]?
    var diarizationStatus: SpeakerDiarizationStatus?
    var diarizationDetail: String?
    var detectedSpeakerCount: Int?
    var speakerActivity: [SpeakerActivityEvent]?
    var transcript: MeetingTranscript?
    var reports: [MeetingReportRecord]?
    /// Campo anterior conservado para poder abrir sesiones creadas por versiones previas.
    var report: MeetingReport?
    var errorMessage: String?
    /// Notes the recorder writes during or after the meeting. Optional so older sessions still decode.
    var personalNotes: String?
    /// Questions asked during or after the meeting, kept with the session.
    var questions: [LiveQuestion]?

    init(
        id: UUID = UUID(),
        projectID: UUID? = MeetingProject.defaultID,
        title: String = "New meeting",
        startedAt: Date = .now,
        duration: TimeInterval = 0,
        participants: [String] = [],
        status: Status = .recording,
        microphoneFileName: String? = nil,
        systemAudioFileName: String? = nil,
        microphoneStartedAt: Date? = nil,
        systemAudioStartedAt: Date? = nil,
        recordingOptions: RecordingOptions? = nil,
        recordingParts: [RecordingPart]? = nil,
        audioValidations: [AudioFileValidation]? = nil,
        diarizationStatus: SpeakerDiarizationStatus? = nil,
        diarizationDetail: String? = nil,
        detectedSpeakerCount: Int? = nil,
        speakerActivity: [SpeakerActivityEvent]? = nil,
        transcript: MeetingTranscript? = nil,
        reports: [MeetingReportRecord]? = nil,
        report: MeetingReport? = nil,
        errorMessage: String? = nil,
        personalNotes: String? = nil,
        questions: [LiveQuestion]? = nil
    ) {
        self.id = id
        self.projectID = projectID
        self.title = title
        self.startedAt = startedAt
        self.duration = duration
        self.participants = participants
        self.status = status
        self.microphoneFileName = microphoneFileName
        self.systemAudioFileName = systemAudioFileName
        self.microphoneStartedAt = microphoneStartedAt
        self.systemAudioStartedAt = systemAudioStartedAt
        self.recordingOptions = recordingOptions
        self.recordingParts = recordingParts
        self.audioValidations = audioValidations
        self.diarizationStatus = diarizationStatus
        self.diarizationDetail = diarizationDetail
        self.detectedSpeakerCount = detectedSpeakerCount
        self.speakerActivity = speakerActivity
        self.transcript = transcript
        self.reports = reports
        self.report = report
        self.errorMessage = errorMessage
        self.personalNotes = personalNotes
        self.questions = questions
    }

    var reportRecords: [MeetingReportRecord] {
        if let reports, !reports.isEmpty { return reports }
        guard let report else { return [] }
        return [MeetingReportRecord(
            id: id,
            templateID: nil,
            templateName: "General report",
            templateInstructions: ReportTemplate.general.instructions,
            report: report
        )]
    }

    /// Adds a newly generated report. Always writes to the modern `reports` array and clears
    /// the legacy single-`report` field, so `reportRecords` never returns both — centralizing
    /// this invariant avoids repeating "write reports, then nil out report" at every call site.
    mutating func addReport(_ record: MeetingReportRecord) {
        reports = reportRecords + [record]
        report = nil
    }

    /// Replaces an existing report by id (or appends it if not found). Same invariant as `addReport`.
    mutating func replaceReport(_ record: MeetingReportRecord) {
        var records = reportRecords
        if let index = records.firstIndex(where: { $0.id == record.id }) {
            records[index] = record
        } else {
            records.append(record)
        }
        reports = records
        report = nil
    }

    /// Removes a report by id. Same invariant as `addReport`.
    mutating func removeReport(id: UUID) {
        reports = reportRecords.filter { $0.id != id }
        report = nil
    }
}

struct TranscriptSegment: Identifiable, Codable, Hashable, Sendable {
    var id: UUID = UUID()
    var startTime: TimeInterval
    var endTime: TimeInterval
    var speaker: String
    var text: String
}

struct MeetingTranscript: Codable, Hashable, Sendable {
    var segments: [TranscriptSegment]
    var engine: String
    var createdAt: Date = .now

    var plainText: String {
        segments.map { "[\($0.startTime.timestamp)] \($0.speaker): \($0.text)" }.joined(separator: "\n")
    }
}

/// One filled-in section of a generated report — the content counterpart to `ReportSectionSpec`.
struct ReportSectionContent: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var key: String
    var title: String
    var kind: ReportSectionKind
    var text: String
    var items: [String]

    init(id: UUID = UUID(), key: String, title: String, kind: ReportSectionKind, text: String = "", items: [String] = []) {
        self.id = id
        self.key = key
        self.title = title
        self.kind = kind
        self.text = text
        self.items = items
    }

    /// Builds report sections from a raw `{key: value}` JSON object returned by an analysis
    /// engine, following the shape (`text` vs `list`) each spec declares. Used by every
    /// `MeetingAnalysisService` so the JSON contract can vary per template.
    static func parse(from json: [String: Any], specs: [ReportSectionSpec]) -> [ReportSectionContent] {
        specs.map { spec in
            switch spec.kind {
            case .text:
                return ReportSectionContent(
                    key: spec.key, title: spec.title, kind: .text,
                    text: json[spec.key] as? String ?? ""
                )
            case .list:
                let raw = json[spec.key] as? [Any] ?? []
                return ReportSectionContent(
                    key: spec.key, title: spec.title, kind: .list,
                    items: raw.compactMap { $0 as? String }
                )
            }
        }
    }
}

struct MeetingReport: Codable, Hashable, Sendable {
    var title: String
    var date: Date
    var duration: TimeInterval
    var participants: [String]
    var sections: [ReportSectionContent]
    var engine: String? = nil

    init(
        title: String,
        date: Date,
        duration: TimeInterval,
        participants: [String],
        sections: [ReportSectionContent],
        engine: String? = nil
    ) {
        self.title = title
        self.date = date
        self.duration = duration
        self.participants = participants
        self.sections = sections
        self.engine = engine
    }

    /// Convenience initializer for the fixed 7-section shape every report used before templates
    /// could define their own sections. Kept so callers that only ever produce that shape
    /// (older analysis code, tests) don't need to build `ReportSectionContent` by hand.
    init(
        title: String,
        date: Date,
        duration: TimeInterval,
        participants: [String],
        executiveSummary: String,
        topics: [String],
        decisions: [String],
        tasks: [String],
        commitments: [String],
        risks: [String],
        nextSteps: [String],
        engine: String? = nil
    ) {
        self.init(
            title: title,
            date: date,
            duration: duration,
            participants: participants,
            sections: [
                ReportSectionContent(key: "executiveSummary", title: "Executive summary", kind: .text, text: executiveSummary),
                ReportSectionContent(key: "topics", title: "Topics discussed", kind: .list, items: topics),
                ReportSectionContent(key: "decisions", title: "Decisions", kind: .list, items: decisions),
                ReportSectionContent(key: "tasks", title: "Tasks and owners", kind: .list, items: tasks),
                ReportSectionContent(key: "commitments", title: "Dates and commitments", kind: .list, items: commitments),
                ReportSectionContent(key: "risks", title: "Risks and open issues", kind: .list, items: risks),
                ReportSectionContent(key: "nextSteps", title: "Next steps", kind: .list, items: nextSteps)
            ],
            engine: engine
        )
    }

    private enum CodingKeys: String, CodingKey {
        case title, date, duration, participants, sections, engine
        case executiveSummary, topics, decisions, tasks, commitments, risks, nextSteps
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = try container.decode(String.self, forKey: .title)
        date = try container.decode(Date.self, forKey: .date)
        duration = try container.decode(TimeInterval.self, forKey: .duration)
        participants = try container.decodeIfPresent([String].self, forKey: .participants) ?? []
        engine = try container.decodeIfPresent(String.self, forKey: .engine)
        if let decoded = try container.decodeIfPresent([ReportSectionContent].self, forKey: .sections) {
            sections = decoded
        } else {
            // Reports saved before templates could define their own sections used a fixed schema.
            sections = [
                ReportSectionContent(
                    key: "executiveSummary", title: "Resumen ejecutivo", kind: .text,
                    text: try container.decodeIfPresent(String.self, forKey: .executiveSummary) ?? ""
                ),
                ReportSectionContent(
                    key: "topics", title: "Temas tratados", kind: .list,
                    items: try container.decodeIfPresent([String].self, forKey: .topics) ?? []
                ),
                ReportSectionContent(
                    key: "decisions", title: "Decisiones", kind: .list,
                    items: try container.decodeIfPresent([String].self, forKey: .decisions) ?? []
                ),
                ReportSectionContent(
                    key: "tasks", title: "Tareas y responsables", kind: .list,
                    items: try container.decodeIfPresent([String].self, forKey: .tasks) ?? []
                ),
                ReportSectionContent(
                    key: "commitments", title: "Fechas o compromisos", kind: .list,
                    items: try container.decodeIfPresent([String].self, forKey: .commitments) ?? []
                ),
                ReportSectionContent(
                    key: "risks", title: "Riesgos y asuntos pendientes", kind: .list,
                    items: try container.decodeIfPresent([String].self, forKey: .risks) ?? []
                ),
                ReportSectionContent(
                    key: "nextSteps", title: "Próximos pasos", kind: .list,
                    items: try container.decodeIfPresent([String].self, forKey: .nextSteps) ?? []
                )
            ]
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(title, forKey: .title)
        try container.encode(date, forKey: .date)
        try container.encode(duration, forKey: .duration)
        try container.encode(participants, forKey: .participants)
        try container.encodeIfPresent(engine, forKey: .engine)
        try container.encode(sections, forKey: .sections)
    }

    private func section(_ key: String) -> ReportSectionContent? {
        sections.first { $0.key == key }
    }

    /// Convenience accessors for the fixed built-in section keys, used by tests and by call
    /// sites that only care about the general template's shape.
    var executiveSummary: String { section("executiveSummary")?.text ?? "" }
    var topics: [String] { section("topics")?.items ?? [] }
    var decisions: [String] { section("decisions")?.items ?? [] }
    var tasks: [String] { section("tasks")?.items ?? [] }
    var commitments: [String] { section("commitments")?.items ?? [] }
    var risks: [String] { section("risks")?.items ?? [] }
    var nextSteps: [String] { section("nextSteps")?.items ?? [] }

    func markdown(transcript: MeetingTranscript?) -> String {
        let people = participants.isEmpty ? "Not specified" : participants.joined(separator: ", ")
        let body = sections.map { section -> String in
            switch section.kind {
            case .text:
                return "## \(section.title)\n\n\(section.text.isEmpty ? "No information identified." : section.text)"
            case .list:
                return Self.section(section.title, section.items)
            }
        }.joined(separator: "\n\n")

        var value = """
        # \(title)

        - **Date:** \(date.appFormatted(date: .long, time: .shortened))
        - **Duration:** \(duration.clock)
        - **Participants:** \(people)
        \(engine.map { "- **Report engine:** \($0)" } ?? "")

        \(body)
        """
        if let transcript {
            value += "\n\n## Transcript\n\n\(transcript.plainText)\n"
        }
        return value
    }

    private static func section(_ title: String, _ items: [String]) -> String {
        let body = items.isEmpty ? "- No items identified." : items.map { "- \($0)" }.joined(separator: "\n")
        return "## \(title)\n\n\(body)"
    }
}

extension TimeInterval {
    var clock: String {
        let total = max(0, Int(self))
        return String(format: "%02d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
    }

    var timestamp: String {
        let total = max(0, Int(self))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    var srtTimestamp: String {
        let milliseconds = max(0, Int((self * 1_000).rounded()))
        let hours = milliseconds / 3_600_000
        let minutes = (milliseconds % 3_600_000) / 60_000
        let seconds = (milliseconds % 60_000) / 1_000
        return String(format: "%02d:%02d:%02d,%03d", hours, minutes, seconds, milliseconds % 1_000)
    }
}

/// New transcripts use English labels. Processing also recognizes labels from older sessions.
enum TranscriptSpeaker {
    static let microphone = "You"
    static func generic(_ number: Int) -> String { "Speaker \(number)" }

    /// Normalize only built-in labels; user-assigned names remain unchanged.
    static func canonical(_ name: String) -> String {
        if isMicrophone(name) { return microphone }
        for prefix in ["Speaker ", "Hablante "] where name.hasPrefix(prefix) {
            let suffix = name.dropFirst(prefix.count)
            if let number = Int(suffix), number > 0, String(number) == suffix {
                return generic(number)
            }
        }
        return name
    }

    static func display(_ name: String, language: AppLanguage = .current) -> String {
        let normalized = canonical(name)
        let spanish = language.languageCode() == "es"
        if normalized == microphone { return spanish ? "Tú" : "You" }
        if normalized.hasPrefix("Speaker "), let number = Int(normalized.dropFirst(8)) {
            return spanish ? "Hablante \(number)" : generic(number)
        }
        return name
    }

    static func isMicrophone(_ name: String) -> Bool {
        name == microphone || name == "Tú"
    }

    static func isGeneric(_ name: String) -> Bool {
        name.localizedCaseInsensitiveContains("Speaker") || name.localizedCaseInsensitiveContains("Hablante")
    }
}
