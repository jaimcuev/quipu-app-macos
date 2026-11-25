import Foundation

/// Coalesces edits made while a share or sync operation is suspended on iCloud.
/// Local stores remain authoritative; this queue only requests a prompt follow-up sync.
struct CloudOrganizationSyncQueue {
    private var deferred: Set<UUID> = []

    /// Returns true when the caller can start now; otherwise remembers one follow-up.
    mutating func request(_ id: UUID, isBusy: Bool) -> Bool {
        guard isBusy else { return true }
        deferred.insert(id)
        return false
    }

    /// Called after any operation for this organization releases its busy flag.
    mutating func finish(_ id: UUID) -> Bool {
        deferred.remove(id) != nil
    }
}
