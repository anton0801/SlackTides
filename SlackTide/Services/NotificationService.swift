import Foundation
import UserNotifications

/// Local notifications only. Nothing is registered with a server and no token is created.
@MainActor
final class NotificationService: ObservableObject {
    static let shared = NotificationService()

    @Published private(set) var authorization: UNAuthorizationStatus = .notDetermined
    @Published private(set) var scheduledCount: Int = 0

    private let centre = UNUserNotificationCenter.current()

    func refreshStatus() async {
        let settings = await centre.notificationSettings()
        authorization = settings.authorizationStatus
        scheduledCount = await centre.pendingNotificationRequests().count
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        do {
            let granted = try await centre.requestAuthorization(options: [.alert, .sound, .badge])
            await refreshStatus()
            return granted
        } catch {
            await refreshStatus()
            return false
        }
    }

    func cancelAll() async {
        centre.removeAllPendingNotificationRequests()
        await refreshStatus()
    }

    private func schedule(id: String, title: String, body: String, at date: Date) async {
        guard date > Date() else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        try? await centre.add(request)
    }

    /// Rebuilt from scratch every time something changes, so nothing stale ever fires.
    func rebuild(store: AppStore, coordinator: ConditionsCoordinator) async {
        await refreshStatus()
        guard authorization == .authorized || authorization == .provisional else { return }
        centre.removeAllPendingNotificationRequests()

        let settings = store.settings

        for trip in store.plannedTrips.prefix(10) {
            guard let spot = store.spot(trip.spotIDs.first) else { continue }

            if settings.notifyTimeToLeave, let leave = trip.logistics.leaveAt {
                await schedule(
                    id: "leave-\(trip.id.uuidString)",
                    title: "Time to Leave",
                    body: "\(trip.name) — leaving now gets you to \(spot.name) before the window opens.",
                    at: leave.addingTimeInterval(-10 * 60)
                )
            }

            if settings.notifyWindowTomorrow {
                let eveningBefore = Calendar.current.date(
                    bySettingHour: 20, minute: 0, second: 0,
                    of: Calendar.current.date(byAdding: .day, value: -1, to: trip.date) ?? trip.date
                )
                let window = coordinator.window(for: spot, day: trip.date, store: store)
                if let eveningBefore {
                    await schedule(
                        id: "window-\(trip.id.uuidString)",
                        title: "Window Opens Tomorrow Morning",
                        body: "\(spot.name): \(window.headline) \(window.verdict)",
                        at: eveningBefore
                    )
                }
            }
        }

        if settings.notifyLogSession {
            for trip in store.completedTrips.prefix(5) where trip.recap == nil {
                let prompt = Calendar.current.date(byAdding: .hour, value: 20, to: trip.date)
                if let prompt {
                    await schedule(
                        id: "recap-\(trip.id.uuidString)",
                        title: "Log Your Session",
                        body: "\(trip.name) has no recap yet. What happened is what teaches the app about that spot.",
                        at: prompt
                    )
                }
            }
        }

        if settings.notifyLicence {
            for rule in store.data.regulations {
                if let until = rule.validUntil,
                   let warn = Calendar.current.date(byAdding: .day, value: -14, to: until) {
                    await schedule(
                        id: "licence-\(rule.id.uuidString)",
                        title: "Licence Expiring",
                        body: "\(rule.water): the licence you recorded runs out on \(Fmt.dayMonth(until)).",
                        at: warn
                    )
                }
                if let closing = rule.closedSeasonStart,
                   let warn = Calendar.current.date(byAdding: .day, value: -7, to: closing) {
                    await schedule(
                        id: "season-\(rule.id.uuidString)",
                        title: "Season Closing",
                        body: "\(rule.water): you recorded the closed season as starting \(Fmt.dayMonth(closing)).",
                        at: warn
                    )
                }
            }
        }

        await refreshStatus()
    }

    /// The one notification with no schedule behind it: the barometer started to move
    /// the right way at a spot you fish. Checked when conditions are refreshed.
    func notePressureFalling(spot: Spot, change: Double, store: AppStore) async {
        guard store.settings.notifyPressureFalling else { return }
        await refreshStatus()
        guard authorization == .authorized || authorization == .provisional else { return }
        guard change <= -1.5 else { return }

        let content = UNMutableNotificationContent()
        content.title = "Pressure Started Falling"
        content.body = "\(spot.name): \(Fmt.signed(change)) hPa over the last nine hours. That is the direction that matters."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "pressure-\(spot.id.uuidString)-\(Int(Date().timeIntervalSince1970 / 3600))",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        )
        try? await centre.add(request)
    }
}
