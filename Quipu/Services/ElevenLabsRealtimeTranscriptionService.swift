import AVFoundation
import Foundation
import os

/// Live transcription with ElevenLabs Scribe v3 Live over its WebSocket API.
struct ElevenLabsRealtimeTranscriptionService: LiveTranscriptionService {
    var apiKey: String
    var language: TranscriptionLanguage
    var keyterms: [String] = TermDictionaryStore().seededKeyterms(live: true)
    var diarizeSystemAudio = false
    var endpoint = URL(string: "wss://api.elevenlabs.io/v1/speech-to-text/realtime")!
    static let model = "scribe_v3_live"

    var engineName: String { TranscriptionProvider.elevenLabs.liveModelName! }

    func makeSession(
        speaker: String,
        eventHandler: @escaping @Sendable (LiveTranscriptEvent) -> Void
    ) -> any LiveTranscriptionSession {
        makeSession(speaker: speaker, diarize: false, eventHandler: eventHandler)
    }

    func makeSession(
        speaker: String,
        diarize: Bool,
        eventHandler: @escaping @Sendable (LiveTranscriptEvent) -> Void
    ) -> any LiveTranscriptionSession {
        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "model_id", value: Self.model),
            URLQueryItem(name: "audio_format", value: "pcm_16000"),
            URLQueryItem(name: "commit_strategy", value: "vad"),
            URLQueryItem(name: "include_timestamps", value: "true")
        ]
        if let code = language.code {
            components.queryItems?.append(URLQueryItem(name: "language_code", value: code))
        }
        if diarize {
            components.queryItems?.append(URLQueryItem(name: "diarize", value: "true"))
        }
        for term in keyterms {
            components.queryItems?.append(URLQueryItem(name: "keyterms", value: term))
        }
        var request = URLRequest(url: components.url!)
        request.setValue(apiKey, forHTTPHeaderField: "xi-api-key")
        return ElevenLabsRealtimeSession(
            request: request, speaker: speaker, diarize: diarize, eventHandler: eventHandler
        )
    }
}

/// A server message. Only the fields Quipu uses are decoded; unknown types are ignored.
struct ScribeRealtimeMessage: Decodable, Sendable {
    var messageType: String
    var text: String?
    var words: [ScribeWord]?
    var error: String?
    var message: String?
    var segmentIndex: Int?
    var fromSpeakerID: String?
    var toSpeakerID: String?

    enum CodingKeys: String, CodingKey {
        case messageType = "message_type"
        case text, words, error, message
        case segmentIndex = "segment_index"
        case fromSpeakerID = "from_speaker_id"
        case toSpeakerID = "to_speaker_id"
    }

    enum Disposition: Equatable {
        case ignore
        /// The connection is lost but a new one can resume the stream.
        case retry(String)
        /// Nothing a reconnection fixes (credentials, quota, terms, a malformed request).
        case fatal(String)
    }

