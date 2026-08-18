import Foundation

struct FactorScore: Identifiable, Hashable {
    var id: String { kind.rawValue }
    let kind: FactorKind
    /// Nil when the data for this factor is missing. A missing factor is dropped from
    /// the average and named in the notes; it is never quietly treated as neutral.
    let score: Double?
    let weight: Double
    let reason: String
    var isPrimary: Bool = false
}

struct HourScore: Identifiable, Hashable {
    var id: Int { hour }
    let hour: Int
    let date: Date
    let score: Double
    let factors: [FactorScore]

    var level: BiteLevel { BiteLevel(score: score) }
}

struct BiteWindow: Identifiable, Hashable {
    var id: Date { start }
    let start: Date
    let end: Date
    let peak: Date
    let peakScore: Double
}

struct BiteWindowResult {
    let spotID: UUID
    let day: Date
    let hours: [HourScore]
    let windows: [BiteWindow]
    let headline: String
    let verdict: String
    let explanation: [String]
    let dataNotes: [String]
    let personalNote: String?
    let personalStatements: [String]
    let astro: Astro.DayAstro
    let tideEvents: [TideEvent]?
    let seriesAge: String?
    let hasNetworkData: Bool

    static let disclaimer = "These are conditions, not promises. Fish decide."

    var bestHour: HourScore? { hours.max { $0.score < $1.score } }
    var dayScore: Double { hours.map { $0.score }.max() ?? 0 }
    var dayLevel: BiteLevel { BiteLevel(score: dayScore) }

    func hour(_ value: Int) -> HourScore? { hours.first { $0.hour == value } }

    var firstWindow: BiteWindow? { windows.first }
}

enum BiteWindowEngine {

    // MARK: Entry point

    @MainActor
    static func compute(spot: Spot,
                        day: Date,
                        series: ConditionsSeries?,
                        settings: AppSettings,
                        personal: PersonalModel?,
                        manualWaterTemp: ManualWaterTemp?,
                        calendar: Calendar = .current) -> BiteWindowResult {

        let start = calendar.startOfDay(for: day)
        let astro = Astro.day(for: start, latitude: spot.latitude, longitude: spot.longitude,
                              calendar: calendar)
        let tideEvents = TideModel.events(for: spot, around: start, calendar: calendar)

        // A fine curve at ten-minute steps: hour bars are averaged from it, and the
        // window edges are read off it, which is why they land on 05:40 and not 06:00.
        var fine: [(date: Date, score: Double, factors: [FactorScore])] = []
        fine.reserveCapacity(144)

        for step in 0..<144 {
            let moment = start.addingTimeInterval(Double(step) * 600)
            let factors = factorScores(at: moment, spot: spot, astro: astro,
                                       series: series, tideEvents: tideEvents,
                                       settings: settings, manualWaterTemp: manualWaterTemp)
            var score = combine(factors)
            if let personal {
                let hour = calendar.component(.hour, from: moment)
                let direction = series?.pressureChange(at: moment, overHours: 3).map {
                    $0 <= -0.7 ? PressureDirection.falling : ($0 >= 0.7 ? .rising : .steady)
                }
                let wind = series?.hour(at: moment)?.windDirectionDeg.map { Compass.from(degrees: $0) }
                let temp = waterTemperature(at: moment, series: series, manual: manualWaterTemp)
                let bias = personal.bias(hour: hour, pressureDirection: direction,
                                         wind: wind, waterTemp: temp)
                score = min(1, max(0, score * (1 + personal.blend * (bias - 1))))
            }
            fine.append((moment, score, factors))
        }

        var hours: [HourScore] = []
        for hour in 0..<24 {
            let slice = fine[(hour * 6)..<(hour * 6 + 6)]
            let average = slice.map { $0.score }.reduce(0, +) / Double(slice.count)
            let middle = fine[hour * 6 + 3]
            hours.append(HourScore(hour: hour, date: middle.date, score: average,
                                   factors: middle.factors))
        }

        let windows = detectWindows(fine: fine)
        let notes = dataNotes(spot: spot, series: series, tideEvents: tideEvents,
                              manualWaterTemp: manualWaterTemp, settings: settings)

        let peak = fine.max { $0.score < $1.score }
        let peakFactors = peak?.factors ?? []
        let strongest = peakFactors
            .filter { $0.score != nil }
            .max { ($0.score ?? 0) * $0.weight < ($1.score ?? 0) * $1.weight }

        let headline = headlineText(windows: windows, peakScore: peak?.score ?? 0, day: start,
                                    calendar: calendar)
        let verdict = verdictText(windows: windows, factors: peakFactors,
                                  strongest: strongest, peakScore: peak?.score ?? 0)

        var explanation = peakFactors
            .filter { $0.score != nil }
            .sorted { ($0.score ?? 0) * $0.weight > ($1.score ?? 0) * $1.weight }
            .map { $0.reason }
        explanation.append(contentsOf: peakFactors.filter { $0.score == nil }.map { $0.reason })

        var personalNote: String?
        if let personal, personal.confidence > 0 {
            personalNote = "This window is weighted by your own \(personal.visits) \(personal.visits == 1 ? "trip" : "trips") here."
        } else {
            personalNote = "Not enough trips here yet. This is the general model."
        }

        return BiteWindowResult(
            spotID: spot.id,
            day: start,
            hours: hours,
            windows: windows,
            headline: headline,
            verdict: verdict,
            explanation: explanation,
            dataNotes: notes,
            personalNote: personalNote,
            personalStatements: personal?.hasEnoughForStatements == true ? (personal?.statements ?? []) : [],
            astro: astro,
            tideEvents: tideEvents,
            seriesAge: series?.ageText,
            hasNetworkData: series != nil
        )
    }

