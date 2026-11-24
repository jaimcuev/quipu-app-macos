import Foundation

/// Local synchronization state. The acknowledged snapshot is the merge base; local changes
/// remain in the regular stores until an upload succeeds.
struct CloudOrganizationState: Codable, Equatable, Sendable {
    var organizationID: UUID
    var recordName: String
    var zoneName: String
    var ownerName: String
    var isSharedDatabase: Bool
    var acknowledgedSnapshot: SharedOrganizationSnapshot
}

final class CloudOrganizationStateStore {
    private let url: URL
    init(url: URL? = nil, fileManager: FileManager = .default) {
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? URL.applicationSupportDirectory
        self.url = url ?? support.appendingPathComponent("Quipu/cloud-organization-state.json")
    }

    /// Missing state means this device has not joined a space. Corrupt state is surfaced, not
    /// mistaken for an empty database, since that could cause a second share or overwrite.
    func load() throws -> [CloudOrganizationState] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try JSONDecoder().decode([CloudOrganizationState].self, from: Data(contentsOf: url))
    }

    func persist(_ states: [CloudOrganizationState]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(states).write(to: url, options: .atomic)
    }
}
