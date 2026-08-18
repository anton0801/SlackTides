import Foundation
import SwiftUI
import Combine

@MainActor
final class AppStore: ObservableObject {
    @Published var data: AppData {
        didSet { scheduleSave() }
    }

    @Published var wantsFirstSpotEditor = false

    private var saveWork: DispatchWorkItem?

    var sync: SyncState {
        get { data.sync ?? SyncState() }
        set { data.sync = newValue }
    }

    func markDirty(_ collection: SyncCollection, _ id: UUID) {
        var state = sync
        state.markDirty(collection, id)
        data.sync = state
    }

    func markDeleted(_ collection: SyncCollection, _ id: UUID) {
        var state = sync
        state.markDeleted(collection, id)
        data.sync = state
    }

    func updateSync(_ transform: (inout SyncState) -> Void) {
        var state = sync
        transform(&state)
        data.sync = state
    }

    init(data: AppData? = nil) {
        self.data = data ?? Persistence.shared.load()
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let snapshot = data
        let work = DispatchWorkItem { Persistence.shared.save(snapshot) }
        saveWork = work
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func saveNow() {
        saveWork?.cancel()
        Persistence.shared.save(data)
    }

    var profile: Profile { data.profile }
    var settings: AppSettings { data.settings }

    var needsOnboarding: Bool { !data.onboardingDone }
    var needsProfile: Bool { !data.profileDone }

    func completeOnboarding() { data.onboardingDone = true }

    func saveProfile(_ profile: Profile) {
        data.profile = profile
        data.profileDone = true
        updateSync { $0.profileDirty = true }
        if data.settings.defaultWaterType != profile.waterType {
            data.settings.defaultWaterType = profile.waterType
        }
    }

    func updateSettings(_ transform: (inout AppSettings) -> Void) {
        var copy = data.settings
        transform(&copy)
        data.settings = copy
        updateSync { $0.profileDirty = true }
    }
    
    var activeSpots: [Spot] { data.spots.filter { !$0.archived } }
    var archivedSpots: [Spot] { data.spots.filter { $0.archived } }

    func spot(_ id: UUID?) -> Spot? {
        guard let id else { return nil }
        return data.spots.first { $0.id == id }
    }

    func upsert(spot: Spot) {
        if let index = data.spots.firstIndex(where: { $0.id == spot.id }) {
            data.spots[index] = spot
        } else {
            data.spots.append(spot)
        }
        markDirty(.spots, spot.id)
    }

    func setArchived(_ archived: Bool, spotID: UUID) {
        guard let index = data.spots.firstIndex(where: { $0.id == spotID }) else { return }
        data.spots[index].archived = archived
        markDirty(.spots, spotID)
    }

    func deleteSpot(_ spotID: UUID) {
        for record in data.catches where record.spotID == spotID {
            record.photoID.map { Persistence.shared.deletePhoto($0) }
            markDeleted(.catches, record.id)
        }
        data.catches.removeAll { $0.spotID == spotID }

        for session in data.sessions where session.spotID == spotID {
            markDeleted(.sessions, session.id)
        }
        data.sessions.removeAll { $0.spotID == spotID }

        for index in data.trips.indices where data.trips[index].spotIDs.contains(spotID) {
            data.trips[index].spotIDs.removeAll { $0 == spotID }
            markDirty(.trips, data.trips[index].id)
        }
        for trip in data.trips where trip.spotIDs.isEmpty && trip.status != .completed {
            markDeleted(.trips, trip.id)
        }
        data.trips.removeAll { $0.spotIDs.isEmpty && $0.status != .completed }

        for reading in data.manualWaterTemps where reading.spotID == spotID {
            markDeleted(.waterTemps, reading.id)
        }
        data.manualWaterTemps.removeAll { $0.spotID == spotID }

        for index in data.regulations.indices where data.regulations[index].spotIDs.contains(spotID) {
            data.regulations[index].spotIDs.remove(spotID)
            markDirty(.regulations, data.regulations[index].id)
        }

        if let spot = spot(spotID) {
            spot.photoIDs.forEach { Persistence.shared.deletePhoto($0) }
        }
        data.spots.removeAll { $0.id == spotID }
        markDeleted(.spots, spotID)
    }
    
    func catches(atSpot spotID: UUID) -> [CatchRecord] {
        data.catches.filter { $0.spotID == spotID }.sorted { $0.time > $1.time }
    }

    func catches(forTrip tripID: UUID) -> [CatchRecord] {
        data.catches.filter { $0.tripID == tripID }.sorted { $0.time > $1.time }
    }

    func catches(forSession sessionID: UUID) -> [CatchRecord] {
        data.catches.filter { $0.sessionID == sessionID }.sorted { $0.time > $1.time }
    }

    var recentCatches: [CatchRecord] {
        data.catches.sorted { $0.time > $1.time }
    }

    func upsert(catch record: CatchRecord) {
        if let index = data.catches.firstIndex(where: { $0.id == record.id }) {
            data.catches[index] = record
        } else {
            data.catches.append(record)
        }
        markDirty(.catches, record.id)
    }

    func deleteCatch(_ id: UUID) {
        if let record = data.catches.first(where: { $0.id == id }), let photo = record.photoID {
            Persistence.shared.deletePhoto(photo)
        }
        data.catches.removeAll { $0.id == id }
        for sessionIndex in data.sessions.indices where
            data.sessions[sessionIndex].events.contains(where: { $0.catchID == id }) {
            data.sessions[sessionIndex].events.removeAll { $0.catchID == id }
            markDirty(.sessions, data.sessions[sessionIndex].id)
        }
        markDeleted(.catches, id)
    }

    func trip(_ id: UUID?) -> Trip? {
        guard let id else { return nil }
        return data.trips.first { $0.id == id }
    }

    var plannedTrips: [Trip] {
        data.trips.filter { $0.status != .completed }.sorted { $0.date < $1.date }
    }

    var completedTrips: [Trip] {
        data.trips.filter { $0.status == .completed }.sorted { $0.date > $1.date }
    }

    var nextTrip: Trip? {
        let now = Calendar.current.startOfDay(for: Date())
        return data.trips
            .filter { $0.status != .completed && $0.date >= now }
            .sorted { $0.date < $1.date }
            .first
    }

    func trips(atSpot spotID: UUID) -> [Trip] {
        data.trips.filter { $0.spotIDs.contains(spotID) }.sorted { $0.date > $1.date }
    }

    func upsert(trip: Trip) {
        if let index = data.trips.firstIndex(where: { $0.id == trip.id }) {
            data.trips[index] = trip
        } else {
            data.trips.append(trip)
        }
        markDirty(.trips, trip.id)
    }

    func deleteTrip(_ id: UUID) {
        data.trips.removeAll { $0.id == id }
        for index in data.catches.indices where data.catches[index].tripID == id {
            data.catches[index].tripID = nil
            markDirty(.catches, data.catches[index].id)
        }
        for session in data.sessions where session.tripID == id && session.isRunning {
            markDeleted(.sessions, session.id)
        }
        data.sessions.removeAll { $0.tripID == id && $0.isRunning }
        markDeleted(.trips, id)
    }
    
    func gear(in category: GearCategory) -> [GearItem] {
        data.gear.filter { $0.category == category }.sorted { $0.name < $1.name }
    }

    func gearItem(_ id: UUID) -> GearItem? {
        data.gear.first { $0.id == id }
    }

    func upsert(gear item: GearItem) {
        if let index = data.gear.firstIndex(where: { $0.id == item.id }) {
            data.gear[index] = item
        } else {
            data.gear.append(item)
        }
        markDirty(.gear, item.id)
    }

    func deleteGear(_ id: UUID) {
        data.gear.removeAll { $0.id == id }
        for index in data.kits.indices where data.kits[index].itemIDs.contains(id) {
            data.kits[index].itemIDs.remove(id)
            markDirty(.kits, data.kits[index].id)
        }
        for index in data.trips.indices where data.trips[index].gearItemIDs.contains(id) {
            data.trips[index].gearItemIDs.remove(id)
            markDirty(.trips, data.trips[index].id)
        }
        markDeleted(.gear, id)
    }

    func upsert(kit: Kit) {
        if let index = data.kits.firstIndex(where: { $0.id == kit.id }) {
            data.kits[index] = kit
        } else {
            data.kits.append(kit)
        }
        markDirty(.kits, kit.id)
    }

    func deleteKit(_ id: UUID) {
        data.kits.removeAll { $0.id == id }
        for index in data.trips.indices where data.trips[index].kitIDs.contains(id) {
            data.trips[index].kitIDs.remove(id)
            markDirty(.trips, data.trips[index].id)
        }
        markDeleted(.kits, id)
    }

    var consumablesNeedingRefill: [GearItem] {
        data.gear.filter { $0.needsRefill }
    }

    // MARK: Companions

    func companion(_ id: UUID?) -> Companion? {
        guard let id else { return nil }
        return data.companions.first { $0.id == id }
    }

    func upsert(companion: Companion) {
        if let index = data.companions.firstIndex(where: { $0.id == companion.id }) {
            data.companions[index] = companion
        } else {
            data.companions.append(companion)
        }
        markDirty(.companions, companion.id)
    }

    func deleteCompanion(_ id: UUID) {
        data.companions.removeAll { $0.id == id }
        for index in data.trips.indices
        where data.trips[index].companionIDs.contains(id) || data.trips[index].driverID == id {
            data.trips[index].companionIDs.removeAll { $0 == id }
            if data.trips[index].driverID == id { data.trips[index].driverID = nil }
            markDirty(.trips, data.trips[index].id)
        }
        markDeleted(.companions, id)
    }

    // MARK: Regulations

    func upsert(regulation: Regulation) {
        if let index = data.regulations.firstIndex(where: { $0.id == regulation.id }) {
            data.regulations[index] = regulation
        } else {
            data.regulations.append(regulation)
        }
        markDirty(.regulations, regulation.id)
    }

    func deleteRegulation(_ id: UUID) {
        data.regulations.removeAll { $0.id == id }
        markDeleted(.regulations, id)
    }

    func regulations(forSpot spotID: UUID) -> [Regulation] {
        data.regulations.filter { $0.spotIDs.contains(spotID) }
    }

    // MARK: Sessions

    var activeSession: FishingSession? {
        data.sessions.first { $0.isRunning }
    }

    func session(_ id: UUID?) -> FishingSession? {
        guard let id else { return nil }
        return data.sessions.first { $0.id == id }
    }

    func sessions(atSpot spotID: UUID) -> [FishingSession] {
        data.sessions.filter { $0.spotID == spotID }.sorted { $0.startedAt > $1.startedAt }
    }

    func sessions(forTrip tripID: UUID) -> [FishingSession] {
        data.sessions.filter { $0.tripID == tripID }
    }

    @discardableResult
    func startSession(spotID: UUID, tripID: UUID?, windowEndsAt: Date?,
                      predictedWindow: String?, predictedPeakHour: Int?) -> FishingSession {
        let session = FishingSession(spotID: spotID, tripID: tripID, startedAt: Date(),
                                     windowEndsAt: windowEndsAt,
                                     predictedWindowText: predictedWindow,
                                     predictedPeakHour: predictedPeakHour)
        data.sessions.append(session)
        if let tripID, let index = data.trips.firstIndex(where: { $0.id == tripID }) {
            data.trips[index].status = .active
        }
        return session
    }

    func addEvent(_ event: SessionEvent, to sessionID: UUID) {
        guard let index = data.sessions.firstIndex(where: { $0.id == sessionID }) else { return }
        data.sessions[index].events.append(event)
        markDirty(.sessions, sessionID)
    }

    func removeEvent(_ eventID: UUID, from sessionID: UUID) {
        guard let index = data.sessions.firstIndex(where: { $0.id == sessionID }) else { return }
        data.sessions[index].events.removeAll { $0.id == eventID }
        markDirty(.sessions, sessionID)
    }

    func endSession(_ sessionID: UUID) {
        guard let index = data.sessions.firstIndex(where: { $0.id == sessionID }) else { return }
        data.sessions[index].endedAt = Date()
        markDirty(.sessions, sessionID)
    }

    func updateSession(_ session: FishingSession) {
        guard let index = data.sessions.firstIndex(where: { $0.id == session.id }) else { return }
        data.sessions[index] = session
        markDirty(.sessions, session.id)
    }

    // MARK: Manual water temperature

    func manualWaterTemp(spotID: UUID, near date: Date = Date(), withinHours: Double = 36) -> ManualWaterTemp? {
        data.manualWaterTemps
            .filter { $0.spotID == spotID }
            .filter { abs($0.takenAt.timeIntervalSince(date)) <= withinHours * 3600 }
            .min { abs($0.takenAt.timeIntervalSince(date)) < abs($1.takenAt.timeIntervalSince(date)) }
    }

    func addManualWaterTemp(spotID: UUID, celsius: Double, takenAt: Date = Date()) {
        let reading = ManualWaterTemp(spotID: spotID, celsius: celsius, takenAt: takenAt)
        data.manualWaterTemps.append(reading)
        markDirty(.waterTemps, reading.id)
    }

    func deleteManualWaterTemp(_ id: UUID) {
        data.manualWaterTemps.removeAll { $0.id == id }
        markDeleted(.waterTemps, id)
    }

    // MARK: Derived numbers

    /// Hours actually spent on the water at a spot. Live sessions first, planned
    /// windows only as a fallback for trips closed without a session.
    func hoursOnWater(atSpot spotID: UUID) -> Double {
        var total: Double = 0
        for session in data.sessions where session.spotID == spotID {
            if let end = session.endedAt {
                total += end.timeIntervalSince(session.startedAt) / 3600
            }
        }
        for trip in data.trips where trip.status == .completed && trip.spotIDs.contains(spotID) {
            let hasSession = data.sessions.contains { $0.tripID == trip.id && $0.spotID == spotID }
            if !hasSession {
                if let recap = trip.recap, recap.hoursOnWater > 0 {
                    total += recap.hoursOnWater
                } else {
                    total += max(0, trip.expectedEnd.timeIntervalSince(trip.startTime) / 3600)
                }
            }
        }
        return total
    }

    /// How many separate outings this spot has behind it — the number the app quotes
    /// when it says the window is weighted by the user's own trips.
    func visitCount(atSpot spotID: UUID) -> Int {
        let sessionCount = data.sessions.filter { $0.spotID == spotID && !$0.isRunning }.count
        let tripsWithoutSession = data.trips.filter { trip in
            guard trip.status == .completed, trip.spotIDs.contains(spotID) else { return false }
            return !data.sessions.contains { session in
                session.tripID == trip.id && session.spotID == spotID
            }
        }.count
        return sessionCount + tripsWithoutSession
    }

    func lastVisit(atSpot spotID: UUID) -> Date? {
        let sessionDates = data.sessions.filter { $0.spotID == spotID }.map { $0.startedAt }
        let tripDates = data.trips.filter { $0.status == .completed && $0.spotIDs.contains(spotID) }.map { $0.date }
        let catchDates = data.catches.filter { $0.spotID == spotID }.map { $0.time }
        return (sessionDates + tripDates + catchDates).max()
    }

    /// The number in the teal circle: this spot's standing on the user's own results.
    /// Nil until there is at least one finished outing — the app does not invent a score.
    func spotRating(_ spotID: UUID) -> Int? {
        let visits = visitCount(atSpot: spotID)
        guard visits > 0 else { return nil }
        let fish = catches(atSpot: spotID).count
        let hours = max(1.0, hoursOnWater(atSpot: spotID))
        let perHour = Double(fish) / hours

        let blankFree = Double(visitsWithFish(spotID)) / Double(visits)
        let rateScore = min(1.0, perHour / 1.5)
        let raw = 0.55 * rateScore + 0.45 * blankFree
        return max(1, min(99, Int((raw * 99).rounded())))
    }

    func visitsWithFish(_ spotID: UUID) -> Int {
        var count = 0
        for session in data.sessions where session.spotID == spotID && !session.isRunning {
            if data.catches.contains(where: { $0.sessionID == session.id }) { count += 1 }
        }
        for trip in data.trips where trip.status == .completed && trip.spotIDs.contains(spotID) {
            let hasSession = data.sessions.contains { session in
                session.tripID == trip.id && session.spotID == spotID
            }
            if !hasSession, data.catches.contains(where: { $0.tripID == trip.id }) { count += 1 }
        }
        return count
    }

    var spotsNeverFished: [Spot] {
        activeSpots.filter { visitCount(atSpot: $0.id) == 0 && catches(atSpot: $0.id).isEmpty }
    }

    var totalCompletedSessions: Int {
        data.sessions.filter { !$0.isRunning }.count + data.trips.filter { $0.status == .completed }.count
    }

    // MARK: Wiping

    /// Clearing history is a real deletion the user asked for, so it is tombstoned
    /// and travels to the account's other devices.
    func clearHistory() {
        for record in data.catches {
            record.photoID.map { Persistence.shared.deletePhoto($0) }
            markDeleted(.catches, record.id)
        }
        data.catches.removeAll()
        for session in data.sessions {
            markDeleted(.sessions, session.id)
        }
        data.sessions.removeAll()
        for trip in data.trips where trip.status == .completed {
            markDeleted(.trips, trip.id)
        }
        data.trips.removeAll { $0.status == .completed }
        saveNow()
    }

    /// Wipes what is on this device only — used by "delete all app data" and by
    /// signing out. It deliberately leaves no tombstones: signing out must not
    /// delete the account's records on the server.
    func wipeLocalOnly(keepOnboarding: Bool) {
        saveWork?.cancel()
        for record in data.catches {
            record.photoID.map { Persistence.shared.deletePhoto($0) }
        }
        for spot in data.spots {
            spot.photoIDs.forEach { Persistence.shared.deletePhoto($0) }
        }
        var fresh = AppData()
        fresh.onboardingDone = keepOnboarding ? data.onboardingDone : false
        data = fresh
        saveNow()
    }

    func deleteAllData() {
        saveWork?.cancel()
        Persistence.shared.deleteEverything()
        data = AppData()
        saveNow()
    }
}
