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
    /// False means an older, unscoped state has not yet been checked against this environment.
    var environmentVerified: Bool? = nil

    func identifies(recordName: String, zoneName: String, ownerName: String) -> Bool {
        self.recordName == recordName && self.zoneName == zoneName && self.ownerName == ownerName
    }
}

final class CloudOrganizationStateStore {
    private let url: URL
    private let legacyURL: URL?

    enum Environment: String, Sendable {
        case development = "Development"
        case production = "Production"
    }

    init(url: URL? = nil, environment: Environment? = nil, supportDirectory: URL? = nil, fileManager: FileManager = .default) {
        let support = supportDirectory ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? URL.applicationSupportDirectory
        let legacy = support.appendingPathComponent("Quipu/cloud-organization-state.json")
        if let url {
            self.url = url
            self.legacyURL = nil
        } else if let environment {
            self.url = support.appendingPathComponent("Quipu/cloud-organization-state-\(environment.rawValue.lowercased()).json")
            self.legacyURL = legacy
        } else {
            self.url = legacy
            self.legacyURL = nil
        }
    }

    /// Missing state means this device has not joined a space. Corrupt state is surfaced, not
    /// mistaken for an empty database, since that could cause a second share or overwrite.
    func load() throws -> [CloudOrganizationState] {
        let source: URL
        if FileManager.default.fileExists(atPath: url.path) { source = url }
        else if let legacyURL, FileManager.default.fileExists(atPath: legacyURL.path) { source = legacyURL }
        else { return [] }
        var states = try JSONDecoder().decode([CloudOrganizationState].self, from: Data(contentsOf: source))
        if source == legacyURL {
            for index in states.indices { states[index].environmentVerified = false }
        }
        return states
    }

    func persist(_ states: [CloudOrganizationState]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(states).write(to: url, options: .atomic)
    }
}
