import Foundation
import os

actor LocalMeetingRepository: MeetingRepository {
    enum RepositoryError: LocalizedError {
        case encodingFailed

        var errorDescription: String? { "No se pudo guardar la sesión." }
    }

    private static let logger = Logger(subsystem: "com.morph.Quipu", category: "LocalMeetingRepository")
    private static let legacyMigrationMarker = ".legacy-sandbox-migration-complete"

    private let rootURL: URL
    private let fileManager: FileManager
    private let shouldMigrateLegacySessions: Bool
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private var cache: [UUID: MeetingSession] = [:]
    private var cacheLoaded = false

    init(rootURL: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        self.shouldMigrateLegacySessions = rootURL == nil
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        self.rootURL = rootURL ?? support.appendingPathComponent("Quipu/Sessions", isDirectory: true)
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    nonisolated func directory(for id: UUID) -> URL {
        rootURL.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    func sessions() throws -> [MeetingSession] {
        if !cacheLoaded {
            try ensureRoot()
            try migrateSandboxSessionsIfNeeded()
            let folders = try fileManager.contentsOfDirectory(
                at: rootURL,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
            cache = Dictionary(uniqueKeysWithValues: folders.compactMap { folder -> (UUID, MeetingSession)? in
                let url = folder.appendingPathComponent("metadata.json")
                guard let data = try? Data(contentsOf: url),
                      let session = try? decoder.decode(MeetingSession.self, from: data) else { return nil }
                return (session.id, session)
            })
            cacheLoaded = true
        }
        return cache.values.sorted { $0.startedAt > $1.startedAt }
    }

    func create(_ session: MeetingSession) throws -> URL {
        let folder = directory(for: session.id)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        try save(session)
        return folder
    }

    /// Persists `session`, writing only the files whose content actually changed since the last
    /// save (diffed against the in-memory cache). Previously every save rewrote every report's
    /// markdown file unconditionally, which turned `generateReports`' per-template loop into
    /// O(templates²) disk I/O; now each save only touches metadata.json plus whatever report or
    /// transcript file is new or changed.
    func save(_ session: MeetingSession) throws {
        let folder = directory(for: session.id)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        try atomicWrite(encoder.encode(session), to: folder.appendingPathComponent("metadata.json"))

        let previous = cache[session.id]
        if session.transcript != previous?.transcript, let transcript = session.transcript {
            try atomicWrite(encoder.encode(transcript), to: folder.appendingPathComponent("transcript.json"))
            try atomicWrite(Data(transcript.plainText.utf8), to: folder.appendingPathComponent("transcript.txt"))
        }

        try saveReportsIfNeeded(session, previous: previous, folder: folder)
        cache[session.id] = session
    }

    func delete(id: UUID) throws {
        let folder = directory(for: id)
        if fileManager.fileExists(atPath: folder.path) {
            try fileManager.removeItem(at: folder)
        }
        cache.removeValue(forKey: id)
    }

    private func saveReportsIfNeeded(_ session: MeetingSession, previous: MeetingSession?, folder: URL) throws {
        let records = session.reportRecords
        guard records != previous?.reportRecords else { return }

        let reportMDURL = folder.appendingPathComponent("report.md")
        if let latest = records.last {
            try atomicWrite(
                Data(latest.report.markdown(transcript: session.transcript).utf8),
                to: reportMDURL
            )
        } else {
            removeItemIfNeeded(at: reportMDURL)
        }

        let reportsFolder = folder.appendingPathComponent("reports", isDirectory: true)
        guard !records.isEmpty else {
            removeItemIfNeeded(at: reportsFolder)
            return
        }

        try fileManager.createDirectory(at: reportsFolder, withIntermediateDirectories: true)
        let expectedNames = Set(records.map { "\($0.id.uuidString).md" })
        let existing = (try? fileManager.contentsOfDirectory(
            at: reportsFolder,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        for url in existing where url.pathExtension == "md" && !expectedNames.contains(url.lastPathComponent) {
            removeItemIfNeeded(at: url)
        }

        let previousByID = Dictionary(uniqueKeysWithValues: (previous?.reportRecords ?? []).map { ($0.id, $0) })
        for record in records where previousByID[record.id] != record {
            let url = reportsFolder.appendingPathComponent("\(record.id.uuidString).md")
            try atomicWrite(Data(record.report.markdown(transcript: session.transcript).utf8), to: url)
        }
    }

    private func ensureRoot() throws {
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
    }

    private func migrateSandboxSessionsIfNeeded() throws {
        guard shouldMigrateLegacySessions else { return }
        let migrationMarker = rootURL.appendingPathComponent(Self.legacyMigrationMarker)
        guard !fileManager.fileExists(atPath: migrationMarker.path) else { return }

        let legacyRoot = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Containers/com.morph.Quipu/Data/Library/Application Support/Quipu/Sessions", isDirectory: true)

        if legacyRoot.standardizedFileURL != rootURL.standardizedFileURL,
           fileManager.fileExists(atPath: legacyRoot.path) {
            let folders = try fileManager.contentsOfDirectory(
                at: legacyRoot,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
            for source in folders {
                let destination = rootURL.appendingPathComponent(source.lastPathComponent, isDirectory: true)
                guard !fileManager.fileExists(atPath: destination.path) else { continue }
                try fileManager.copyItem(at: source, to: destination)
            }
        }

        try Data().write(to: migrationMarker, options: .atomic)
    }

    private func atomicWrite(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
    }

    private func removeItemIfNeeded(at url: URL) {
        guard fileManager.fileExists(atPath: url.path) else { return }
        do {
            try fileManager.removeItem(at: url)
        } catch {
            Self.logger.debug("No se pudo limpiar \(url.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }
}
