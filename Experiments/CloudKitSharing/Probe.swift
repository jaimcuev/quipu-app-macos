// Isolated CloudKit experiment. This deliberately never reads Quipu's local data.
import CloudKit
import Foundation

enum ProbeError: LocalizedError {
    case usage, unavailable, missingRoot, missingURL, unexpectedConflictResult
    var errorDescription: String? {
        switch self {
        case .usage: "Usage: probe create | owner-read <zone> | delete-zone <name> | accept <url> | read <url> | write <url> <value> | conflict <url>"
        case .unavailable: "An available iCloud account and CloudKit entitlement are required."
        case .missingRoot: "The share does not contain a root record."
        case .missingURL: "CloudKit did not return a share URL."
        case .unexpectedConflictResult: "The stale update unexpectedly succeeded."
        }
    }
}

@main
struct CloudKitSharingProbe {
    static func main() async {
        do { try await run() }
        catch {
            FileHandle.standardError.write(Data("Error: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }

    static func run() async throws {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let command = args.first else { throw ProbeError.usage }
        let containerID = ProcessInfo.processInfo.environment["QUIPU_PROBE_CONTAINER"] ?? "iCloud.com.morph.Quipu"
        let container = CKContainer(identifier: containerID)
        guard try await container.accountStatus() == .available else { throw ProbeError.unavailable }
        if command == "create" {
            let zone = CKRecordZone(zoneName: "QuipuProbe-\(UUID().uuidString)")
            let db = container.privateCloudDatabase
            _ = try await db.save(zone)
            let root = CKRecord(recordType: "QuipuSharingProbe", recordID: CKRecord.ID(recordName: "root", zoneID: zone.zoneID))
            root["name"] = "Synthetic profile" as CKRecordValue
            root["role"] = "Initial role" as CKRecordValue
            let share = CKShare(rootRecord: root)
            share[CKShare.SystemFieldKey.title] = "Quipu synthetic sharing probe" as CKRecordValue
            // For this experiment only: anyone with the URL can edit synthetic data.
            // Production must use restricted invitations and the system sharing UI.
            share.publicPermission = .readWrite
            let result = try await db.modifyRecords(saving: [root, share], deleting: [])
            guard let rootResult = result.saveResults[root.recordID] else { throw ProbeError.missingRoot }
            _ = try rootResult.get()
            guard let saved = try result.saveResults[share.recordID]?.get() as? CKShare, let url = saved.url else { throw ProbeError.missingURL }
            print("SYNTHETIC DATA ONLY — anyone with this URL can edit:\n\(url.absoluteString)")
            print("Zone: \(zone.zoneID.zoneName). Delete this zone in CloudKit Console after the experiment.")
            return
        }
        if command == "owner-read" {
            guard args.count == 2, args[1].hasPrefix("QuipuProbe-") else { throw ProbeError.usage }
            let zoneID = CKRecordZone.ID(zoneName: args[1], ownerName: CKCurrentUserDefaultName)
            let record = try await container.privateCloudDatabase.record(for: CKRecord.ID(recordName: "root", zoneID: zoneID))
            print("Name: \(record["name"] as? String ?? "")\nRole: \(record["role"] as? String ?? "")")
            return
        }
        if command == "delete-zone" {
            guard args.count == 2, args[1].hasPrefix("QuipuProbe-") else { throw ProbeError.usage }
            _ = try await container.privateCloudDatabase.deleteRecordZone(withID: CKRecordZone.ID(zoneName: args[1], ownerName: CKCurrentUserDefaultName))
            print("Synthetic zone deleted.")
            return
        }
        guard args.count >= 2, let url = URL(string: args[1]) else { throw ProbeError.usage }
        let metadata = try await container.shareMetadata(for: url)
        if command == "accept" {
            _ = try await container.accept(metadata)
            print("Share accepted. Run read with the same URL.")
            return
        }
        guard let id = metadata.hierarchicalRootRecordID else { throw ProbeError.missingRoot }
        let db = container.sharedCloudDatabase
        switch command {
        case "read":
            let record = try await db.record(for: id)
            print("Name: \(record["name"] as? String ?? "")\nRole: \(record["role"] as? String ?? "")")
        case "write":
            guard args.count >= 3 else { throw ProbeError.usage }
            let record = try await db.record(for: id)
            record["role"] = args[2] as CKRecordValue
            let result = try await db.modifyRecords(saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged)
            guard let saved = result.saveResults[id] else { throw ProbeError.missingRoot }
            _ = try saved.get()
            print("Saved.")
        case "conflict":
            let first = try await db.record(for: id)
            let stale = try await db.record(for: id)
            first["role"] = "First update" as CKRecordValue
            let firstResult = try await db.modifyRecords(saving: [first], deleting: [], savePolicy: .ifServerRecordUnchanged)
            guard let saved = firstResult.saveResults[id] else { throw ProbeError.missingRoot }
            _ = try saved.get()
            stale["role"] = "Stale update" as CKRecordValue
            do {
                let result = try await db.modifyRecords(saving: [stale], deleting: [], savePolicy: .ifServerRecordUnchanged)
                guard let update = result.saveResults[id] else { throw ProbeError.missingRoot }
                _ = try update.get()
            } catch let error as CKError where error.code == .serverRecordChanged {
                print("Conflict detected: CloudKit rejected the stale update.")
                return
            }
            throw ProbeError.unexpectedConflictResult
        default: throw ProbeError.usage
        }
    }
}