    // MARK: Factors

    static func factorScores(at moment: Date,
                             spot: Spot,
                             astro: Astro.DayAstro,
                             series: ConditionsSeries?,
                             tideEvents: [TideEvent]?,
                             settings: AppSettings,
                             manualWaterTemp: ManualWaterTemp?) -> [FactorScore] {
        var result: [FactorScore] = []

        for kind in FactorKind.allCases {
            let setting = settings.setting(kind)
            guard setting.enabled else { continue }
            switch kind {
            case .pressure:
                result.append(pressureFactor(at: moment, series: series, weight: setting.weight))
            case .light:
                result.append(lightFactor(at: moment, astro: astro, weight: setting.weight))
            case .moon:
                result.append(moonFactor(at: moment, astro: astro, weight: setting.weight))
            case .wind:
                result.append(windFactor(at: moment, spot: spot, series: series, weight: setting.weight))
            case .waterTemp:
                result.append(waterFactor(at: moment, series: series, manual: manualWaterTemp,
                                          weight: setting.weight))
            case .tide:
                guard spot.waterType.usesTide else { continue }
                result.append(tideFactor(at: moment, spot: spot, events: tideEvents, weight: setting.weight))
            }
        }
        return result
    }

    private static func combine(_ factors: [FactorScore]) -> Double {
        let usable = factors.compactMap { factor -> (Double, Double)? in
            guard let score = factor.score else { return nil }
            return (score, factor.weight)
        }
        guard !usable.isEmpty else { return 0 }
        let totalWeight = usable.reduce(0) { $0 + $1.1 }
        guard totalWeight > 0 else { return 0 }
        return usable.reduce(0) { $0 + $1.0 * $1.1 } / totalWeight
    }

    // MARK: Pressure — the one that matters most

    private static func pressureFactor(at moment: Date, series: ConditionsSeries?, weight: Double) -> FactorScore {
        guard let series,
              let now = series.pressure(at: moment),
              let change9 = series.pressureChange(at: moment, overHours: 9) else {
            return FactorScore(kind: .pressure, score: nil, weight: weight,
                               reason: "Pressure history unavailable. This window is built from moon and light only.")
        }

        var score: Double
        switch change9 {
        case ..<(-7): score = 0.55      // a crash: it often turns off as fast as it turned on
        case ..<(-4): score = 0.92
        case ..<(-1.5): score = 1.0
        case ..<(-0.5): score = 0.78
        case ..<0.5: score = 0.48
        case ..<2: score = 0.36
        case ..<4: score = 0.27
        default: score = 0.2
        }
        if abs(change9) < 0.5 {
            if now < 1006 { score += 0.12 }
            if now > 1022 { score -= 0.14 }
        }
        score = min(1, max(0.05, score))

        let hours = Int(9)
        let reason: String
        if change9 <= -0.5 {
            reason = "Pressure has been falling for \(hours) hours, now \(Fmt.zero(now)) hPa."
        } else if change9 >= 0.5 {
            reason = "Pressure has been rising for \(hours) hours, now \(Fmt.zero(now)) hPa. Rising pressure is the worst of the six."
        } else if now > 1022 {
            reason = "Pressure is high and steady at \(Fmt.zero(now)) hPa. Nothing is moving."
        } else {
            reason = "Pressure is steady at \(Fmt.zero(now)) hPa."
        }

        return FactorScore(kind: .pressure, score: score, weight: weight, reason: reason,
                           isPrimary: abs(change9) >= 1.5)
    }

