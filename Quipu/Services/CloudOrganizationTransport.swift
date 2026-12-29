import CloudKit
import Foundation

/// CloudKit transport for the explicitly shareable snapshot. This service does not receive
/// sessions, recordings, transcripts, reports, or local participant links.
struct CloudOrganizationTransport {
    enum Failure: LocalizedError {
        case unavailable
        case invalidRecord
        case invalidSnapshot
        case missingResult
        case shareUnavailable
        case invitationNotFound
        case invitationRemoved

        var errorDescription: String? {
            switch self {
            case .unavailable: String(localized: "iCloud is not available on this Mac.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .invalidRecord: String(localized: "The shared record does not contain a valid organization chart.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .invalidSnapshot: String(localized: "The shared organization chart belongs to another organization.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .missingResult: String(localized: "iCloud did not return the operation result.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .shareUnavailable: String(localized: "The invitation is no longer available. Ask the owner to share the organization again.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .invitationNotFound: String(localized: "No se encontró la invitación en iCloud. Comprueba que ambas Mac usen la misma versión distribuida de Quipu y pide una invitación nueva. También puede que la invitación haya sido revocada.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            case .invitationRemoved: String(localized: "Ya no tienes acceso a esta organización. Pide al propietario una invitación nueva.", bundle: AppLanguage.bundle, locale: AppLanguage.current.locale)
            }
        }
    }

    /// A cancelled or stopped share can be deleted by Apple's sharing UI while its root
    /// record and the local sync state remain. The owner can safely recreate the share using
    /// the latest root record; participant devices must ask the owner for a new invitation.
    func share(for record: CKRecord, shared: Bool, title: String) async throws -> CKShare {
        let database = shared ? container.sharedCloudDatabase : container.privateCloudDatabase
        if let shareID = record.share?.recordID {
            guard let existing = try await database.record(for: shareID) as? CKShare else { throw Failure.invalidRecord }
            return existing
        }
        guard !shared else { throw Failure.shareUnavailable }
        let share = CKShare(rootRecord: record)
        share.publicPermission = .none
        share[CKShare.SystemFieldKey.title] = title as CKRecordValue
        let result = try await database.modifyRecords(saving: [record, share], deleting: [], savePolicy: .ifServerRecordUnchanged)
        guard let rootResult = result.saveResults[record.recordID],
              let shareResult = result.saveResults[share.recordID] else { throw Failure.missingResult }
        _ = try rootResult.get()
        guard let savedShare = try shareResult.get() as? CKShare else { throw Failure.invalidRecord }
        return savedShare
    }

    /// A versioned envelope prevents older builds from writing project metadata back
    /// after this device has migrated a shared record.
    struct Envelope: Codable {
        let formatVersion: Int
        let organizationSnapshot: SharedOrganizationSnapshot
    }
    static func encodePayload(_ snapshot: SharedOrganizationSnapshot) throws -> Data {
        let data = try JSONEncoder().encode(Envelope(formatVersion: 2, organizationSnapshot: snapshot.withoutPrivateProjects()))
        _ = try decodePayload(data)
        return data
    }
    static func decodePayload(_ data: Data) throws -> SharedOrganizationSnapshot {
        let decoder = JSONDecoder()
        let decoded: SharedOrganizationSnapshot
        if let envelope = try? decoder.decode(Envelope.self, from: data) {
            guard envelope.formatVersion == 2 else { throw Failure.invalidRecord }
            decoded = envelope.organizationSnapshot
        } else {
            decoded = try decoder.decode(SharedOrganizationSnapshot.self, from: data)
        }
        let snapshot = decoded.withoutPrivateProjects()
        let people = snapshot.directory.people
        guard snapshot.organization.id == snapshot.directory.id else { throw Failure.invalidSnapshot }
        guard Set(people.map(\.id)).count == people.count,
              Set(snapshot.directory.customFields.map(\.id)).count == snapshot.directory.customFields.count else {
            throw Failure.invalidRecord
        }
        let byID = Dictionary(uniqueKeysWithValues: people.map { ($0.id, $0) })
        for person in people {
            var visited = Set<UUID>()
            var current: UUID? = person.id
            while let id = current {
                guard visited.insert(id).inserted, let node = byID[id] else { throw Failure.invalidRecord }
                current = node.managerID
            }
        }
        return snapshot
    }
    static func payloadNeedsMigration(_ data: Data) -> Bool {
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data) else { return true }
        return !envelope.organizationSnapshot.projects.isEmpty || envelope.organizationSnapshot.directory.people.contains { !($0.projectIDs ?? []).isEmpty }
    }

    let container: CKContainer

    init(container: CKContainer = CKContainer(identifier: "iCloud.com.morph.Quipu")) {
        self.container = container
    }

    func create(_ snapshot: SharedOrganizationSnapshot) async throws -> (record: CKRecord, share: CKShare) {
        guard try await container.accountStatus() == .available else { throw Failure.unavailable }
        guard snapshot.directory.id == snapshot.organization.id else { throw Failure.invalidSnapshot }
        let payload = try Self.encodePayload(snapshot)
        let zone = CKRecordZone(zoneName: "organization-\(snapshot.organization.id.uuidString)")
        let database = container.privateCloudDatabase
        _ = try await database.save(zone)
        let record = CKRecord(recordType: "SharedOrganization", recordID: CKRecord.ID(recordName: "organization", zoneID: zone.zoneID))
        record["payload"] = payload as CKRecordValue
        let share = CKShare(rootRecord: record)
        share.publicPermission = .none
        share[CKShare.SystemFieldKey.title] = snapshot.organization.name as CKRecordValue
        let result = try await database.modifyRecords(saving: [record, share], deleting: [], savePolicy: .ifServerRecordUnchanged)
        guard let recordResult = result.saveResults[record.recordID],
              let shareResult = result.saveResults[share.recordID] else { throw Failure.missingResult }
        let savedRecord = try recordResult.get()
        guard let savedShare = try shareResult.get() as? CKShare else { throw Failure.invalidRecord }
        return (savedRecord, savedShare)
    }

    func fetch(id: CKRecord.ID, shared: Bool) async throws -> (record: CKRecord, snapshot: SharedOrganizationSnapshot) {
        let database = shared ? container.sharedCloudDatabase : container.privateCloudDatabase
        let record = try await database.record(for: id)
        guard let payload = record["payload"] as? Data else { throw Failure.invalidRecord }
        let snapshot = try Self.decodePayload(payload)
        guard snapshot.organization.id == snapshot.directory.id else { throw Failure.invalidSnapshot }
        return (record, snapshot)
    }

    /// The record must be the version used for merging. CloudKit rejects a concurrent update
    /// instead of overwriting it; the caller must fetch again and rerun the merge.
    func save(_ snapshot: SharedOrganizationSnapshot, basedOn record: CKRecord, shared: Bool) async throws -> CKRecord {
        guard snapshot.organization.id == snapshot.directory.id else { throw Failure.invalidSnapshot }
        guard let currentData = record["payload"] as? Data,
              let current = try? Self.decodePayload(currentData),
              current.organization.id == snapshot.organization.id else { throw Failure.invalidSnapshot }
        record["payload"] = try Self.encodePayload(snapshot) as CKRecordValue
        let database = shared ? container.sharedCloudDatabase : container.privateCloudDatabase
        let result = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged)
        guard let saved = result.saveResults[record.recordID] else { throw Failure.missingResult }
        return try saved.get()
    }

