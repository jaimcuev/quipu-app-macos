import AVFoundation
import CoreMedia
import Foundation
import Speech

/// Device and language checks for Apple's on-device `SpeechTranscriber`.
/// Speaker labels stay with Quipu's capture tracks and optional pyannote step:
/// this engine transcribes speech; it does not identify meeting participants.
enum AppleSpeechSupport {
    static var isAvailable: Bool { SpeechTranscriber.isAvailable }

    /// New installs use Apple when this Mac can run it. Whisper stays available
    /// for languages Apple does not cover and for people who already chose it.
    static var preferredDefaultProvider: TranscriptionProvider {
        isAvailable ? .appleSpeech : .whisperLocal
    }

    /// Locale Quipu asks the system to use. Automatic mode follows the Mac locale
    /// when Apple supports it, otherwise English.
    static func requestedLocale(
        for language: TranscriptionLanguage,
        current: Locale = .current
    ) -> Locale {
        if language == .automatic {
            return current
        }
        if current.language.languageCode?.identifier == language.rawValue {
            return current
        }
        return Locale(identifier: language.rawValue)
    }

    static func resolvedLocale(for language: TranscriptionLanguage) async -> Locale? {
        guard isAvailable else { return nil }
        let requested = requestedLocale(for: language)
        if let match = await SpeechTranscriber.supportedLocale(equivalentTo: requested) {
            return match
        }
        if language == .automatic {
            return await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US"))
        }
        return nil
    }

    static func supportedLanguageCodes() async -> Set<String> {
        guard isAvailable else { return [] }
        var codes: Set<String> = []
        for language in TranscriptionLanguage.allCases where language != .automatic {
            if await resolvedLocale(for: language) != nil {
                codes.insert(language.rawValue)
            }
        }
        if await resolvedLocale(for: .automatic) != nil {
            codes.insert(TranscriptionLanguage.automatic.rawValue)
        }
        return codes
    }

    static func prepare(language: TranscriptionLanguage) async throws -> (SpeechTranscriber, Locale) {
        guard isAvailable else { throw AppleSpeechError.unavailable }
        guard let locale = await resolvedLocale(for: language) else {
            throw AppleSpeechError.unsupportedLanguage(language.name)
        }
        let transcriber = SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [],
            attributeOptions: [.audioTimeRange]
        )
        try await installAssets(for: transcriber, locale: locale)
        return (transcriber, locale)
    }

    static func prepareLive(language: TranscriptionLanguage) async throws -> SpeechTranscriber {
        guard isAvailable else { throw AppleSpeechError.unavailable }
        guard let locale = await resolvedLocale(for: language) else {
            throw AppleSpeechError.unsupportedLanguage(language.name)
        }
        let transcriber = SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults],
            attributeOptions: [.audioTimeRange]
        )
        try await installAssets(for: transcriber, locale: locale)
        return transcriber
    }

    private static func installAssets(for transcriber: SpeechTranscriber, locale: Locale) async throws {
        do {
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                try await request.downloadAndInstall()
            }
            try await AssetInventory.reserve(locale: locale)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw AppleSpeechError.modelUnavailable(error.localizedDescription)
        }
    }
}

enum AppleSpeechError: LocalizedError {
    case unavailable
    case unsupportedLanguage(String)
    case modelUnavailable(String)
    case noAudio
    case conversionFailed(String)
    case emptyTranscript