    // MARK: First and last light

    private static func lightFactor(at moment: Date, astro: Astro.DayAstro, weight: Double) -> FactorScore {
        guard let sunrise = astro.sunrise, let sunset = astro.sunset else {
            if astro.sunAlwaysUp {
                return FactorScore(kind: .light, score: 0.4, weight: weight,
                                   reason: "The sun does not set here today, so there is no first light to fish.")
            }
            return FactorScore(kind: .light, score: 0.35, weight: weight,
                               reason: "The sun does not rise here today.")
        }

        // The peak sits a touch after sunrise and a touch before sunset.
        let dawnPeak = sunrise.addingTimeInterval(20 * 60)
        let duskPeak = sunset.addingTimeInterval(-20 * 60)
        let sigma: Double = 75 * 60

        func bell(_ centre: Date) -> Double {
            let distance = moment.timeIntervalSince(centre) / sigma
            return exp(-distance * distance)
        }

        let peak = max(bell(dawnPeak), bell(duskPeak))
        let daylight = moment > sunrise && moment < sunset
        let base = daylight ? 0.34 : 0.22
        let score = min(1, base + 0.66 * peak)

        let reason: String
        if bell(dawnPeak) > 0.55 {
            reason = "Sunrise \(Fmt.clock(sunrise)). You are inside the first hour of light."
        } else if bell(duskPeak) > 0.55 {
            reason = "Sunset \(Fmt.clock(sunset)). The last hour of light is open."
        } else if daylight {
            reason = "Full daylight — sunrise was \(Fmt.clock(sunrise)), sunset is \(Fmt.clock(sunset))."
        } else {
            reason = "Dark. Sunrise \(Fmt.clock(sunrise)), sunset \(Fmt.clock(sunset))."
        }

        return FactorScore(kind: .light, score: score, weight: weight, reason: reason,
                           isPrimary: peak > 0.6)
    }

    // MARK: Moon

    private static func moonFactor(at moment: Date, astro: Astro.DayAstro, weight: Double) -> FactorScore {
        let major = astro.majorPeriods.first { $0.contains(moment) }
        let minor = astro.minorPeriods.first { $0.contains(moment) }

        var score: Double = 0.32
        var window = ""
        if let major {
            let centre = major.start.addingTimeInterval(major.duration / 2)
            let closeness = 1 - min(1, abs(moment.timeIntervalSince(centre)) / (major.duration / 2))
            score = 0.62 + 0.33 * closeness
            window = "Major period \(Fmt.span(major.start, major.end))."
        } else if let minor {
            let centre = minor.start.addingTimeInterval(minor.duration / 2)
            let closeness = 1 - min(1, abs(moment.timeIntervalSince(centre)) / (minor.duration / 2))
            score = 0.48 + 0.22 * closeness
            window = "Minor period \(Fmt.span(minor.start, minor.end))."
        }

        // New and full pull hardest; the quarters are the flat part of the month.
        score *= 0.82 + 0.28 * astro.phase.strength
        score = min(1, max(0.05, score))

        var parts = ["Moon: \(astro.phase.name.lowercased()), \(Fmt.zero(astro.phase.illumination * 100))% lit."]
        if !window.isEmpty { parts.append(window) }
        else if let next = astro.majorPeriods.first(where: { $0.start > moment }) {
            parts.append("Next major period \(Fmt.span(next.start, next.end)).")
        }

        return FactorScore(kind: .moon, score: score, weight: weight,
                           reason: parts.joined(separator: " "),
                           isPrimary: major != nil)
    }

    // MARK: Wind

