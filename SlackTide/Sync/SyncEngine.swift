import Foundation
import SwiftUI

@MainActor
final class SyncEngine: ObservableObject {

    enum Status: Equatable {
        case idle
        case syncing
        case synced(Date)
        case failed(String)

        var isRunning: Bool { self == .syncing }
    }

    @Published private(set) var status: Status = .idle
    @Published private(set) var pending: Int = 0

    private let client = APIClient.shared
    private var isRunning = false

    func syncIfNeeded(store: AppStore, auth: AuthStore) async {
        guard auth.state.isSignedIn else { return }
        let state = store.sync
        let stale = state.lastPullAt.map { Date().timeIntervalSince($0) > 300 } ?? true
        guard state.hasWork || stale else { return }
        await sync(store: store, auth: auth)
    }

    func sync(store: AppStore, auth: AuthStore) async {
        guard auth.state.isSignedIn, !isRunning else { return }
        isRunning = true
        status = .syncing
        defer { isRunning = false }

        do {
            try await push(store: store, auth: auth)
            try await pull(store: store, auth: auth)
            store.updateSync { $0.lastPushAt = Date() }
            pending = store.sync.pendingCount
            status = .synced(Date())
        } catch let error as APIError {
            pending = store.sync.pendingCount
            if error.isAuthFailure {
                await auth.forgetSession()
                status = .failed("Signed out. Sign in again to sync.")
            } else {
                status = .failed(error.localizedDescription)
            }
        } catch {
            pending = store.sync.pendingCount
            status = .failed("Sync did not finish. Your records are safe on the device.")
        }
    }

    // MARK: Push

    private func push(store: AppStore, auth: AuthStore) async throws {
        let state = store.sync

        if state.profileDirty {
            let ok = await auth.updateProfile(store.profile, settings: store.settings)
            if ok {
                store.updateSync { $0.profileDirty = false }
            }
        }

        guard state.hasWork else { return }

        var collections = SyncCollections()
        collections.spots = pick(store.data.spots, state.ids(.spots))
        collections.trips = pick(store.data.trips, state.ids(.trips))
        collections.catches = pick(store.data.catches, state.ids(.catches))
        collections.gear = pick(store.data.gear, state.ids(.gear))
        collections.kits = pick(store.data.kits, state.ids(.kits))
        collections.companions = pick(store.data.companions, state.ids(.companions))
        collections.regulations = pick(store.data.regulations, state.ids(.regulations))
        collections.sessions = pick(store.data.sessions, state.ids(.sessions))
        collections.waterTemps = pick(store.data.manualWaterTemps, state.ids(.waterTemps))

        let deletions = state.tombstones

        guard !collections.isEmpty || !deletions.isEmpty else { return }

        let request = SyncPushRequest(collections: collections, deletions: deletions)
        let response = try await client.post("/v1/sync/push", body: request, as: SyncPushResponse.self)

        let rejectedIDs = Set(response.rejected.compactMap { $0.id?.lowercased() })

        store.updateSync { state in
            for collection in SyncCollection.allCases {
                let sent = self.sentIDs(collections, collection)
                let accepted = sent.filter { !rejectedIDs.contains($0.uuidString.lowercased()) }
                state.clearDirty(collection, accepted)
            }
            state.tombstones.removeAll { deletion in
                deletions.contains(deletion) && !rejectedIDs.contains(deletion.id.uuidString.lowercased())
            }
        }

        if !response.rejected.isEmpty {
            let names = response.rejected.compactMap { $0.collection }.joined(separator: ", ")
            status = .failed("The server would not take some records (\(names)). They are still on the device.")
        }
    }

    private func pick<T: Identifiable>(_ items: [T], _ ids: Set<UUID>) -> [T]? where T.ID == UUID {
        guard !ids.isEmpty else { return nil }
        let picked = items.filter { ids.contains($0.id) }
        return picked.isEmpty ? nil : picked
    }

    private func sentIDs(_ collections: SyncCollections, _ collection: SyncCollection) -> [UUID] {
        switch collection {
        case .spots: return collections.spots?.map { $0.id } ?? []
        case .trips: return collections.trips?.map { $0.id } ?? []
        case .catches: return collections.catches?.map { $0.id } ?? []
        case .gear: return collections.gear?.map { $0.id } ?? []
        case .kits: return collections.kits?.map { $0.id } ?? []
        case .companions: return collections.companions?.map { $0.id } ?? []
        case .regulations: return collections.regulations?.map { $0.id } ?? []
        case .sessions: return collections.sessions?.map { $0.id } ?? []
        case .waterTemps: return collections.waterTemps?.map { $0.id } ?? []
        }
    }

    // MARK: Pull

    private func pull(store: AppStore, auth: AuthStore) async throws {
        let since = store.sync.lastPullAt
        let response = try await client.post("/v1/sync/pull",
                                             body: SyncPullRequest(since: since),
                                             as: SyncPullResponse.self)

        let dirty = store.sync

        merge(response.collections.spots, into: &store.data.spots, skipping: dirty.ids(.spots))
        merge(response.collections.trips, into: &store.data.trips, skipping: dirty.ids(.trips))
        merge(response.collections.catches, into: &store.data.catches, skipping: dirty.ids(.catches))
        merge(response.collections.gear, into: &store.data.gear, skipping: dirty.ids(.gear))
        merge(response.collections.kits, into: &store.data.kits, skipping: dirty.ids(.kits))
        merge(response.collections.companions, into: &store.data.companions, skipping: dirty.ids(.companions))
        merge(response.collections.regulations, into: &store.data.regulations, skipping: dirty.ids(.regulations))
        merge(response.collections.sessions, into: &store.data.sessions, skipping: dirty.ids(.sessions))
        merge(response.collections.waterTemps, into: &store.data.manualWaterTemps, skipping: dirty.ids(.waterTemps))

        if !dirty.profileDirty {
            var profile = response.user.toProfile()
            if profile.targetSpecies.isEmpty { profile.targetSpecies = store.profile.targetSpecies }
            store.data.profile = profile
            if let remote = response.user.settings {
                store.data.settings = remote.applied(to: store.data.settings)
            }
            if !store.profile.targetSpecies.isEmpty { store.data.profileDone = true }
        }

        store.data.accountID = response.user.id
        store.updateSync { $0.lastPullAt = response.serverTime }
    }

    private func merge<T: Identifiable & SyncTracked>(_ incoming: [T]?,
                                                      into local: inout [T],
                                                      skipping dirty: Set<UUID>) where T.ID == UUID {
        guard let incoming, !incoming.isEmpty else { return }

        for record in incoming {
            if dirty.contains(record.id) { continue }

            if record.deletedAt != nil {
                local.removeAll { $0.id == record.id }
                continue
            }
            if let index = local.firstIndex(where: { $0.id == record.id }) {
                local[index] = record
            } else {
                local.append(record)
            }
        }
    }
}

protocol SyncTracked {
    var updatedAt: Date? { get }
    var deletedAt: Date? { get }
}

extension Spot: SyncTracked {}
extension Trip: SyncTracked {}
extension CatchRecord: SyncTracked {}
extension GearItem: SyncTracked {}
extension Kit: SyncTracked {}
extension Companion: SyncTracked {}
extension Regulation: SyncTracked {}
extension FishingSession: SyncTracked {}
extension ManualWaterTemp: SyncTracked {}