    var disposition: Disposition {
        let detail = error ?? message ?? messageType
        switch messageType {
        case "auth_error":
            return .fatal(String(localized: "ElevenLabs rejected the API key (\(detail)).", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        case "quota_exceeded":
            return .fatal(String(localized: "ElevenLabs quota is exhausted (\(detail)).", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        case "unaccepted_terms":
            return .fatal(String(localized: "Accept the ElevenLabs terms on their website (\(detail)).", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        case "invalid_request", "input_error", "chunk_size_exceeded":
            return .fatal(String(localized: "ElevenLabs did not accept the request (\(detail)).", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
        case "error", "rate_limited", "queue_overflow", "resource_exhausted",
             "session_time_limit_exceeded", "transcriber_error":
            return .retry(detail)
        default:
            return .ignore
        }
    }
}

/// Turns committed messages into transcript segments on the source's audio clock. The server
/// may send both `committed_transcript` and `committed_transcript_with_timestamps` for the
/// same phrase, in either order; this keeps exactly one segment per phrase and prefers the
/// timed version, estimating times only for text that never gets one.
struct RealtimeTranscriptAccumulator: Sendable {
    let speaker: String
    let diarize: Bool
    private(set) var segments: [TranscriptSegment] = []
    private var pendingText: String?
    private var pendingEnd: TimeInterval = 0
    private var lastTimedText: String?
    private var speakerNames: [String: String] = [:]
    private var pendingDiarized: [Int: (text: String, clock: TimeInterval)] = [:]

    init(speaker: String, diarize: Bool = false) {
        self.speaker = speaker
        self.diarize = diarize
    }

    mutating func speakerName(for id: String?) -> String {
        guard diarize, let id else { return speaker }
        if let name = speakerNames[id] { return name }
        let name = TranscriptSpeaker.generic(speakerNames.count + 1)
        speakerNames[id] = name
        return name
    }

    mutating func mergeSpeakers(from: String, to: String) {
        let target = speakerName(for: to)
        let previous = speakerNames[from] ?? speakerName(for: from)
        speakerNames[from] = target
        for index in segments.indices where segments[index].speaker == previous {
            segments[index].speaker = target
        }
    }

    /// A commit without timestamps. `clock` is how much audio had been sent when it arrived.
    mutating func committed(text: String, clock: TimeInterval) -> [TranscriptSegment] {
        let emitted = flushPending()
        let key = Self.normalize(text)
        guard !key.isEmpty else { return emitted }
        if key == lastTimedText {
            lastTimedText = nil
            return emitted
        }
        pendingText = text
        pendingEnd = clock
        return emitted
    }

    /// `offset` is the clock position of the connection's first audio byte, which is where
    /// the server's word times start.
    mutating func committedWithTimestamps(text: String?, words: [ScribeWord], offset: TimeInterval) -> [TranscriptSegment] {
        let fullText = text ?? words.map(\.text).joined()
        let key = Self.normalize(fullText)
        var emitted: [TranscriptSegment] = []
        if let pendingText, Self.normalize(pendingText) == key {
            self.pendingText = nil
        } else {
            emitted += flushPending()
            lastTimedText = key
        }
        guard !key.isEmpty else { return emitted }
        var names: [String: String] = speakerNames
        var nextSpeaker = names.count
        var timed = ScribeSegmentBuilder.segments(from: words, offset: offset) { id in
            guard diarize, let id else { return speaker }
            if let name = names[id] { return name }
            nextSpeaker += 1
            let name = TranscriptSpeaker.generic(nextSpeaker)
            names[id] = name
            return name
        }
        speakerNames = names
        if timed.isEmpty {
            let start = segments.last?.endTime ?? offset
            timed = [TranscriptSegment(startTime: start, endTime: start, speaker: speaker, text: fullText.trimmed)]
        }
        segments += timed
        return emitted + timed
    }

    mutating func flushPending() -> [TranscriptSegment] {
        guard let text = pendingText else { return [] }
        pendingText = nil
        let start = min(segments.last?.endTime ?? 0, pendingEnd)
        let segment = TranscriptSegment(startTime: start, endTime: max(start, pendingEnd), speaker: speaker, text: text.trimmed)
        segments.append(segment)
        return [segment]
    }

    /// Recent committed text, sent as `previous_text` when a new connection resumes the stream.
    var context: String {
        String(segments.suffix(5).map(\.text).joined(separator: " ").suffix(300))
    }

    private static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber }
    }
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// One audio source streamed to ElevenLabs. Audio is buffered while (re)connecting, the
/// uncommitted tail of a dropped connection is replayed on the next one, and a connection the
/// server ends at its session time limit is replaced transparently.
final class ElevenLabsRealtimeSession: LiveTranscriptionSession, @unchecked Sendable {
    private static let logger = Logger(subsystem: "com.morph.Quipu", category: "ElevenLabsRealtime")
    private static let bytesPerSecond = 32_000.0           // 16 kHz × 16-bit mono
    private static let chunkBytes = 8_000                   // 250 ms per message
    private static let maxPendingBytes = 32_000 * 180       // 3 minutes offline before dropping audio
    private static let maxReplayBytes = 32_000 * 30
    private static let maxConsecutiveFailures = 6
    private static let finishTimeout: Duration = .seconds(20)
    /// Silence is not streamed, so an idle connection is pinged to stay open.
    private static let keepAliveInterval: Duration = .seconds(15)

    private enum ConnectionResult {
        case finished
        case retry(String)
        case fatal(String)
    }

    private let request: URLRequest
    private let eventHandler: @Sendable (LiveTranscriptEvent) -> Void
    private let converter = PCM16StreamConverter(sampleRate: 16_000)
    private let lock = NSLock()

    // Guarded by `lock`.
    private var accepting = true
    private var finishing = false
    private var pending = Data()
    private var pendingStart: Int = 0        // clock position (bytes) of pending's first byte
    private var replay = Data()              // sent on this connection but not yet committed
    private var replayStart: Int = 0
    private var connectionOffset: Int?       // clock position of this connection's first byte
    private var sentBytes: Int = 0           // clock position after the last byte sent
    private var commitAcknowledged = false
    private var commitRequested = false
    private var uncommittedBytes = 0         // sent on this connection since the last commit
    private var connectionProgressed = false
    private var hadGap = false
    private var failure: String?
    private var accumulator: RealtimeTranscriptAccumulator
    private var runTask: Task<Void, Never>?

    init(request: URLRequest, speaker: String, diarize: Bool = false, eventHandler: @escaping @Sendable (LiveTranscriptEvent) -> Void) {
        self.request = request
        self.eventHandler = eventHandler
        self.accumulator = RealtimeTranscriptAccumulator(speaker: speaker, diarize: diarize)
    }

    func start() {
        lock.withLock {
            guard runTask == nil else { return }
            runTask = Task { [weak self] in await self?.run() }
        }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        guard lock.withLock({ accepting }), let data = converter.convert(buffer) else { return }
        lock.withLock {
            guard accepting else { return }
            pending.append(data)
            if pending.count > Self.maxPendingBytes {
                // Offline for too long: keep the clock right but give up the oldest audio.
                let overflow = pending.count - Self.maxPendingBytes
                pending.removeFirst(overflow)
                pendingStart += overflow
                // The replay tail is older than anything pending, so it is lost first.
                replay = Data()
                hadGap = true
            }
        }
    }

    func finish() async -> LiveTranscriptionOutcome {
        let task = lock.withLock { () -> Task<Void, Never>? in
            accepting = false
            finishing = true
            return runTask
        }
        if let task {
            let completed = await withTaskGroup(of: Bool.self) { group in
                group.addTask { await task.value; return true }
                group.addTask {
                    try? await Task.sleep(for: Self.finishTimeout)
                    return false
                }
                let first = await group.next() ?? false
                if !first { task.cancel() }
                group.cancelAll()
                return first
            }
            if !completed {
                lock.withLock {
                    hadGap = true
                    if failure == nil { failure = String(localized: "ElevenLabs did not finish delivering the transcript in time.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) }
                }
            }
        }
        return lock.withLock {
            let flushed = accumulator.flushPending()
            flushed.forEach { eventHandler(.committed($0)) }
            return LiveTranscriptionOutcome(
                segments: accumulator.segments,
                isComplete: !hadGap && failure == nil && runTask != nil,
                failure: failure
            )
        }
    }

    func commitPendingSpeech() {
        lock.withLock { commitRequested = true }
    }

    func cancel() {
        let task = lock.withLock { () -> Task<Void, Never>? in
            accepting = false
            finishing = true
            return runTask
        }
        task?.cancel()
    }

    // MARK: - Connection loop

    private func run() async {
        var failures = 0
        while !Task.isCancelled {
            eventHandler(.stateChanged(failures == 0 ? .connecting : .reconnecting(attempt: failures)))
            let result = await runConnection()
            switch result {
            case .finished:
                eventHandler(.stateChanged(.finished))
                return
            case .fatal(let message):
                fail(message)
                return
            case .retry(let message):
                let progressed = lock.withLock { connectionProgressed }
                failures = progressed ? 1 : failures + 1
                Self.logger.error("Conexión en vivo interrumpida: \(message, privacy: .public)")
                let isFinishing = lock.withLock { finishing }
                if failures > Self.maxConsecutiveFailures || (isFinishing && failures > 2) {
                    fail(String(localized: "Could not keep the ElevenLabs connection: \(message)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
                    return
                }
                try? await Task.sleep(for: .seconds(min(16, 1 << (failures - 1))))
            }
        }
    }

    private func fail(_ message: String) {
        lock.withLock {
            failure = message
            hadGap = true
            accepting = false
            pending = Data()
        }
        eventHandler(.stateChanged(.failed(message)))
    }

    private func runConnection() async -> ConnectionResult {
        lock.withLock {
            // Audio sent on a dropped connection whose text never came back is sent again.
            if !replay.isEmpty {
                pending = replay + pending
                pendingStart = replayStart
                replay = Data()
            }
            connectionOffset = nil
            connectionProgressed = false
            commitAcknowledged = false
            uncommittedBytes = 0
        }
        let socket = URLSession.shared.webSocketTask(with: request)
        socket.resume()
        return await withTaskGroup(of: ConnectionResult.self) { group in
            group.addTask { await self.receiveLoop(socket) }
            group.addTask { await self.sendLoop(socket) }
            let result = await group.next() ?? .retry(String(localized: "connection closed", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale))
            // `receive()` only returns once the socket is closed.
            socket.cancel(with: .normalClosure, reason: nil)
            group.cancelAll()
            return result
        }
    }

    private func sendLoop(_ socket: URLSessionWebSocketTask) async -> ConnectionResult {
        var isFirstChunk = true
        var lastSend = ContinuousClock.now
        let commitMessage: [String: Any] = [
            "message_type": "input_audio_chunk",
            "audio_base_64": "",
            "commit": true,
            "sample_rate": 16_000
        ]
        while !Task.isCancelled {
            let (chunk, offset, done, context) = lock.withLock { () -> (Data?, Int, Bool, String) in
                // A requested commit sends the tail now instead of waiting for a full chunk.
                let threshold = finishing || commitRequested ? 1 : Self.chunkBytes
                guard pending.count >= threshold else {
                    return (nil, 0, finishing && pending.isEmpty, "")
                }
                let size = min(Self.chunkBytes, pending.count)
                let chunk = pending.prefix(size)
                let offset = pendingStart
                pending.removeFirst(size)
                pendingStart += size
                return (Data(chunk), offset, false, accumulator.context)
            }

            if let chunk {
                var message: [String: Any] = [
                    "message_type": "input_audio_chunk",
                    "audio_base_64": chunk.base64EncodedString(),
                    "commit": false,
                    "sample_rate": 16_000
                ]
                if isFirstChunk, !context.isEmpty { message["previous_text"] = context }
                do {
                    try await send(message, on: socket)
                } catch {
                    // Not sent: put it back so the next connection streams it.
                    lock.withLock {
                        pending = chunk + pending
                        pendingStart = offset
                    }
                    return .retry(error.localizedDescription)
                }
                lock.withLock {
                    if connectionOffset == nil { connectionOffset = offset }
                    if replay.isEmpty { replayStart = offset }
                    replay.append(chunk)
                    if replay.count > Self.maxReplayBytes {
                        let excess = replay.count - Self.maxReplayBytes
                        replay.removeFirst(excess)
                        replayStart += excess
                    }
                    sentBytes = offset + chunk.count
                    uncommittedBytes += chunk.count
                }
                isFirstChunk = false
                lastSend = .now
                continue
            }

            let commitNow = lock.withLock { () -> Bool in
                guard commitRequested, !finishing else { return false }
                commitRequested = false
                defer { uncommittedBytes = 0 }
                return uncommittedBytes > 0
            }
            if commitNow {
                do { try await send(commitMessage, on: socket) } catch { return .retry(error.localizedDescription) }
                lastSend = .now
                continue
            }

            if done {
                let needsCommit = lock.withLock { () -> Bool in
                    commitAcknowledged = false
                    return uncommittedBytes > 0
                }
                if needsCommit {
                    do { try await send(commitMessage, on: socket) } catch { return .retry(error.localizedDescription) }
                    // Wait briefly for the text of the final phrase.
                    for _ in 0 ..< 40 where !Task.isCancelled {
                        if lock.withLock({ commitAcknowledged }) { break }
                        try? await Task.sleep(for: .milliseconds(100))
                    }
                }
                return .finished
            }
            if ContinuousClock.now - lastSend > Self.keepAliveInterval {
                socket.sendPing { _ in }
                lastSend = .now
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return .retry("cancelado")
    }

    private func send(_ message: [String: Any], on socket: URLSessionWebSocketTask) async throws {
        let data = try JSONSerialization.data(withJSONObject: message)
        try await socket.send(.string(String(decoding: data, as: UTF8.self)))
    }

    private func receiveLoop(_ socket: URLSessionWebSocketTask) async -> ConnectionResult {
        while !Task.isCancelled {
            let raw: Data
            do {
                switch try await socket.receive() {
                case .string(let text): raw = Data(text.utf8)
                case .data(let data): raw = data
                @unknown default: continue
                }
            } catch {
                return .retry(error.localizedDescription)
            }
            guard let message = try? JSONDecoder().decode(ScribeRealtimeMessage.self, from: raw) else { continue }
            if let result = handle(message) { return result }
        }
        return .retry("cancelado")
    }

    private func handle(_ message: ScribeRealtimeMessage) -> ConnectionResult? {
        switch message.messageType {
        case "session_started":
            lock.withLock { connectionProgressed = true }
            eventHandler(.stateChanged(.live))
        case "partial_transcript":
            eventHandler(.partial(message.text ?? ""))
        case "committed_transcript":
            let emitted = lock.withLock { () -> [TranscriptSegment] in
                commitAcknowledged = true
                return accumulator.committed(
                    text: message.text ?? "",
                    clock: Double(sentBytes) / Self.bytesPerSecond
                )
            }
            emit(emitted)
        case "diarized_transcript":
            let emitted = lock.withLock { () -> [TranscriptSegment] in
                commitAcknowledged = true
                let offset = Double(connectionOffset ?? sentBytes) / Self.bytesPerSecond
                return accumulator.committedWithTimestamps(
                    text: message.text,
                    words: message.words ?? [],
                    offset: offset
                )
            }
            emit(emitted)
        case "speakers_merged":
            if let from = message.fromSpeakerID, let to = message.toSpeakerID {
                lock.withLock { accumulator.mergeSpeakers(from: from, to: to) }
            }
        case "committed_transcript_with_timestamps":
            let emitted = lock.withLock { () -> [TranscriptSegment] in
                commitAcknowledged = true
                if accumulator.diarize { return [] }
                let offset = Double(connectionOffset ?? sentBytes) / Self.bytesPerSecond
                let segments = accumulator.committedWithTimestamps(
                    text: message.text,
                    words: message.words ?? [],
                    offset: offset
                )
                // Text up to here is safe; a later reconnection need not resend it.
                if let end = segments.last?.endTime {
                    // Rounded down to a whole 16-bit sample so the replayed audio stays aligned.
                    let confirmed = min(Int(end * Self.bytesPerSecond) & ~1, replayStart + replay.count)
                    if confirmed > replayStart {
                        replay.removeFirst(confirmed - replayStart)
                        replayStart = confirmed
                    }
                }
                return segments
            }
            emit(emitted)
        default:
            switch message.disposition {
            case .ignore: break
            case .retry(let detail): return .retry(detail)
            case .fatal(let detail): return .fatal(detail)
            }
        }
        return nil
    }

    private func emit(_ segments: [TranscriptSegment]) {
        if !segments.isEmpty { eventHandler(.partial("")) }
        segments.forEach { eventHandler(.committed($0)) }
    }
}
