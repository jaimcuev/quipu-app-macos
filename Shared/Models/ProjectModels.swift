import Foundation

/// A durable local identity shared by all projects that belong to one company.
struct MeetingOrganization: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String

    init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name
    }
}

struct PersonCustomField: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    init(id: UUID = UUID(), name: String) { self.id = id; self.name = name }
}

struct OrganizationPerson: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String
    var role: String
    var department: String
    var email: String?
    var projectIDs: [UUID]?
    var linkedinURL: String
    var notes: String
    var managerID: UUID?
    var customValues: [UUID: String]

    init(id: UUID = UUID(), name: String, role: String = "", department: String = "", email: String? = nil, projectIDs: [UUID]? = nil, linkedinURL: String = "", notes: String = "", managerID: UUID? = nil, customValues: [UUID: String] = [:]) {
        self.id = id
        self.name = name
        self.role = role
        self.department = department
        self.email = email
        self.projectIDs = projectIDs
        self.linkedinURL = linkedinURL
        self.notes = notes
        self.managerID = managerID
        self.customValues = customValues
    }
}

struct OrganizationDirectory: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var people: [OrganizationPerson]
    var customFields: [PersonCustomField]
    init(id: UUID, people: [OrganizationPerson] = [], customFields: [PersonCustomField] = []) {
        self.id = id
        self.people = people
        self.customFields = customFields
    }
}

/// Person links for local sessions are kept apart from the organization directory so a future
/// shared directory can sync profiles without sharing the user's meeting history.
struct SessionParticipantPersonLink: Codable, Hashable, Sendable {
    var sessionID: UUID
    var participantName: String
    var personID: UUID
}

final class OrganizationDirectoryStore {
    private let url: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    init(url: URL? = nil, fileManager: FileManager = .default) {
        if let url { self.url = url }
        else {
            let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? URL.applicationSupportDirectory
            self.url = support.appendingPathComponent("Quipu/organization-directories.json")
        }
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }
    func load() -> [UUID: OrganizationDirectory] {
        let directories = (try? Data(contentsOf: url)).flatMap { try? decoder.decode([OrganizationDirectory].self, from: $0) } ?? []
        return Dictionary(uniqueKeysWithValues: directories.map { ($0.id, $0) })
    }
    func persist(_ directories: [UUID: OrganizationDirectory]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(directories.values.sorted { $0.id.uuidString < $1.id.uuidString }).write(to: url, options: .atomic)
    }
}

final class SessionParticipantLinkStore {
    private let url: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    init(url: URL? = nil, fileManager: FileManager = .default) {
        if let url { self.url = url }
        else {
            let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? URL.applicationSupportDirectory
            self.url = support.appendingPathComponent("Quipu/session-participant-links.json")
        }
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }
    func load() -> [SessionParticipantPersonLink] {
        (try? Data(contentsOf: url)).flatMap { try? decoder.decode([SessionParticipantPersonLink].self, from: $0) } ?? []
    }
    func persist(_ links: [SessionParticipantPersonLink]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(links).write(to: url, options: .atomic)
    }
}

/// A lightweight local grouping for calls. The default project is stable so sessions saved by
/// older versions can belong to it without requiring a migration pass.
struct MeetingProject: Identifiable, Codable, Hashable, Sendable {
    static let defaultID = UUID(uuidString: "9F803B41-0DE4-4B22-91B7-C76B3CC6AA10")!
    static let `default` = MeetingProject(id: defaultID, name: "Default", isDefault: true)

    var id: UUID
    var name: String
    /// Optional because projects created before this field existed have no client attached.
    var clientName: String?
    /// Optional so projects created by older versions remain valid and unassigned.
    var organizationID: UUID?
    var isDefault: Bool
    /// Sections tracked by this project's living context. They belong to the project rather
    /// than to a call-report template because each project can need a different lens.
    var contextSections: [ReportSectionSpec]

    init(
        id: UUID = UUID(),
        name: String,
        clientName: String? = nil,
        organizationID: UUID? = nil,
        isDefault: Bool = false,
        contextSections: [ReportSectionSpec] = .projectContextDefaults
    ) {
        self.id = id
        self.name = name
        self.clientName = clientName
        self.organizationID = organizationID
        self.isDefault = isDefault
        self.contextSections = contextSections
    }

