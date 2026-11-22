import Foundation
import os

actor LocalMeetingRepository: MeetingRepository {
    enum RepositoryError: LocalizedError {
        case encodingFailed

        var errorDescription: String? { String(localized: "No se pudo guardar la sesión.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale) }
    }

    private static let logger = Logger(subsystem: "com.morph.Quipu", category: "LocalMeetingRepository")
    private static let legacyMigrationMarker = ".legacy-sandbox-migration-complete"
    private static let transactionDirectory = ".save-transaction"

    private struct SaveJournal: Codable {
        let paths: [String]
        let existing: [String]
    }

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
            ?? URL.applicationSupportDirectory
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
            for folder in folders where UUID(uuidString: folder.lastPathComponent) != nil {
                try recoverSave(in: folder)
            }
            cache = Dictionary(uniqueKeysWithValues: folders.compactMap { folder -> (UUID, MeetingSession)? in
                guard let session = loadSession(in: folder) else { return nil }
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
    ///
    /// The transcript lives only in transcript.json. It used to be embedded in metadata.json
    /// too (about 90% of that file, up to 650 KB), so renaming a call or moving it to another
    /// project rewrote the whole transcript.
    func save(_ session: MeetingSession) throws {
        let folder = directory(for: session.id)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        try recoverSave(in: folder)

        let previous = cache[session.id]
        var paths = [Self.metadataFileName]
        if session.transcript != previous?.transcript { paths += [Self.transcriptFileName, "transcript.txt"] }
        if session.reportRecords != previous?.reportRecords { paths += ["report.md", "reports"] }
        try beginSave(in: folder, paths: paths)
        do {
            if session.transcript != previous?.transcript {
                if let transcript = session.transcript {
                    try writeTranscript(transcript, in: folder)
                } else if previous?.transcript != nil {
                    try removeIfPresent(folder.appendingPathComponent(Self.transcriptFileName))
                    try removeIfPresent(folder.appendingPathComponent("transcript.txt"))
                }
            }
            try saveReportsIfNeeded(session, previous: previous, folder: folder)
            try writeMetadata(session, in: folder)
            let transaction = folder.appendingPathComponent(Self.transactionDirectory, isDirectory: true)
            let committed = folder.appendingPathComponent(".save-committed", isDirectory: true)
            // Renaming is the commit point. Cleanup can be interrupted without making a
            // partially removed backup look like a transaction that needs rollback.
            try fileManager.moveItem(at: transaction, to: committed)
            cache[session.id] = session
            removeItemIfNeeded(at: committed)
        } catch {
            // Keep the journal on disk if rollback itself fails; the next load retries it.
            try recoverSave(in: folder)
            throw error
        }
    }

    private func beginSave(in folder: URL, paths: [String]) throws {
        let journal = folder.appendingPathComponent(Self.transactionDirectory, isDirectory: true)
        try fileManager.createDirectory(at: journal, withIntermediateDirectories: false)
        var existing: [String] = []
        for path in paths {
            let source = folder.appendingPathComponent(path)
            if fileManager.fileExists(atPath: source.path) {
                try fileManager.copyItem(at: source, to: journal.appendingPathComponent(path))
                existing.append(path)
            }
        }
        // This marker is written only after all backups exist; no session files have changed yet.
        try encoder.encode(SaveJournal(paths: paths, existing: existing))
            .write(to: journal.appendingPathComponent("ready.json"), options: .atomic)
    }

    private func recoverSave(in folder: URL) throws {
        let journal = folder.appendingPathComponent(Self.transactionDirectory, isDirectory: true)
        let committed = folder.appendingPathComponent(".save-committed", isDirectory: true)
        if fileManager.fileExists(atPath: committed.path) { try fileManager.removeItem(at: committed) }
        guard fileManager.fileExists(atPath: journal.path) else { return }
        let ready = journal.appendingPathComponent("ready.json")
        if !fileManager.fileExists(atPath: ready.path) {
            try fileManager.removeItem(at: journal)
            return
        }
        let saved = try decoder.decode(SaveJournal.self, from: Data(contentsOf: ready))
        let allowed = Set([Self.metadataFileName, Self.transcriptFileName, "transcript.txt", "report.md", "reports"])
        guard Set(saved.paths).isSubset(of: allowed), Set(saved.existing).isSubset(of: Set(saved.paths)) else {
            throw RepositoryError.encodingFailed
        }
        // Never remove a current file when a required backup is missing.
        guard saved.existing.allSatisfy({ fileManager.fileExists(atPath: journal.appendingPathComponent($0).path) }) else {
            throw RepositoryError.encodingFailed
        }
        for path in saved.paths {
            let destination = folder.appendingPathComponent(path)
            try removeIfPresent(destination)
            if saved.existing.contains(path) {
                try fileManager.copyItem(at: journal.appendingPathComponent(path), to: destination)
            }
        }
        try fileManager.moveItem(at: journal, to: committed)
        try fileManager.removeItem(at: committed)
    }

    private func removeIfPresent(_ url: URL) throws {
        do { try fileManager.removeItem(at: url) }
        catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileNoSuchFileError { }
    }

    func delete(id: UUID) throws {
        let folder = directory(for: id)
        if fileManager.fileExists(atPath: folder.path) {
            try fileManager.removeItem(at: folder)
        }
        cache.removeValue(forKey: id)
    }

    /// Copies a complete session folder produced elsewhere (an iPhone recording delivered through
    /// iCloud) into the store. Returns nil when that session already exists here, so a delivery
    /// repeated after an interrupted import never overwrites local work.
    func adopt(folder source: URL) throws -> MeetingSession? {
        _ = try sessions()
        let metadata = try Data(contentsOf: source.appendingPathComponent(Self.metadataFileName))
        let id = try decoder.decode(MeetingSession.self, from: metadata).id
        let destination = directory(for: id)
        guard UUID(uuidString: source.lastPathComponent) == id else { throw RepositoryError.encodingFailed }
        guard cache[id] == nil else { return nil }
        guard !fileManager.fileExists(atPath: destination.path) else { throw RepositoryError.encodingFailed }

        // Hidden while copying, so a crash midway never leaves a half session in the list.
        let staging = rootURL.appendingPathComponent(".adopting-\(id.uuidString)", isDirectory: true)
        removeItemIfNeeded(at: staging)
        defer { removeItemIfNeeded(at: staging) }
        try fileManager.copyItem(at: source, to: staging)
        // Validate before committing the folder. An invalid delivery must remain retryable
        // and must never leave a destination that a later import mistakes for a saved session.
        guard let session = loadSession(in: staging, expectedID: id) else { throw RepositoryError.encodingFailed }
        try fileManager.moveItem(at: staging, to: destination)
        cache[id] = session
        return session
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
            try removeIfPresent(reportMDURL)
        }

        let reportsFolder = folder.appendingPathComponent("reports", isDirectory: true)
        guard !records.isEmpty else {
            try removeIfPresent(reportsFolder)
            return
        }

        try fileManager.createDirectory(at: reportsFolder, withIntermediateDirectories: true)
        let expectedNames = Set(records.map { "\($0.id.uuidString).md" })
        let existing = try fileManager.contentsOfDirectory(
            at: reportsFolder,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        for url in existing where url.pathExtension == "md" && !expectedNames.contains(url.lastPathComponent) {
            try removeIfPresent(url)
        }

        let previousByID = Dictionary((previous?.reportRecords ?? []).map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        for record in records where previousByID[record.id] != record {
            let url = reportsFolder.appendingPathComponent("\(record.id.uuidString).md")
            try atomicWrite(Data(record.report.markdown(transcript: session.transcript).utf8), to: url)
        }
    }

    private static let metadataFileName = "metadata.json"
    private static let transcriptFileName = "transcript.json"

    private func loadSession(in folder: URL, expectedID: UUID? = nil) -> MeetingSession? {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(Self.metadataFileName)),
              var session = try? decoder.decode(MeetingSession.self, from: data),
              session.id == (expectedID ?? UUID(uuidString: folder.lastPathComponent)),
              Self.hasSafeAudioPaths(session, in: folder) else { return nil }

        if session.transcript != nil {
            // Sessions saved by older builds embed the transcript in metadata.json. That copy
            // was always written in the same save as transcript.json, so it is authoritative:
            // make sure transcript.json matches it, then slim metadata.json once.
            do {
                if let transcript = session.transcript, loadTranscript(in: folder) != transcript {
                    try writeTranscript(transcript, in: folder)
                }
                try writeMetadata(session, in: folder)
            } catch {
                Self.logger.error("No se pudo migrar la transcripción de \(folder.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        } else {
            session.transcript = loadTranscript(in: folder)
        }
        return session
    }

    /// Session metadata is editable on disk and arrives from iCloud. Audio names must refer
    /// to files directly inside that session, including after resolving symbolic links.
    private static func hasSafeAudioPaths(_ session: MeetingSession, in folder: URL) -> Bool {
        let root = folder.resolvingSymlinksInPath().standardizedFileURL
        return [session.microphoneFileName, session.systemAudioFileName].compactMap { $0 }.allSatisfy { name in
            guard !name.isEmpty, name != ".", name != "..",
                  !name.contains("/"), !name.contains("\\") else { return false }
            let audioURL = folder.appendingPathComponent(name)
            guard (try? FileManager.default.destinationOfSymbolicLink(atPath: audioURL.path)) == nil else { return false }
            let parent = audioURL.resolvingSymlinksInPath()
                .deletingLastPathComponent().standardizedFileURL
            return parent == root
        }
    }

    private func loadTranscript(in folder: URL) -> MeetingTranscript? {
        let url = folder.appendingPathComponent(Self.transcriptFileName)
        guard let data = try? Data(contentsOf: url) else { return nil }
        do {
            return try decoder.decode(MeetingTranscript.self, from: data)
        } catch {
            Self.logger.error("Transcripción ilegible en \(folder.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private func writeTranscript(_ transcript: MeetingTranscript, in folder: URL) throws {
        try atomicWrite(encoder.encode(transcript), to: folder.appendingPathComponent(Self.transcriptFileName))
        try atomicWrite(Data(transcript.plainText.utf8), to: folder.appendingPathComponent("transcript.txt"))
    }

    private func writeMetadata(_ session: MeetingSession, in folder: URL) throws {
        var metadata = session
        metadata.transcript = nil
        try atomicWrite(encoder.encode(metadata), to: folder.appendingPathComponent(Self.metadataFileName))
    }

    private func ensureRoot() throws {
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
    }

    private func migrateSandboxSessionsIfNeeded() throws {
        #if os(macOS)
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
        #endif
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
