import Foundation

struct HourConditions: Codable, Hashable {
    var time: Date
    var pressureHpa: Double?
    var airTempC: Double?
    var windSpeedMs: Double?
    var windDirectionDeg: Double?
    var cloudPercent: Double?
    var precipitationMm: Double?
    var waterTempC: Double?
}

/// Everything the network gave us for one spot: two days of pressure behind, three days
/// of forecast ahead. Archive hours are kept for good; forecast hours go stale after six.
struct ConditionsSeries: Codable, Hashable {
    var spotID: UUID
    var fetchedAt: Date
    var hours: [HourConditions]
    var hasWaterTemp: Bool = false
    var hasTideSource: Bool = false

    static let forecastTTL: TimeInterval = 6 * 3600

    var isStale: Bool { Date().timeIntervalSince(fetchedAt) > ConditionsSeries.forecastTTL }

    var ageText: String {
        let minutes = Int(Date().timeIntervalSince(fetchedAt) / 60)
        if minutes < 1 { return "just now" }
        if minutes < 60 { return "\(minutes) min ago" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours) h ago" }
        return "\(hours / 24) d ago"
    }

    func hour(at date: Date) -> HourConditions? {
        guard !hours.isEmpty else { return nil }
        return hours.min { abs($0.time.timeIntervalSince(date)) < abs($1.time.timeIntervalSince(date)) }
            .flatMap { abs($0.time.timeIntervalSince(date)) <= 3600 ? $0 : nil }
    }

    func hours(onDay date: Date, calendar: Calendar = .current) -> [HourConditions] {
        let start = calendar.startOfDay(for: date)
        let end = start.addingTimeInterval(86400)
        return hours.filter { $0.time >= start && $0.time < end }.sorted { $0.time < $1.time }
    }

    func pressure(at date: Date) -> Double? {
        hour(at: date)?.pressureHpa
    }

    /// Change in hPa over the trailing window. Negative means the barometer is dropping.
    func pressureChange(at date: Date, overHours: Double) -> Double? {
        guard let now = pressure(at: date),
              let then = pressure(at: date.addingTimeInterval(-overHours * 3600)) else { return nil }
        return now - then
    }

    func waterTemp(at date: Date) -> Double? {
        hour(at: date)?.waterTempC
    }

    var coveredRange: ClosedRange<Date>? {
        guard let first = hours.map({ $0.time }).min(),
              let last = hours.map({ $0.time }).max() else { return nil }
        return first...last
    }

    func covers(_ date: Date) -> Bool {
        guard let range = coveredRange else { return false }
        return range.contains(date)
    }

    /// New data wins for hours it has; older archive hours are kept.
    func merging(_ newer: ConditionsSeries) -> ConditionsSeries {
        var byHour: [Date: HourConditions] = [:]
        for hour in hours { byHour[hour.time] = hour }
        for hour in newer.hours {
            if var existing = byHour[hour.time] {
                existing.pressureHpa = hour.pressureHpa ?? existing.pressureHpa
                existing.airTempC = hour.airTempC ?? existing.airTempC
                existing.windSpeedMs = hour.windSpeedMs ?? existing.windSpeedMs
                existing.windDirectionDeg = hour.windDirectionDeg ?? existing.windDirectionDeg
                existing.cloudPercent = hour.cloudPercent ?? existing.cloudPercent
                existing.precipitationMm = hour.precipitationMm ?? existing.precipitationMm
                existing.waterTempC = hour.waterTempC ?? existing.waterTempC
                byHour[hour.time] = existing
            } else {
                byHour[hour.time] = hour
            }
        }
        // Keep a year of archive at most — the point is the pressure trace, not a weather museum.
        let cutoff = Date().addingTimeInterval(-365 * 86400)
        let merged = byHour.values.filter { $0.time > cutoff }.sorted { $0.time < $1.time }
        return ConditionsSeries(spotID: newer.spotID,
                                fetchedAt: newer.fetchedAt,
                                hours: merged,
                                hasWaterTemp: hasWaterTemp || newer.hasWaterTemp,
                                hasTideSource: hasTideSource || newer.hasTideSource)
    }
}

enum ConditionsError: Error, LocalizedError, Equatable {
    case offline
    case networkOff
    case server(Int)
    case malformed
    case noCoordinates

    var errorDescription: String? {
        switch self {
        case .offline:
            return "Offline. Sun and moon are worked out here on the device. Pressure and water temperature are from the last update."
        case .networkOff:
            return "External data is switched off in Settings. Sun, moon and tide still work; pressure and water temperature do not."
        case .server(let code):
            return "The weather source answered with an error (\(code)). Nothing was changed."
        case .malformed:
            return "The weather source sent something this app could not read."
        case .noCoordinates:
            return "This spot has no position on the map, so there is nothing to look up."
        }
    }
}