    private enum CodingKeys: String, CodingKey { case id, name, clientName, organizationID, isDefault, contextSections }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        clientName = try values.decodeIfPresent(String.self, forKey: .clientName)
        organizationID = try values.decodeIfPresent(UUID.self, forKey: .organizationID)
        isDefault = try values.decodeIfPresent(Bool.self, forKey: .isDefault) ?? false
        // Existing projects gain the useful defaults without a migration pass.
        contextSections = try values.decodeIfPresent([ReportSectionSpec].self, forKey: .contextSections)
            ?? .projectContextDefaults
    }
}

/// Stored separately to keep projects.json readable by existing Quipu versions.
final class OrganizationStore {
    private let url: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(url: URL? = nil, fileManager: FileManager = .default) {
        if let url { self.url = url }
        else {
            let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL.applicationSupportDirectory
            self.url = support.appendingPathComponent("Quipu/organizations.json")
        }
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }

    func load() -> [MeetingOrganization] {
        (try? Data(contentsOf: url)).flatMap { try? decoder.decode([MeetingOrganization].self, from: $0) } ?? []
    }

    func persist(_ organizations: [MeetingOrganization]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(organizations.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending })
            .write(to: url, options: .atomic)
    }
}

extension Array where Element == ReportSectionSpec {
    static let projectContextDefaults: [ReportSectionSpec] = [
        ReportSectionSpec(key: "overview", title: "Current overview", kind: .text),
        ReportSectionSpec(key: "stakeholders", title: "Stakeholders and roles", kind: .list),
        ReportSectionSpec(key: "technicalComponents", title: "Technical components", kind: .list),
        ReportSectionSpec(key: "decisions", title: "Current decisions", kind: .list),
        ReportSectionSpec(key: "risks", title: "Risks and open issues", kind: .list),
        ReportSectionSpec(key: "nextSteps", title: "Next steps", kind: .list)
    ]
}

/// The synthesized, cross-call view of a project. The original calls remain the source of
/// truth; this only stores the latest useful reading of them and its provenance.
struct ProjectContextDocument: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var projectID: UUID
    var report: MeetingReport
    var updatedAt: Date
    var sourceSessionIDs: [UUID]

    init(
        id: UUID = UUID(),
        projectID: UUID,
        report: MeetingReport,
        updatedAt: Date,
        sourceSessionIDs: [UUID]
    ) {
        self.id = id
        self.projectID = projectID
        self.report = report
        self.updatedAt = updatedAt
        self.sourceSessionIDs = sourceSessionIDs
    }

    private enum CodingKeys: String, CodingKey { case id, projectID, report, updatedAt, sourceSessionIDs }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        projectID = try values.decode(UUID.self, forKey: .projectID)
        report = try values.decode(MeetingReport.self, forKey: .report)
        updatedAt = try values.decode(Date.self, forKey: .updatedAt)
        sourceSessionIDs = try values.decode([UUID].self, forKey: .sourceSessionIDs)
    }
}

final class ProjectContextStore {
    private let url: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(url: URL? = nil, fileManager: FileManager = .default) {
        if let url {
            self.url = url
        } else {
            let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL.applicationSupportDirectory
            self.url = support.appendingPathComponent("Quipu/project-contexts.json")
        }
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    /// Reads both the original one-document-per-project format and the versioned history.
    func load() -> [UUID: [ProjectContextDocument]] {
        guard let data = try? Data(contentsOf: url),
              let documents = try? decoder.decode([ProjectContextDocument].self, from: data)
        else { return [:] }
        return Dictionary(grouping: documents, by: \.projectID).mapValues {
            $0.sorted { $0.updatedAt > $1.updatedAt }
        }
    }

    func persist(_ history: [UUID: [ProjectContextDocument]]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let documents = history.values.flatMap { $0 }.sorted { $0.updatedAt > $1.updatedAt }
        try encoder.encode(documents).write(to: url, options: .atomic)
    }
}

/// Keeps project metadata separate from call folders. Calls only persist their project ID, so
/// recordings and transcripts retain the same on-disk layout as previous Quipu versions.
final class ProjectStore {
    private let url: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(url: URL? = nil, fileManager: FileManager = .default) {
        if let url {
            self.url = url
        } else {
            let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL.applicationSupportDirectory
            self.url = support.appendingPathComponent("Quipu/projects.json")
        }
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    }

    func load() -> [MeetingProject] {
        let saved = (try? Data(contentsOf: url)).flatMap { try? decoder.decode([MeetingProject].self, from: $0) } ?? []
        let withoutDuplicateDefault = saved.filter { $0.id != MeetingProject.defaultID }
        return [MeetingProject.default] + withoutDuplicateDefault.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    func persist(_ projects: [MeetingProject]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(projects.filter { !$0.isDefault }).write(to: url, options: .atomic)
    }
}
