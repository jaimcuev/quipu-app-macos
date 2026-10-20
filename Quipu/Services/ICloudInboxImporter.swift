import Foundation
import os

/// Moves iPhone recordings from the iCloud inbox into the local library. A recording is taken
/// only when all of its files are downloaded, and it is removed from iCloud only after the local
/// copy exists, so an interruption at any point leaves it either in iCloud or on this Mac.
struct ICloudInboxImporter: Sendable {
    private static let logger = Logger(subsystem: "com.morph.Quipu", category: "ICloudInboxImporter")

    let inbox: ICloudInbox
    let repository: any MeetingRepository

    func importReady() async -> [MeetingSession] {
        var imported: [MeetingSession] = []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        for folder in inbox.pendingFolders() {
            let metadataURL = folder.appendingPathComponent("metadata.json")
            guard Self.isReady(metadataURL),
                  let data = try? Data(contentsOf: metadataURL),
                  let session = try? decoder.decode(MeetingSession.self, from: data),
                  UUID(uuidString: folder.lastPathComponent) == session.id else { continue }

            let audioURLs = [session.microphoneFileName, session.systemAudioFileName]
                .compactMap { $0 }
                .map { folder.appendingPathComponent($0) }
            // Ask for every file before deciding, so they download in parallel.
            guard audioURLs.map(Self.isReady).allSatisfy({ $0 }) else { continue }

            do {
                if let adopted = try await repository.adopt(folder: folder) {
                    imported.append(adopted)
                }
                try inbox.remove(session.id)
            } catch {
                Self.logger.error("No se pudo importar \(folder.lastPathComponent, privacy: .public) desde iCloud: \(error.localizedDescription, privacy: .public)")
            }
        }
        return imported
    }

    /// True when the file is fully on disk. Otherwise starts its download; the inbox watcher
    /// fires again once it lands.
    private static func isReady(_ url: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        let status = (try? url.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey]))?
            .ubiquitousItemDownloadingStatus
        // Files outside iCloud report no status at all.
        guard let status, status != .current else { return true }
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        return false
    }
}

/// Reports every change iCloud makes inside Quipu's container: a recording arriving from the
/// iPhone, or one of its files finishing its download.
@MainActor
final class ICloudInboxWatcher {
    private let query = NSMetadataQuery()
    private var observers: [NSObjectProtocol] = []

    func start(onChange: @escaping @MainActor () -> Void) {
        guard observers.isEmpty else { return }
        query.searchScopes = [NSMetadataQueryUbiquitousDataScope]
        query.predicate = NSPredicate(format: "%K LIKE '*'", NSMetadataItemFSNameKey)
        observers = [Notification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate].map { name in
            NotificationCenter.default.addObserver(forName: name, object: query, queue: .main) { _ in
                MainActor.assumeIsolated { onChange() }
            }
        }
        query.start()
    }
}
