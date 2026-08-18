import Foundation

struct TideEvent: Identifiable, Hashable {
    var id: Date { time }
    let time: Date
    let isHigh: Bool

    var title: String { isHigh ? "High" : "Low" }
}

/// Tide times from the moon and the spot's lunitidal interval — the delay between the
/// moon crossing the meridian and high water at that particular piece of coast.
///
/// This is the classic method and it is computed on the device. It is not an official
/// tide table and the app never claims it is: every screen that shows these times says
/// where they came from and how they were worked out.
enum TideModel {
    /// Half a lunar day. Low water sits between two highs.
    static let halfLunarDay: TimeInterval = 6 * 3600 + 12.5 * 60

    static func events(for spot: Spot, around date: Date,
                       calendar: Calendar = .current) -> [TideEvent]? {
        guard spot.waterType.usesTide, let interval = spot.lunitidalIntervalMinutes else { return nil }
        let passes = Astro.moonMeridianPasses(around: date, longitude: spot.longitude,
                                              daysEitherSide: 2, calendar: calendar)
        guard !passes.isEmpty else { return nil }

        var events: [TideEvent] = []
        for pass in passes {
            let high = pass.time.addingTimeInterval(Double(interval) * 60)
            events.append(TideEvent(time: high, isHigh: true))
            events.append(TideEvent(time: high.addingTimeInterval(halfLunarDay), isHigh: false))
        }
        return events.sorted { $0.time < $1.time }
    }

    static func events(onDay date: Date, for spot: Spot,
                       calendar: Calendar = .current) -> [TideEvent]? {
        guard let all = events(for: spot, around: date, calendar: calendar) else { return nil }
        let start = calendar.startOfDay(for: date)
        let end = start.addingTimeInterval(86400)
        return all.filter { $0.time >= start && $0.time < end }
    }

    static func stage(at moment: Date, events: [TideEvent]) -> TideStage {
        guard !events.isEmpty else { return .unknown }
        guard let previous = events.last(where: { $0.time <= moment }),
              let next = events.first(where: { $0.time > moment }) else { return .unknown }

        let slackWindow: TimeInterval = 40 * 60
        if moment.timeIntervalSince(previous.time) < slackWindow {
            return previous.isHigh ? .highSlack : .lowSlack
        }
        if next.time.timeIntervalSince(moment) < slackWindow {
            return next.isHigh ? .highSlack : .lowSlack
        }
        return next.isHigh ? .rising : .falling
    }

    /// How hard the water is moving, 0 at slack and 1 at mid-tide.
    static func flowStrength(at moment: Date, events: [TideEvent]) -> Double? {
        guard let previous = events.last(where: { $0.time <= moment }),
              let next = events.first(where: { $0.time > moment }) else { return nil }
        let span = next.time.timeIntervalSince(previous.time)
        guard span > 0 else { return nil }
        let position = moment.timeIntervalSince(previous.time) / span
        return sin(position * .pi)
    }

    static func next(after moment: Date, events: [TideEvent]) -> TideEvent? {
        events.first { $0.time > moment }
    }

    static func describe(at moment: Date, events: [TideEvent]) -> String {
        let stage = stage(at: moment, events: events)
        guard let next = next(after: moment, events: events) else { return stage.title }
        return "\(stage.title), \(next.title.lowercased()) water at \(Fmt.clock(next.time))"
    }
}
