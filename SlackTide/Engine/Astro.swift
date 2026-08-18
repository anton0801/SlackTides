import Foundation

/// Sun and moon are computed here, on the device, from coordinates and a date.
/// No request ever goes out for them.
enum Astro {
    private static let rad = Double.pi / 180
    private static let obliquity = 23.4397 * (Double.pi / 180)

    // MARK: Time

    static func julianDay(_ date: Date) -> Double {
        date.timeIntervalSince1970 / 86400.0 + 2440587.5
    }

    static func daysSinceJ2000(_ date: Date) -> Double {
        julianDay(date) - 2451545.0
    }

    private static func rightAscension(_ lambda: Double, _ beta: Double) -> Double {
        atan2(sin(lambda) * cos(obliquity) - tan(beta) * sin(obliquity), cos(lambda))
    }

    private static func declination(_ lambda: Double, _ beta: Double) -> Double {
        asin(sin(beta) * cos(obliquity) + cos(beta) * sin(obliquity) * sin(lambda))
    }

    private static func siderealTime(_ d: Double, _ westLongitude: Double) -> Double {
        rad * (280.16 + 360.9856235 * d) - westLongitude
    }

    private static func altitude(hourAngle H: Double, latitude phi: Double, declination dec: Double) -> Double {
        asin(sin(phi) * sin(dec) + cos(phi) * cos(dec) * cos(H))
    }

    // MARK: Bodies

    struct Equatorial {
        var rightAscension: Double
        var declination: Double
        var distanceKm: Double
        var eclipticLongitude: Double
    }

    static func sun(_ date: Date) -> Equatorial {
        let d = daysSinceJ2000(date)
        let meanAnomaly = rad * (357.5291 + 0.98560028 * d)
        let centre = rad * (1.9148 * sin(meanAnomaly)
                            + 0.0200 * sin(2 * meanAnomaly)
                            + 0.0003 * sin(3 * meanAnomaly))
        let perihelion = rad * 102.9372
        let lambda = meanAnomaly + centre + perihelion + .pi
        return Equatorial(rightAscension: rightAscension(lambda, 0),
                          declination: declination(lambda, 0),
                          distanceKm: 149_598_000,
                          eclipticLongitude: lambda)
    }

    static func moon(_ date: Date) -> Equatorial {
        let d = daysSinceJ2000(date)
        let eclipticLongitude = rad * (218.316 + 13.176396 * d)
        let meanAnomaly = rad * (134.963 + 13.064993 * d)
        let meanDistance = rad * (93.272 + 13.229350 * d)

        let lambda = eclipticLongitude + rad * 6.289 * sin(meanAnomaly)
        let beta = rad * 5.128 * sin(meanDistance)
        let distance = 385_001 - 20_905 * cos(meanAnomaly)

        return Equatorial(rightAscension: rightAscension(lambda, beta),
                          declination: declination(lambda, beta),
                          distanceKm: distance,
                          eclipticLongitude: lambda)
    }

    static func sunAltitude(_ date: Date, latitude: Double, longitude: Double) -> Double {
        let position = sun(date)
        let lw = rad * -longitude
        let phi = rad * latitude
        let H = siderealTime(daysSinceJ2000(date), lw) - position.rightAscension
        return altitude(hourAngle: H, latitude: phi, declination: position.declination)
    }

    static func moonAltitude(_ date: Date, latitude: Double, longitude: Double) -> Double {
        let position = moon(date)
        let lw = rad * -longitude
        let phi = rad * latitude
        let H = siderealTime(daysSinceJ2000(date), lw) - position.rightAscension
        var alt = altitude(hourAngle: H, latitude: phi, declination: position.declination)
        // Parallax correction, enough for rise and set times.
        alt -= rad * 0.017 / max(tan(alt + rad * 10.26 / (alt / rad + 5.10)), 0.0001)
        return alt
    }

