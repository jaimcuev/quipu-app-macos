import Foundation

/// The iCloud folder where iPhone recordings wait for the Mac. Only recordings made on iOS pass
/// through it, and the Mac removes each one as soon as it holds a local copy, so iCloud never
/// stores the library: just what is still in transit.
struct ICloudInbox: Sendable {
    static let containerIdentifier = "iCloud.com.morph.Quipu"

    let rootURL: URL

    /// Nil when the device has no iCloud account or iCloud Drive is turned off for Quipu.
    /// Blocks while the system sets the container up, so never call it on the main thread.
    static func locate() -> ICloudInbox? {
        guard let container = FileManager.default.url(forUbiquityContainerIdentifier: containerIdentifier) else {
            return nil
        }
        return ICloudInbox(rootURL: container.appendingPathComponent("Inbox", isDirectory: true))
    }

    func directory(for id: UUID) -> URL {
        rootURL.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    func contains(_ id: UUID) -> Bool {
        FileManager.default.fileExists(atPath: directory(for: id).path)
    }

    /// Session folders currently waiting, whether or not their contents have been downloaded.
    func pendingFolders() -> [URL] {
        let folders = (try? FileManager.default.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        return folders.filter { UUID(uuidString: $0.lastPathComponent) != nil }
    }

    /// Hands a copy of a finished session folder to iCloud. The copy is staged outside the
    /// container and moved in whole, so the Mac never sees a folder that is still being written.
    func deliver(folder: URL, id: UUID) throws {
        let fileManager = FileManager.default
        guard !contains(id) else { return }
        try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)
        let staging = fileManager.temporaryDirectory
            .appendingPathComponent("quipu-upload-\(id.uuidString)", isDirectory: true)
        try? fileManager.removeItem(at: staging)
        try fileManager.copyItem(at: folder, to: staging)
        do {
            try fileManager.setUbiquitous(true, itemAt: staging, destinationURL: directory(for: id))
        } catch {
            try? fileManager.removeItem(at: staging)
            throw error
        }
    }

    /// True once every file of the session has reached Apple's servers.
    func isUploaded(_ id: UUID) -> Bool {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory(for: id),
            includingPropertiesForKeys: [.ubiquitousItemIsUploadedKey]
        )) ?? []
        return !files.isEmpty && files.allSatisfy {
            (try? $0.resourceValues(forKeys: [.ubiquitousItemIsUploadedKey]))?.ubiquitousItemIsUploaded == true
        }
    }

    func remove(_ id: UUID) throws {
        let folder = directory(for: id)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        var coordinationError: NSError?
        var removalError: Error?
        NSFileCoordinator().coordinate(writingItemAt: folder, options: .forDeleting, error: &coordinationError) { url in
            do {
                try FileManager.default.removeItem(at: url)
            } catch {
                removalError = error
            }
        }
        if let error = coordinationError ?? removalError { throw error }
    }
}
