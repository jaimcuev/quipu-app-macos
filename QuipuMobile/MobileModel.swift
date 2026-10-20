import Combine
import Foundation
import os

/// The iPhone only records. Each finished recording is handed to iCloud so the Mac can take it
/// and do the transcription and reports there.
@MainActor
final class MobileModel: ObservableObject {
    enum SyncState: Sendable {
        case pending
        case uploading
        case waitingForMac
        case delivered

        var label: String {
            switch self {
            case .pending: String(localized: "Pendiente de subir", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .uploading: String(localized: "Subiendo a iCloud", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .waitingForMac: String(localized: "En iCloud · esperando a la Mac", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .delivered: String(localized: "Recibida en la Mac", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            }
        }

        var symbol: String {
            switch self {
            case .pending: "icloud.slash"
            case .uploading: "icloud.and.arrow.up"
            case .waitingForMac: "icloud"
            case .delivered: "checkmark.circle"
            }
        }
    }

    nonisolated private static let logger = Logger(subsystem: "com.morph.Quipu", category: "MobileModel")
    /// Left in the local session folder once a copy has been handed to iCloud. When that copy
    /// later disappears from the inbox, the Mac has taken it.
    nonisolated private static let uploadMarker = ".uploaded"
    static let recordingFileName = "recording.m4a"

    @Published private(set) var sessions: [MeetingSession] = []
    @Published private(set) var syncStates: [UUID: SyncState] = [:]
    @Published private(set) var isICloudAvailable = true
    @Published private(set) var recordingStartedAt: Date?
    @Published private(set) var isStarting = false
    @Published private(set) var isMuted = false
    @Published var alertMessage: String?

    private let repository = LocalMeetingRepository()
    private let microphone = MicrophoneCaptureService()
    private let levelMonitor = AudioLevelMonitor()
    private var currentSession: MeetingSession?
    private var isSyncing = false
    private var syncIsStale = false

    var isRecording: Bool { recordingStartedAt != nil }
    var currentSessionID: UUID? { currentSession?.id }
    var microphoneLevel: Float { levelMonitor.snapshot().levels.microphone }

    init() {
        let monitor = levelMonitor
        microphone.levelHandler = { value in
            monitor.record(value, from: .microphone)
        }
        microphone.failureHandler = { [weak self] message in
            Task { @MainActor in
                self?.alertMessage = String(localized: "El micrófono dejó de grabarse: \(message)", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            }
        }
    }

    func launch() async {
        await recoverInterruptedSessions()
        await reload()
        await sync()
    }

    func start(title: String, participants: [String]) async {
        guard !isRecording, !isStarting else { return }
        isStarting = true
        defer { isStarting = false }

        guard await microphone.requestPermission() else {
            alertMessage = String(localized: "Quipu necesita permiso de micrófono. Actívalo en Ajustes → Privacidad → Micrófono.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            return
        }

        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        // The Mac separates voices only on the track it treats as "the others", the same one an
        // imported file uses. A phone on the table hears the whole room, so it belongs there
        // rather than on the microphone track, which is always labelled "Tú".
        var session = MeetingSession(
            title: trimmedTitle.isEmpty ? String(localized: "Reunión \(Date.now.appFormatted(date: .abbreviated, time: .shortened))", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) : trimmedTitle,
            participants: participants,
            systemAudioFileName: Self.recordingFileName
        )
        do {
            let folder = try await repository.create(session)
            levelMonitor.reset()
            try await microphone.startRecording(to: folder.appendingPathComponent(Self.recordingFileName))
            // The audio session can take a few seconds to come up; the meeting starts with the audio.
            session.startedAt = .now
            session.systemAudioStartedAt = session.startedAt
            try await repository.save(session)
            currentSession = session
            isMuted = false
            recordingStartedAt = session.startedAt
            await reload()
        } catch {
            try? await repository.delete(id: session.id)
            alertMessage = error.localizedDescription
        }
    }

    func stop() async {
        guard var session = currentSession else { return }
        await microphone.stopRecording()
        session.duration = Date.now.timeIntervalSince(session.startedAt)
        session.status = .readyToProcess
        currentSession = nil
        recordingStartedAt = nil
        do {
            try await repository.save(session)
        } catch {
            alertMessage = error.localizedDescription
        }
        await reload()
        await sync()
    }

    func toggleMute() async {
        isMuted.toggle()
        await microphone.setMuted(isMuted)
    }

    /// Removes the recording from this iPhone and, if the Mac has not taken it yet, from iCloud.
    func delete(_ session: MeetingSession) async {
        guard session.id != currentSession?.id else { return }
        do {
            try await Task.detached(priority: .utility) {
                try ICloudInbox.locate()?.remove(session.id)
            }.value
            try await repository.delete(id: session.id)
        } catch {
            alertMessage = error.localizedDescription
        }
        await reload()
        await sync()
    }

    /// Uploads whatever has not been handed to iCloud yet and refreshes each recording's state.
    func sync() async {
        guard !isSyncing else {
            syncIsStale = true
            return
        }
        isSyncing = true
        repeat {
            syncIsStale = false
            let candidates = sessions.filter { $0.id != currentSession?.id && $0.status == .readyToProcess }
            let repository = repository
            let result = await Task.detached(priority: .utility) {
                Self.sync(candidates, repository: repository)
            }.value
            isICloudAvailable = result.isAvailable
            syncStates = result.states
        } while syncIsStale
        isSyncing = false
    }

    nonisolated private static func sync(
        _ sessions: [MeetingSession],
        repository: LocalMeetingRepository
    ) -> (isAvailable: Bool, states: [UUID: SyncState]) {
        let fileManager = FileManager.default
        let markers = Dictionary(uniqueKeysWithValues: sessions.map {
            ($0.id, repository.directory(for: $0.id).appendingPathComponent(uploadMarker))
        })
        guard let inbox = ICloudInbox.locate() else {
            // Without iCloud there is no way to tell whether the Mac already took a recording.
            let waiting = sessions.filter { !fileManager.fileExists(atPath: markers[$0.id]!.path) }
            return (false, Dictionary(uniqueKeysWithValues: waiting.map { ($0.id, .pending) }))
        }

        var states: [UUID: SyncState] = [:]
        for session in sessions {
            let marker = markers[session.id]!
            if !fileManager.fileExists(atPath: marker.path) {
                do {
                    try inbox.deliver(folder: repository.directory(for: session.id), id: session.id)
                    try Data().write(to: marker)
                } catch {
                    logger.error("No se pudo subir \(session.id.uuidString, privacy: .public) a iCloud: \(error.localizedDescription, privacy: .public)")
                    states[session.id] = .pending
                    continue
                }
            }
            if !inbox.contains(session.id) {
                states[session.id] = .delivered
            } else {
                states[session.id] = inbox.isUploaded(session.id) ? .waitingForMac : .uploading
            }
        }
        return (true, states)
    }

    private func reload() async {
        do {
            sessions = try await repository.sessions()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    /// A recording cut short by a crash or by iOS ending the app keeps everything except its
    /// last couple of seconds, so it is closed and uploaded like any other.
    private func recoverInterruptedSessions() async {
        guard let stored = try? await repository.sessions() else { return }
        for var session in stored where session.status == .recording && session.id != currentSession?.id {
            let audioURL = repository.directory(for: session.id).appendingPathComponent(Self.recordingFileName)
            guard FileManager.default.fileExists(atPath: audioURL.path) else {
                try? await repository.delete(id: session.id)
                continue
            }
            session.status = .readyToProcess
            session.errorMessage = String(localized: "La grabación se interrumpió antes de cerrarse. Revisa el audio y vuelve a procesarla.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            try? await repository.save(session)
        }
    }
}
