import Foundation

/// Plans a sync against the last acknowledged version without changing local or remote data.
/// The caller must keep the local snapshot and merge base durable until any save succeeds.
enum CloudOrganizationSyncPlanner {
    enum Decision: Equatable {
        case unchanged
        case download(SharedOrganizationSnapshot)
        case upload(SharedOrganizationSnapshot)
        case conflict([SharedOrganizationConflict])
    }

    static func plan(base: SharedOrganizationSnapshot, local: SharedOrganizationSnapshot, remote: SharedOrganizationSnapshot) -> Decision {
        let result = SharedOrganizationMerge.merge(base: base, local: local, remote: remote)
        guard let merged = result.snapshot else { return .conflict(result.conflicts) }
        if merged != remote { return .upload(merged) }
        if merged != local { return .download(merged) }
        return .unchanged
    }
}