    var errorDescription: String? {
        switch self {
        case .unavailable:
            String(localized: "Este Mac no puede transcribir con Apple.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .unsupportedLanguage(let name):
            String(localized: "Apple no puede transcribir en \(name). Elige Whisper o cambia el idioma.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .modelUnavailable(let detail):
            String(localized: "No se pudo preparar la transcripción de Apple: \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .noAudio:
            String(localized: "La sesión no contiene audio válido para transcribir.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .conversionFailed(let detail):
            String(localized: "No se pudo preparar el audio para transcribirlo: \(detail)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        case .emptyTranscript:
            String(localized: "Apple no devolvió una transcripción.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
        }
    }
}

/// Final transcription of the recorded files with Apple's on-device model.
/// Each source is transcribed separately so the microphone stays "You" and
/// system audio stays "Speaker 1" until optional pyannote diarization.
struct AppleSpeechTranscriptionService: TranscriptionService {
    var language: TranscriptionLanguage
    private let preparation = AudioPreparationService()

    func transcribe(microphoneURL: URL?, systemAudioURL: URL?, duration: TimeInterval) async throws -> MeetingTranscript {
        let sources: [(URL?, String, String)] = [
            (microphoneURL, TranscriptSpeaker.microphone, "microphone"),
            (systemAudioURL, TranscriptSpeaker.generic(1), "system")
        ]
        var segments: [TranscriptSegment] = []
        var processed = 0
        var firstError: Error?

        for (sourceURL, speaker, sourceName) in sources {
            try Task.checkCancellation()
            guard let sourceURL, FileManager.default.fileExists(atPath: sourceURL.path) else { continue }
            do {
                segments += try await transcribeSource(sourceURL, speaker: speaker, sourceName: sourceName)
                processed += 1
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if firstError == nil { firstError = error }
            }
        }

        guard processed > 0 else {
            if let firstError { throw firstError }
            throw AppleSpeechError.noAudio
        }
        return MeetingTranscript(
            segments: segments.sorted { lhs, rhs in
                if lhs.startTime == rhs.startTime { return lhs.speaker < rhs.speaker }
                return lhs.startTime < rhs.startTime
            },
            engine: TranscriptionProvider.appleSpeech.batchModelName
        )
    }

    private func transcribeSource(_ sourceURL: URL, speaker: String, sourceName: String) async throws -> [TranscriptSegment] {
        let inputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("quipu-apple-speech-\(sourceName)-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: inputURL) }
        do {
            try preparation.prepare(inputURL: sourceURL, outputURL: inputURL)
            try LocalProcessSecurity.restrictExistingFile(at: inputURL)
        } catch {
            throw AppleSpeechError.conversionFailed(error.localizedDescription)
        }

        let (transcriber, _) = try await AppleSpeechSupport.prepare(language: language)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let collector = Task { try await Self.collectFinalSegments(from: transcriber, speaker: speaker) }
        do {
            let file = try AVAudioFile(forReading: inputURL)
            if let lastSample = try await analyzer.analyzeSequence(from: file) {
                try await analyzer.finalizeAndFinish(through: lastSample)
            } else {
                await analyzer.cancelAndFinishNow()
            }
            let segments = try await collector.value
            guard !segments.isEmpty else { throw AppleSpeechError.emptyTranscript }
            return segments
        } catch {
            collector.cancel()
            await analyzer.cancelAndFinishNow()
            throw error
        }
    }

    private static func collectFinalSegments(
        from transcriber: SpeechTranscriber,
        speaker: String
    ) async throws -> [TranscriptSegment] {
        var segments: [TranscriptSegment] = []
        for try await result in transcriber.results {
            guard result.isFinal else { continue }
            if let segment = AppleSpeechSegmentBuilder.segment(from: result, speaker: speaker) {
                segments.append(segment)
            }
        }
        return segments
    }
}

enum AppleSpeechSegmentBuilder {
    static func segment(from result: SpeechTranscriber.Result, speaker: String) -> TranscriptSegment? {
        let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let start = max(0, result.range.start.seconds)
        let end = max(start, result.range.end.seconds)
        return TranscriptSegment(startTime: start, endTime: end, speaker: speaker, text: text)
    }
}

/// Live transcription with Apple Speech. Quipu opens one analyzer per capture
/// source, so the dual-track meeting path asks the system to ignore its
/// conservative simultaneous-analysis limit.
struct AppleSpeechLiveTranscriptionService: LiveTranscriptionService {
    var language: TranscriptionLanguage

    var engineName: String { TranscriptionProvider.appleSpeech.liveModelName ?? TranscriptionProvider.appleSpeech.batchModelName }

    func makeSession(
        speaker: String,
        eventHandler: @escaping @Sendable (LiveTranscriptEvent) -> Void
    ) -> any LiveTranscriptionSession {
        AppleSpeechLiveSession(language: language, speaker: speaker, eventHandler: eventHandler)
    }
}

final class AppleSpeechLiveSession: LiveTranscriptionSession, @unchecked Sendable {
    private let language: TranscriptionLanguage
    private let speaker: String
    private let eventHandler: @Sendable (LiveTranscriptEvent) -> Void
    private let lock = NSLock()

    private var accepting = true
    private var queued: [AVAudioPCMBuffer] = []
    private var converter: AppleSpeechBufferConverter?
    private var inputBuilder: AsyncStream<AnalyzerInput>.Continuation?
    private var analyzer: SpeechAnalyzer?
    private var segments: [TranscriptSegment] = []
    private var failure: String?
    private var runTask: Task<Void, Never>?
    private var resultsTask: Task<Void, Never>?

    init(
        language: TranscriptionLanguage,
        speaker: String,
        eventHandler: @escaping @Sendable (LiveTranscriptEvent) -> Void
    ) {
        self.language = language
        self.speaker = speaker
        self.eventHandler = eventHandler
    }

    func start() {
        lock.withLock {
            guard runTask == nil else { return }
            runTask = Task { [weak self] in await self?.run() }
        }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        guard let copy = buffer.appleSpeechCopy() else { return }
        let ready = lock.withLock { () -> Bool in
            guard accepting else { return false }
            if inputBuilder == nil || converter == nil {
                queued.append(copy)
                return false
            }
            return true
        }
        if ready { feed(copy) }
    }

    func commitPendingSpeech() {}

    func finish() async -> LiveTranscriptionOutcome {
        let task = lock.withLock { () -> Task<Void, Never>? in
            accepting = false
            return runTask
        }
        flushConverter()
        lock.withLock { inputBuilder }?.finish()
        if let analyzer = lock.withLock({ analyzer }) {
            try? await analyzer.finalizeAndFinishThroughEndOfInput()
        }
        await task?.value
        await lock.withLock { resultsTask }?.value
        return lock.withLock {
            LiveTranscriptionOutcome(
                segments: segments,
                isComplete: failure == nil && runTask != nil,
                failure: failure
            )
        }
    }

    func cancel() {
        let analyzer = lock.withLock { () -> SpeechAnalyzer? in
            accepting = false
            queued.removeAll()
            inputBuilder?.finish()
            return self.analyzer
        }
        runTask?.cancel()
        resultsTask?.cancel()
        if let analyzer {
            Task { await analyzer.cancelAndFinishNow() }
        }
    }

    private func run() async {
        eventHandler(.stateChanged(.connecting))
        do {
            let transcriber = try await AppleSpeechSupport.prepareLive(language: language)
            let options = SpeechAnalyzer.Options(priority: .userInitiated, modelRetention: .lingering)
            let analyzer = SpeechAnalyzer(modules: [transcriber], options: options)
            guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
                throw AppleSpeechError.modelUnavailable(String(localized: "audio format", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
            }
            let converter = AppleSpeechBufferConverter(outputFormat: format)
            let (sequence, builder) = AsyncStream.makeStream(of: AnalyzerInput.self)
            let resultsTask = Task<Void, Never> { [weak self] in
                await self?.consume(transcriber)
            }
            lock.withLock {
                self.analyzer = analyzer
                self.converter = converter
                self.inputBuilder = builder
                self.resultsTask = resultsTask
            }
            try await analyzer.start(inputSequence: sequence)
            eventHandler(.stateChanged(.live))
            let pending = lock.withLock { () -> [AVAudioPCMBuffer] in
                let buffers = queued
                queued.removeAll()
                return buffers
            }
            pending.forEach(feed)
        } catch is CancellationError {
            fail(String(localized: "Se canceló la transcripción en vivo.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        } catch {
            fail(error.localizedDescription)
        }
    }

    private func consume(_ transcriber: SpeechTranscriber) async {
        do {
            for try await result in transcriber.results {
                let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
                if result.isFinal {
                    eventHandler(.partial(""))
                    if let segment = AppleSpeechSegmentBuilder.segment(from: result, speaker: speaker) {
                        lock.withLock { segments.append(segment) }
                        eventHandler(.committed(segment))
                    }
                } else if !text.isEmpty {
                    eventHandler(.partial(text))
                }
            }
            eventHandler(.stateChanged(.finished))
        } catch is CancellationError {
            return
        } catch {
            fail(error.localizedDescription)
        }
    }

    private func feed(_ buffer: AVAudioPCMBuffer) {
        let converter = lock.withLock { self.converter }
        let builder = lock.withLock { self.inputBuilder }
        guard let converter, let builder else { return }
        guard let converted = converter.convert(buffer) else { return }
        builder.yield(AnalyzerInput(buffer: converted))
    }

    private func flushConverter() {
        let converter = lock.withLock { self.converter }
        let builder = lock.withLock { self.inputBuilder }
        guard let converter, let builder, let converted = converter.flush() else { return }
        builder.yield(AnalyzerInput(buffer: converted))
    }

    private func fail(_ message: String) {
        lock.withLock {
            if failure == nil { failure = message }
            accepting = false
        }
        eventHandler(.stateChanged(.failed(message)))
    }
}

/// Converts capture buffers to the format `SpeechAnalyzer` accepts on macOS 26.
/// `AnalyzerInputConverter` is macOS 27 only, so Quipu keeps its own resampler.
private final class AppleSpeechBufferConverter: @unchecked Sendable {
    private let outputFormat: AVAudioFormat
    private var converter: AVAudioConverter?
    private var inputFormat: AVAudioFormat?

    init(outputFormat: AVAudioFormat) {
        self.outputFormat = outputFormat
    }

    func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard buffer.frameLength > 0 else { return nil }
        if buffer.format == outputFormat { return buffer }
        if inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: outputFormat)
            converter?.downmix = true
            inputFormat = buffer.format
        }
        guard let converter else { return nil }
        let ratio = outputFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 32
        guard let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return nil }
        var consumed = false
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, inputStatus in
            if consumed {
                inputStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            inputStatus.pointee = .haveData
            return buffer
        }
        guard status != .error, output.frameLength > 0 else { return nil }
        return output
    }

    func flush() -> AVAudioPCMBuffer? {
        guard let converter else { return nil }
        guard let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: 32) else { return nil }
        var error: NSError?
        let status = converter.convert(to: output, error: &error) { _, inputStatus in
            inputStatus.pointee = .endOfStream
            return nil
        }
        guard status != .error, output.frameLength > 0 else { return nil }
        return output
    }
}

private extension AVAudioPCMBuffer {
    func appleSpeechCopy() -> AVAudioPCMBuffer? {
        guard frameLength > 0, let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameLength) else { return nil }
        copy.frameLength = frameLength
        let source = UnsafeMutableAudioBufferListPointer(mutableAudioBufferList)
        let destination = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        for (from, to) in zip(source, destination) {
            guard let fromData = from.mData, let toData = to.mData else { continue }
            memcpy(toData, fromData, Int(min(from.mDataByteSize, to.mDataByteSize)))
        }
        return copy
    }
}