    /// Hour angle of the moon: zero when it crosses the meridian (overhead),
    /// ±pi when it is underfoot. Used for the solunar periods and for tide timing.
    static func moonHourAngle(_ date: Date, longitude: Double) -> Double {
        let position = moon(date)
        let lw = rad * -longitude
        var H = siderealTime(daysSinceJ2000(date), lw) - position.rightAscension
        while H > .pi { H -= 2 * .pi }
        while H < -.pi { H += 2 * .pi }
        return H
    }

    // MARK: Phase

    struct MoonPhase {
        var phase: Double          // 0 new, 0.25 first quarter, 0.5 full, 0.75 last quarter
        var illumination: Double   // 0...1

        var name: String {
            switch phase {
            case ..<0.03, 0.97...: return "New moon"
            case ..<0.22: return "Waxing crescent"
            case ..<0.28: return "First quarter"
            case ..<0.47: return "Waxing gibbous"
            case ..<0.53: return "Full moon"
            case ..<0.72: return "Waning gibbous"
            case ..<0.78: return "Last quarter"
            default: return "Waning crescent"
            }
        }

        /// New and full pull hardest; the quarters are the flat part of the month.
        var strength: Double {
            let distanceFromSyzygy = min(abs(phase), min(abs(phase - 0.5), abs(phase - 1)))
            return 1 - min(1, distanceFromSyzygy / 0.25)
        }
    }

    static func moonPhase(_ date: Date) -> MoonPhase {
        let s = sun(date)
        let m = moon(date)
        let elongation = acos(sin(s.declination) * sin(m.declination)
                              + cos(s.declination) * cos(m.declination)
                              * cos(s.rightAscension - m.rightAscension))
        let inclination = atan2(s.distanceKm * sin(elongation),
                                m.distanceKm - s.distanceKm * cos(elongation))
        let angle = atan2(cos(s.declination) * sin(s.rightAscension - m.rightAscension),
                          sin(s.declination) * cos(m.declination)
                          - cos(s.declination) * sin(m.declination) * cos(s.rightAscension - m.rightAscension))
        let phase = 0.5 + 0.5 * inclination * (angle < 0 ? -1 : 1) / .pi
        return MoonPhase(phase: phase, illumination: (1 + cos(inclination)) / 2)
    }

    // MARK: Events for one day

    struct DayAstro {
        var date: Date
        var sunrise: Date?
        var sunset: Date?
        var dawn: Date?
        var dusk: Date?
        var moonrise: Date?
        var moonset: Date?
        var moonOverhead: Date?
        var moonUnderfoot: Date?
        var phase: MoonPhase
        var sunAlwaysUp: Bool
        var sunAlwaysDown: Bool

        /// Two hours around the moon overhead and underfoot.
        var majorPeriods: [DateInterval] {
            [moonOverhead, moonUnderfoot].compactMap { moment in
                guard let moment else { return nil }
                return DateInterval(start: moment.addingTimeInterval(-3600),
                                    end: moment.addingTimeInterval(3600))
            }
        }

        /// Ninety minutes around moonrise and moonset.
        var minorPeriods: [DateInterval] {
            [moonrise, moonset].compactMap { moment in
                guard let moment else { return nil }
                return DateInterval(start: moment.addingTimeInterval(-2700),
                                    end: moment.addingTimeInterval(2700))
            }
        }

        var daylightMinutes: Int? {
            guard let sunrise, let sunset, sunset > sunrise else { return nil }
            return Int(sunset.timeIntervalSince(sunrise) / 60)
        }
    }

