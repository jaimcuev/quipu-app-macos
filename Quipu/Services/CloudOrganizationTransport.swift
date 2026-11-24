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

        var errorDescription: String? {
            switch self {
            case .unavailable: "iCloud no está disponible en esta Mac."
            case .invalidRecord: "El registro compartido no contiene un organigrama válido."
            case .invalidSnapshot: "El organigrama compartido pertenece a otra organización."
            case .missingResult: "iCloud no devolvió el resultado de la operación."
            case .shareUnavailable: "La invitación ya no está disponible. Pide al propietario que vuelva a compartir la organización."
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

    let container: CKContainer

    init(container: CKContainer = CKContainer(identifier: "iCloud.com.morph.Quipu")) {
        self.container = container
    }

    func create(_ snapshot: SharedOrganizationSnapshot) async throws -> (record: CKRecord, share: CKShare) {
        guard try await container.accountStatus() == .available else { throw Failure.unavailable }
        guard snapshot.directory.id == snapshot.organization.id else { throw Failure.invalidSnapshot }
        let zone = CKRecordZone(zoneName: "organization-\(snapshot.organization.id.uuidString)")
        let database = container.privateCloudDatabase
        _ = try await database.save(zone)
        let record = CKRecord(recordType: "SharedOrganization", recordID: CKRecord.ID(recordName: "organization", zoneID: zone.zoneID))
        record["payload"] = try JSONEncoder().encode(snapshot) as CKRecordValue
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
        let snapshot = try JSONDecoder().decode(SharedOrganizationSnapshot.self, from: payload)
        guard snapshot.organization.id == snapshot.directory.id else { throw Failure.invalidSnapshot }
        return (record, snapshot)
    }

    /// The record must be the version used for merging. CloudKit rejects a concurrent update
    /// instead of overwriting it; the caller must fetch again and rerun the merge.
    func save(_ snapshot: SharedOrganizationSnapshot, basedOn record: CKRecord, shared: Bool) async throws -> CKRecord {
        guard snapshot.organization.id == snapshot.directory.id else { throw Failure.invalidSnapshot }
        guard let currentData = record["payload"] as? Data,
              let current = try? JSONDecoder().decode(SharedOrganizationSnapshot.self, from: currentData),
              current.organization.id == snapshot.organization.id else { throw Failure.invalidSnapshot }
        record["payload"] = try JSONEncoder().encode(snapshot) as CKRecordValue
        let database = shared ? container.sharedCloudDatabase : container.privateCloudDatabase
        let result = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged)
        guard let saved = result.saveResults[record.recordID] else { throw Failure.missingResult }
        return try saved.get()
    }

    func accept(_ metadata: CKShare.Metadata) async throws -> (record: CKRecord, snapshot: SharedOrganizationSnapshot) {
        guard metadata.containerIdentifier == container.containerIdentifier,
              let rootID = metadata.hierarchicalRootRecordID else { throw Failure.invalidRecord }
        _ = try await container.accept(metadata)
        return try await fetch(id: rootID, shared: true)
    }
}
