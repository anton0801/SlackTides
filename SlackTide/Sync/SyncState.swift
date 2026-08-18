import Foundation

enum SyncCollection: String, Codable, CaseIterable {
    case spots
    case trips
    case catches
    case gear
    case kits
    case companions
    case regulations
    case sessions
    case waterTemps = "water-temps"
}

struct SyncState: Codable, Equatable {
    var lastPullAt: Date?
    var lastPushAt: Date?
    var dirty: [String: Set<UUID>] = [:]
    var tombstones: [SyncDeletion] = []
    var profileDirty: Bool = false

    var pendingCount: Int {
        dirty.values.reduce(0) { $0 + $1.count } + tombstones.count + (profileDirty ? 1 : 0)
    }

    var hasWork: Bool { pendingCount > 0 }

    mutating func markDirty(_ collection: SyncCollection, _ id: UUID) {
        dirty[collection.rawValue, default: []].insert(id)
        tombstones.removeAll { $0.collection == collection.rawValue && $0.id == id }
    }

    mutating func markDeleted(_ collection: SyncCollection, _ id: UUID) {
        dirty[collection.rawValue]?.remove(id)
        let deletion = SyncDeletion(collection: collection.rawValue, id: id)
        if !tombstones.contains(deletion) {
            tombstones.append(deletion)
        }
    }

    mutating func clearDirty(_ collection: SyncCollection, _ ids: [UUID]) {
        guard var set = dirty[collection.rawValue] else { return }
        for id in ids { set.remove(id) }
        dirty[collection.rawValue] = set.isEmpty ? nil : set
    }

    func ids(_ collection: SyncCollection) -> Set<UUID> {
        dirty[collection.rawValue] ?? []
    }
}