    private static func windFactor(at moment: Date, spot: Spot, series: ConditionsSeries?, weight: Double) -> FactorScore {
        guard let hour = series?.hour(at: moment), let speed = hour.windSpeedMs else {
            return FactorScore(kind: .wind, score: nil, weight: weight,
                               reason: "No wind data for this spot right now.")
        }

        var score: Double
        switch speed {
        case ..<0.6: score = 0.38        // dead calm, nothing stirring the surface
        case ..<1.8: score = 0.66
        case ..<5.0: score = 1.0
        case ..<7.0: score = 0.72
        case ..<9.5: score = 0.45
        case ..<13: score = 0.26
        default: score = 0.15
        }

        var directionNote = ""
        if let degrees = hour.windDirectionDeg {
            let compass = Compass.from(degrees: degrees)
            if spot.bestWinds.contains(compass) {
                score = min(1, score * 1.18)
                directionNote = " onto the bank you marked as the good one. That bank is where the food ends up."
            } else if !spot.bestWinds.isEmpty {
                score *= 0.86
                directionNote = ", not one of the directions that has worked here."
            }
            let reason = "Wind \(compass.longName) \(Fmt.one(speed)) m/s\(directionNote)."
            return FactorScore(kind: .wind, score: min(1, max(0.05, score)), weight: weight,
                               reason: reason, isPrimary: speed >= 8 || score >= 0.95)
        }

        return FactorScore(kind: .wind, score: min(1, max(0.05, score)), weight: weight,
                           reason: "Wind \(Fmt.one(speed)) m/s, direction unknown.",
                           isPrimary: false)
    }

    // MARK: Water temperature

    static func waterTemperature(at moment: Date, series: ConditionsSeries?, manual: ManualWaterTemp?) -> Double? {
        // A reading the user took beats anything the network says.
        if let manual, abs(manual.takenAt.timeIntervalSince(moment)) < 36 * 3600 {
            return manual.celsius
        }
        return series?.waterTemp(at: moment)
    }

    private static func waterFactor(at moment: Date, series: ConditionsSeries?,
                                    manual: ManualWaterTemp?, weight: Double) -> FactorScore {
        guard let temperature = waterTemperature(at: moment, series: series, manual: manual) else {
            return FactorScore(kind: .waterTemp, score: nil, weight: weight,
                               reason: "No water temperature. Take one with a thermometer and the app will use yours instead of the network's.")
        }

        // A broad feeding band with soft shoulders. Species-specific bands are the
        // user's own record's job, not a table's.
        let optimum: ClosedRange<Double> = 9...20
        var score: Double
        if optimum.contains(temperature) {
            score = 1.0
        } else {
            let distance = temperature < optimum.lowerBound
                ? optimum.lowerBound - temperature
                : temperature - optimum.upperBound
            score = max(0.15, 1 - distance / 11)
        }

        var trendText = ""
        if let series {
            let dayAgo = series.waterTemp(at: moment.addingTimeInterval(-48 * 3600))
            if let dayAgo {
                let delta = temperature - dayAgo
                if abs(delta) >= 0.6 {
                    trendText = delta > 0
                        ? ", up \(Fmt.one(delta)) in two days"
                        : ", down \(Fmt.one(abs(delta))) in two days"
                    score = min(1, score * (delta > 0 ? 1.08 : 0.94))
                }
            }
        }

        let measured = manual != nil && abs(manual!.takenAt.timeIntervalSince(moment)) < 36 * 3600
        let source = measured ? " Measured by you." : ""
        return FactorScore(kind: .waterTemp, score: min(1, max(0.05, score)), weight: weight,
                           reason: "Water temperature \(Fmt.one(temperature)) degrees\(trendText).\(source)",
                           isPrimary: false)
    }

    // MARK: Tide

    private static func tideFactor(at moment: Date, spot: Spot, events: [TideEvent]?, weight: Double) -> FactorScore {
        guard let events, !events.isEmpty else {
            return FactorScore(kind: .tide, score: nil, weight: weight,
                               reason: "No tide for this spot. Set its lunitidal interval and the app will work the times out from the moon.")
        }
        guard let flow = TideModel.flowStrength(at: moment, events: events) else {
            return FactorScore(kind: .tide, score: nil, weight: weight,
                               reason: "Tide times could not be worked out for this moment.")
        }

        let stage = TideModel.stage(at: moment, events: events)
        // Moving water carries food. Slack is the pause, not the point.
        let score = min(1, max(0.05, 0.35 + 0.6 * flow))
        let next = TideModel.next(after: moment, events: events)
        var reason = "Tide \(stage.title.lowercased())"
        if let next {
            reason += ", \(next.title.lowercased()) water at \(Fmt.clock(next.time))"
        }
        reason += ". Worked out from the moon and this spot's lunitidal interval."

        return FactorScore(kind: .tide, score: score, weight: weight, reason: reason,
                           isPrimary: flow > 0.8)
    }

    // MARK: Windows

