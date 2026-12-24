import Foundation

/// Owns live transcription sessions and ephemeral question tasks for one recording.
@MainActor
final class LiveTranscriptionCoordinator {
    let feed: LiveTranscriptFeed
    private let microphone: any AudioCaptureService
    private let systemAudio: any AudioCaptureService
    private var sessions: [CaptureSource: any LiveTranscriptionSession] = [:]
    private var questionTasks: [UUID: Task<Void, Never>] = [:]
    private var generation = UUID()
    var onFailure: ((String) -> Void)?
    var hasSessions: Bool { !sessions.isEmpty }

    init(feed: LiveTranscriptFeed, microphone: any AudioCaptureService, systemAudio: any AudioCaptureService) {
        self.feed = feed
        self.microphone = microphone
        self.systemAudio = systemAudio
    }

    func begin(_ service: (any LiveTranscriptionService)?) {
        generation = UUID()
        if let service { feed.begin(engine: service.engineName) }
    }

    func attach(_ service: (any LiveTranscriptionService)?, to source: CaptureSource, speaker: String, echo: EchoReference) {
        guard let service else { return }
        let token = generation
        let session = VoiceGatedLiveTranscriptionSession(
            service: service, speaker: speaker, role: source == .microphone ? .microphone : .systemAudio, echo: echo
        ) { [weak self] event in
            Task { @MainActor in self?.handle(event, source: source, generation: token) }
        }
        let capture = source == .microphone ? microphone : systemAudio
        capture.bufferHandler = { buffer in session.append(buffer) }
        sessions[source] = session
        session.start()
    }

    private func handle(_ event: LiveTranscriptEvent, source: CaptureSource, generation token: UUID) {
        guard generation == token, sessions[source] != nil else { return }
        feed.handle(event, from: source)
        if case .stateChanged(.failed(let message)) = event { onFailure?(message) }
    }

    func detach(_ source: CaptureSource) {
        (source == .microphone ? microphone : systemAudio).bufferHandler = nil
        sessions.removeValue(forKey: source)?.cancel()
        if sessions.isEmpty { feed.reset() }
    }

    func cancel() {
        generation = UUID()
        cancelQuestions()
        detach(.microphone)
        detach(.systemAudio)
    }

    func ask(_ text: String, session: MeetingSession, elapsed: TimeInterval, projectContext: ProjectContextDocument?, service: any MeetingAnalysisService) {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, feed.isActive else { return }
        var snapshot = session
        var entry = LiveQuestion(question: question, askedAt: elapsed)
        guard !feed.segments.isEmpty else {
            entry.state = .failed(String(localized: "Todavía no hay texto transcrito para responder.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
            feed.add(entry)
            return
        }
        feed.add(entry)
        snapshot.duration = elapsed
        let transcript = MeetingTranscript(segments: feed.segments, engine: feed.engine ?? "")
        let template = ReportPromptKit.meetingQuestionTemplate(question: question, projectContext: projectContext.map(Self.contextText), finished: false)
        let id = entry.id
        questionTasks[id] = Task { [weak self] in
            let state: LiveQuestion.State
            do {
                let report = try await service.analyze(session: snapshot, transcript: transcript, template: template)
                let answer = report.sections.first.map { $0.text.isEmpty ? $0.items.joined(separator: "\n") : $0.text } ?? ""
                state = answer.isEmpty ? .failed(String(localized: "El proveedor no devolvió una respuesta.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)) : .answered(answer)
            } catch is CancellationError { return }
            catch { state = .failed(error.localizedDescription) }
            self?.feed.resolve(id, as: state)
            self?.questionTasks[id] = nil
        }
    }

    func finish() async -> (transcript: MeetingTranscript, isComplete: Bool, failure: String?, questions: [LiveQuestion]) {
        let savedQuestions = feed.questions.map { question -> LiveQuestion in
            var item = question
            if case .pending = item.state {
                item.state = .failed(String(localized: "La pregunta quedó sin respuesta al detener la grabación.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
            }
            return item
        }
        cancelQuestions()
        let active = sessions
        sessions = [:]
        let engine = feed.engine ?? String(localized: "Transcripción en vivo", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        var segments: [TranscriptSegment] = []
        var isComplete = true
        var failures: [String] = []
        await withTaskGroup(of: LiveTranscriptionOutcome.self) { group in
            for session in active.values { group.addTask { await session.finish() } }
            for await outcome in group {
                segments += outcome.segments
                isComplete = isComplete && outcome.isComplete
                if let failure = outcome.failure { failures.append(failure) }
            }
        }
        feed.reset()
        segments.sort { $0.startTime == $1.startTime ? $0.speaker < $1.speaker : $0.startTime < $1.startTime }
        return (MeetingTranscript(segments: segments, engine: engine), isComplete, failures.isEmpty ? nil : failures.joined(separator: " "), savedQuestions)
    }

    private func cancelQuestions() {
        questionTasks.values.forEach { $0.cancel() }
        questionTasks = [:]
    }

    private static func contextText(_ document: ProjectContextDocument) -> String {
        document.report.sections.map { section in
            let body = section.kind == .text ? section.text : section.items.map { "- \($0)" }.joined(separator: "\n")
            return "\(section.title):\n\(body)"
        }.joined(separator: "\n\n")
    }
}
