import Foundation
import SwiftUI

/// Owns the conditions cache and the calls out to the network, and hands finished
/// bite windows to the views.
///
/// Rules, kept in one place so they can be checked:
/// • a spot is looked up when you ask for it, or once a day, never on a timer;
/// • archive hours are kept for good, the forecast goes stale after six hours;
/// • the cache works with no network at all, and the app says how old it is.
@MainActor
final class ConditionsCoordinator: ObservableObject {

    enum Status: Equatable {
        case idle
        case loading
        case ready
        case failed(String)
    }

    @Published private(set) var status: [UUID: Status] = [:]
    @Published private(set) var series: [UUID: ConditionsSeries] = [:]
    /// Bumped whenever anything changes, so views can recompute windows.
    @Published private(set) var revision: Int = 0

    private var lastAttempt: [UUID: Date] = [:]
    private var inFlight: Set<UUID> = []

    // MARK: Cache

    func loadCached(spotID: UUID) {
        guard series[spotID] == nil else { return }
        if let cached: ConditionsSeries = Persistence.shared.readCache(ConditionsSeries.self,
                                                                      named: "spot-\(spotID.uuidString)") {
            series[spotID] = cached
            status[spotID] = .ready
            revision += 1
        }
    }

    func cached(for spotID: UUID) -> ConditionsSeries? {
        series[spotID]
    }

    func status(for spotID: UUID) -> Status {
        status[spotID] ?? .idle
    }

    // MARK: Fetching

    /// Called when a screen opens. Fetches only if there is nothing cached or the
    /// forecast has gone stale, and never twice in the same fifteen minutes.
    func ensureFresh(spot: Spot, allowNetwork: Bool, force: Bool = false) async {
        loadCached(spotID: spot.id)

        guard allowNetwork else {
            if series[spot.id] == nil {
                status[spot.id] = .failed(ConditionsError.networkOff.localizedDescription)
            }
            return
        }
        guard spot.latitude != 0 || spot.longitude != 0 else {
            status[spot.id] = .failed(ConditionsError.noCoordinates.localizedDescription)
            return
        }
        guard !inFlight.contains(spot.id) else { return }

        if !force {
            if let existing = series[spot.id], !existing.isStale { return }
            if let attempt = lastAttempt[spot.id], Date().timeIntervalSince(attempt) < 900 { return }
        }

        inFlight.insert(spot.id)
        lastAttempt[spot.id] = Date()
        if series[spot.id] == nil { status[spot.id] = .loading }

        do {
            let fetched = try await WeatherService.shared.fetch(
                spotID: spot.id,
                latitude: spot.latitude,
                longitude: spot.longitude,
                includeMarine: spot.waterType.usesTide
            )
            let merged = series[spot.id]?.merging(fetched) ?? fetched
            series[spot.id] = merged
            status[spot.id] = .ready
            Persistence.shared.writeCache(merged, named: "spot-\(spot.id.uuidString)")
            revision += 1
        } catch {
            let message = (error as? ConditionsError)?.localizedDescription
                ?? ConditionsError.offline.localizedDescription
            status[spot.id] = .failed(message)
            revision += 1
        }

        inFlight.remove(spot.id)
    }

    func refresh(spot: Spot, allowNetwork: Bool) async {
        await ensureFresh(spot: spot, allowNetwork: allowNetwork, force: true)
    }

    func clearCache() {
        series.removeAll()
        status.removeAll()
        lastAttempt.removeAll()
        Persistence.shared.clearConditionsCache()
        revision += 1
    }

    // MARK: Windows

    func window(for spot: Spot, day: Date, store: AppStore) -> BiteWindowResult {
        let personal = PersonalModel.build(spotID: spot.id, store: store)
        let manual = store.manualWaterTemp(spotID: spot.id, near: day)
        return BiteWindowEngine.compute(spot: spot,
                                        day: day,
                                        series: series[spot.id],
                                        settings: store.settings,
                                        personal: personal,
                                        manualWaterTemp: manual)
    }

    /// A snapshot of right now, stored with catches and session events.
    func snapshot(for spot: Spot, at moment: Date = Date(), store: AppStore) -> ConditionsSnapshot {
        let hour = series[spot.id]?.hour(at: moment)
        let astro = Astro.day(for: moment, latitude: spot.latitude, longitude: spot.longitude)
        let tideEvents = TideModel.events(for: spot, around: moment)
        let manual = store.manualWaterTemp(spotID: spot.id, near: moment)

        var snapshot = ConditionsSnapshot(capturedAt: moment, source: hour == nil ? "device" : "network")
        snapshot.pressureHpa = hour?.pressureHpa
        snapshot.pressureChange3h = series[spot.id]?.pressureChange(at: moment, overHours: 3)
        snapshot.pressureChange9h = series[spot.id]?.pressureChange(at: moment, overHours: 9)
        snapshot.windSpeedMs = hour?.windSpeedMs
        snapshot.windDirectionDeg = hour?.windDirectionDeg
        snapshot.airTempC = hour?.airTempC
        snapshot.waterTempC = BiteWindowEngine.waterTemperature(at: moment,
                                                                series: series[spot.id],
                                                                manual: manual)
        snapshot.cloudPercent = hour?.cloudPercent
        snapshot.precipitationMm = hour?.precipitationMm
        snapshot.moonPhase = astro.phase.phase
        snapshot.moonIllumination = astro.phase.illumination
        if let tideEvents {
            snapshot.tideStage = TideModel.stage(at: moment, events: tideEvents)
        }
        if let sunrise = astro.sunrise {
            snapshot.minutesFromSunrise = Int(moment.timeIntervalSince(sunrise) / 60)
        }
        if let sunset = astro.sunset {
            snapshot.minutesFromSunset = Int(moment.timeIntervalSince(sunset) / 60)
        }
        if manual != nil { snapshot.source = "measured" }
        return snapshot
    }
}