    private static func detectWindows(fine: [(date: Date, score: Double, factors: [FactorScore])]) -> [BiteWindow] {
        guard let maximum = fine.map({ $0.score }).max(), maximum > 0 else { return [] }
        let threshold = max(0.5, maximum - 0.13)

        var windows: [BiteWindow] = []
        var runStart: Int?

        func close(_ start: Int, _ end: Int) {
            let slice = Array(fine[start...end])
            guard let peak = slice.max(by: { $0.score < $1.score }) else { return }
            // A window shorter than half an hour is noise, not a window.
            let duration = slice[slice.count - 1].date.timeIntervalSince(slice[0].date)
            guard duration >= 1800 else { return }
            windows.append(BiteWindow(start: slice[0].date,
                                      end: slice[slice.count - 1].date.addingTimeInterval(600),
                                      peak: peak.date,
                                      peakScore: peak.score))
        }

        for (index, entry) in fine.enumerated() {
            if entry.score >= threshold {
                if runStart == nil { runStart = index }
            } else if let start = runStart {
                close(start, index - 1)
                runStart = nil
            }
        }
        if let start = runStart { close(start, fine.count - 1) }

        return windows.sorted { $0.peakScore > $1.peakScore }
    }

    // MARK: Wording

    private static func headlineText(windows: [BiteWindow], peakScore: Double,
                                     day: Date, calendar: Calendar) -> String {
        let dayWord = calendar.isDateInToday(day) ? "today"
            : (calendar.isDateInTomorrow(day) ? "tomorrow" : "on \(Fmt.dayMonth(day))")
        guard let best = windows.first, peakScore >= 0.5 else {
            return "No real window \(dayWord)."
        }
        return "Best window \(dayWord): \(Fmt.span(best.start, best.end))."
    }

    private static func verdictText(windows: [BiteWindow], factors: [FactorScore],
                                    strongest: FactorScore?, peakScore: Double) -> String {
        guard peakScore >= 0.5, windows.first != nil else {
            let dead = factors.filter { ($0.score ?? 1) < 0.45 }.map { $0.kind }
            if dead.contains(.pressure) && dead.contains(.wind) {
                return "Weak day. Pressure is high and steady, wind is dead. It can still work, but nothing is helping you."
            }
            if dead.contains(.pressure) {
                return "Weak day. The barometer is going the wrong way and nothing else is strong enough to carry it."
            }
            return "Weak day. Nothing is lining up. It can still work, but nothing is helping you."
        }

        let strong = factors
            .filter { ($0.score ?? 0) >= 0.7 }
            .sorted { ($0.score ?? 0) * $0.weight > ($1.score ?? 0) * $1.weight }
            .prefix(2)
            .map { shortName($0.kind) }

        switch strong.count {
        case 0:
            return "Nothing stands out, but enough is in the right place at once."
        case 1:
            return "\(sentenceCase(strong[0])) is carrying this window on its own."
        default:
            return "\(sentenceCase(strong[0])) and \(strong[1]) together."
        }
    }

    private static func sentenceCase(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }

    private static func shortName(_ kind: FactorKind) -> String {
        switch kind {
        case .pressure: return "falling pressure"
        case .light: return "first light"
        case .moon: return "the moon period"
        case .wind: return "the wind"
        case .waterTemp: return "water temperature"
        case .tide: return "moving water"
        }
    }

    private static func dataNotes(spot: Spot, series: ConditionsSeries?, tideEvents: [TideEvent]?,
                                  manualWaterTemp: ManualWaterTemp?, settings: AppSettings) -> [String] {
        var notes: [String] = []

        if series == nil {
            notes.append("No pressure or wind data yet. Sun and moon are worked out here on the device, so the window is based on those alone.")
        } else if let series, series.isStale {
            notes.append("Pressure and wind are from the last update, \(series.ageText).")
        }

        if spot.waterType.usesTide {
            if tideEvents == nil {
                notes.append("No tide for this spot. Add its lunitidal interval — the delay between the moon crossing overhead and high water — and the app works the times out from the moon.")
            } else {
                notes.append("Tide times are worked out from the moon and the interval you entered. They are not an official tide table.")
            }
        } else if settings.setting(.tide).enabled {
            notes.append("No tide in this calculation. Freshwater spots do not need it.")
        }

        if manualWaterTemp != nil {
            notes.append("Water temperature is your own reading, taken \(Fmt.relativeDay(manualWaterTemp!.takenAt).lowercased()) at \(Fmt.clock(manualWaterTemp!.takenAt)).")
        }

        let disabled = FactorKind.allCases.filter { !settings.setting($0).enabled }
        if !disabled.isEmpty {
            let names = disabled.map { $0.title.lowercased() }.joined(separator: ", ")
            notes.append("You have switched off: \(names). The window is recalculated without \(disabled.count == 1 ? "it" : "them").")
        }

        return notes
    }
}