    func accept(_ metadata: CKShare.Metadata) async throws -> (record: CKRecord, snapshot: SharedOrganizationSnapshot) {
        guard metadata.containerIdentifier == container.containerIdentifier,
              let rootID = metadata.hierarchicalRootRecordID else { throw Failure.invalidRecord }
        if try Self.invitationNeedsAcceptance(metadata.participantStatus) {
            do { _ = try await container.accept(metadata) }
            catch {
                if Self.isMissingInvitation(error) { throw Failure.invitationNotFound }
                throw error
            }
        }
        return try await fetch(id: rootID, shared: true)
    }

    static func invitationNeedsAcceptance(_ status: CKShare.ParticipantAcceptanceStatus) throws -> Bool {
        switch status {
        case .accepted: return false
        case .pending: return true
        case .removed: throw Failure.invitationRemoved
        case .unknown: throw Failure.shareUnavailable
        @unknown default: throw Failure.shareUnavailable
        }
    }

    /// CloudKit can wrap per-share errors; inspect codes rather than exposing the share URL.
    static func isMissingInvitation(_ error: Error) -> Bool {
        let error = error as NSError
        if error.domain == CKError.errorDomain && error.code == CKError.unknownItem.rawValue { return true }
        if let errors = error.userInfo[CKPartialErrorsByItemIDKey] as? [AnyHashable: Error],
           errors.values.contains(where: { isMissingInvitation($0) }) { return true }
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? Error { return isMissingInvitation(underlying) }
        return false
    }

    static func isMissingOwnerRecord(_ error: Error) -> Bool {
        let error = error as NSError
        if error.domain == CKError.errorDomain,
           [CKError.unknownItem.rawValue, CKError.zoneNotFound.rawValue].contains(error.code) { return true }
        if let errors = error.userInfo[CKPartialErrorsByItemIDKey] as? [AnyHashable: Error],
           errors.values.contains(where: { isMissingOwnerRecord($0) }) { return true }
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? Error { return isMissingOwnerRecord(underlying) }
        return false
    }
}