    /// Scans the day in four-minute steps and interpolates the crossings.
    /// Robust at any latitude, including days where a body never rises.
    static func day(for date: Date, latitude: Double, longitude: Double,
                    calendar: Calendar = .current) -> DayAstro {
        let start = calendar.startOfDay(for: date)
        let step: TimeInterval = 240
        let count = Int(24 * 3600 / step)

        var sunAltitudes: [Double] = []
        var moonAltitudes: [Double] = []
        var moonAngles: [Double] = []
        sunAltitudes.reserveCapacity(count + 1)
        moonAltitudes.reserveCapacity(count + 1)
        moonAngles.reserveCapacity(count + 1)

        for index in 0...count {
            let moment = start.addingTimeInterval(Double(index) * step)
            sunAltitudes.append(sunAltitude(moment, latitude: latitude, longitude: longitude) / rad)
            moonAltitudes.append(moonAltitude(moment, latitude: latitude, longitude: longitude) / rad)
            moonAngles.append(moonHourAngle(moment, longitude: longitude))
        }

        func crossings(_ values: [Double], threshold: Double) -> (up: Date?, down: Date?) {
            var up: Date?
            var down: Date?
            for index in 0..<values.count - 1 {
                let a = values[index] - threshold
                let b = values[index + 1] - threshold
                guard a.sign != b.sign || a == 0 else { continue }
                let fraction = a == b ? 0 : a / (a - b)
                let moment = start.addingTimeInterval((Double(index) + fraction) * step)
                if a < 0, b >= 0, up == nil { up = moment }
                if a > 0, b <= 0, down == nil { down = moment }
            }
            return (up, down)
        }

        let sunEvents = crossings(sunAltitudes, threshold: -0.833)
        let civilEvents = crossings(sunAltitudes, threshold: -6)
        let moonEvents = crossings(moonAltitudes, threshold: 0.125)

        // Meridian crossings: hour angle passes through 0 (overhead) and ±pi (underfoot).
        var overhead: Date?
        var underfoot: Date?
        for index in 0..<moonAngles.count - 1 {
            let a = moonAngles[index]
            let b = moonAngles[index + 1]
            if a < 0, b >= 0, overhead == nil, abs(b - a) < .pi {
                let fraction = a == b ? 0 : -a / (b - a)
                overhead = start.addingTimeInterval((Double(index) + fraction) * step)
            }
            if abs(b - a) > .pi, underfoot == nil {
                // Wrapped from +pi to -pi: that wrap is the moment it is underfoot.
                underfoot = start.addingTimeInterval((Double(index) + 0.5) * step)
            }
        }

        return DayAstro(
            date: start,
            sunrise: sunEvents.up,
            sunset: sunEvents.down,
            dawn: civilEvents.up,
            dusk: civilEvents.down,
            moonrise: moonEvents.up,
            moonset: moonEvents.down,
            moonOverhead: overhead,
            moonUnderfoot: underfoot,
            phase: moonPhase(start.addingTimeInterval(12 * 3600)),
            sunAlwaysUp: sunEvents.up == nil && sunEvents.down == nil && (sunAltitudes.first ?? 0) > 0,
            sunAlwaysDown: sunEvents.up == nil && sunEvents.down == nil && (sunAltitudes.first ?? 0) <= 0
        )
    }

    /// Moon meridian crossings across a range of days — the tide model needs the
    /// neighbours either side of the day being shown.
    static func moonMeridianPasses(around date: Date, longitude: Double,
                                   daysEitherSide: Int = 2,
                                   calendar: Calendar = .current) -> [(time: Date, overhead: Bool)] {
        let start = calendar.startOfDay(for: date).addingTimeInterval(Double(-daysEitherSide) * 86400)
        let step: TimeInterval = 300
        let total = Int(Double(daysEitherSide * 2 + 1) * 86400 / step)
        var result: [(Date, Bool)] = []
        var previous = moonHourAngle(start, longitude: longitude)
        for index in 1...total {
            let moment = start.addingTimeInterval(Double(index) * step)
            let current = moonHourAngle(moment, longitude: longitude)
            if previous < 0, current >= 0, abs(current - previous) < .pi {
                let fraction = -previous / (current - previous)
                result.append((start.addingTimeInterval((Double(index - 1) + fraction) * step), true))
            } else if abs(current - previous) > .pi {
                result.append((start.addingTimeInterval((Double(index) - 0.5) * step), false))
            }
            previous = current
        }
        return result.map { (time: $0.0, overhead: $0.1) }
    }
}
