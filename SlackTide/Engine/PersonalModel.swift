import Foundation

/// What actually works at one spot, according to that spot's own record.
/// Built from catches (which carry a conditions snapshot) and from outings that
/// produced nothing — the blanks are half the information.
struct PersonalModel {
    var spotID: UUID
    var visits: Int
    var catchCount: Int
    var catchesWithSnapshot: Int

    var hourHistogram: [Int: Int] = [:]
    var fallingPressureCatches: Int = 0
    var risingPressureCatches: Int = 0
    var steadyPressureCatches: Int = 0
    var catchesByWind: [Compass: Int] = [:]
    var visitsByWind: [Compass: Int] = [:]
    var waterTempsWithFish: [Double] = []
    var bestHours: [Int] = []
    var deadWinds: [Compass] = []

    /// 0 until there is something to say, 1 once the spot has a proper record behind it.
    var confidence: Double {
        guard visits >= 3 else { return 0 }
        return min(1.0, Double(visits) / 12.0)
    }

    var hasEnoughForStatements: Bool { visits >= 3 && catchesWithSnapshot >= 3 }

    var fallingShare: Double? {
        let total = fallingPressureCatches + risingPressureCatches + steadyPressureCatches
        guard total >= 3 else { return nil }
        return Double(fallingPressureCatches) / Double(total)
    }

    var waterTempBand: ClosedRange<Double>? {
        guard waterTempsWithFish.count >= 3,
              let low = waterTempsWithFish.min(),
              let high = waterTempsWithFish.max(), high > low else { return nil }
        return low...high
    }

    // MARK: The sentences the spot has earned

    var statements: [String] {
        var lines: [String] = []

        if let share = fallingShare {
            let total = fallingPressureCatches + risingPressureCatches + steadyPressureCatches
            if share >= 0.6 {
                lines.append("\(PersonalModel.word(fallingPressureCatches).capitalized) of your \(PersonalModel.word(total)) fish here came on falling pressure.")
            } else if share <= 0.2 {
                lines.append("Falling pressure has not been the thing here — only \(PersonalModel.word(fallingPressureCatches)) of \(PersonalModel.word(total)) fish came on a drop.")
            }
        }

        for wind in deadWinds {
            let trips = visitsByWind[wind] ?? 0
            lines.append("Nothing has ever taken here in \(wind == .e ? "an" : "a") \(wind.longName) wind, across \(PersonalModel.word(trips)) trips.")
        }

        if bestHours.count >= 2, let first = bestHours.first, let last = bestHours.last {
            lines.append(String(format: "Your best hours here are %02d:00 to %02d:00.", first, last + 1))
        }

        if let band = waterTempBand, band.upperBound - band.lowerBound < 14 {
            lines.append("Every fish here has come between \(Fmt.zero(band.lowerBound)) and \(Fmt.zero(band.upperBound)) degrees of water.")
        }

        return lines
    }

    private static func word(_ number: Int) -> String {
        let words = ["zero", "one", "two", "three", "four", "five", "six", "seven",
                     "eight", "nine", "ten", "eleven", "twelve"]
        return number < words.count ? words[number] : "\(number)"
    }

    // MARK: Weighting applied to the general model

    /// Multiplier for one moment, from this spot's own record. 1.0 means "no opinion".
    func bias(hour: Int, pressureDirection: PressureDirection?, wind: Compass?,
              waterTemp: Double?) -> Double {
        guard confidence > 0 else { return 1 }
        var bias = 1.0

        if let peak = hourHistogram.values.max(), peak > 0 {
            let here = Double(hourHistogram[hour] ?? 0)
            let neighbours = Double((hourHistogram[(hour + 23) % 24] ?? 0) + (hourHistogram[(hour + 1) % 24] ?? 0)) / 2
            let strength = (here + neighbours * 0.5) / Double(peak)
            bias *= 0.88 + 0.34 * min(1, strength)
        }

        if let share = fallingShare, let direction = pressureDirection {
            if share >= 0.6 {
                bias *= direction == .falling ? 1.14 : 0.9
            } else if share <= 0.2 {
                bias *= direction == .falling ? 0.92 : 1.06
            }
        }

        if let wind {
            if deadWinds.contains(wind) {
                bias *= 0.68
            } else if let count = catchesByWind[wind], count >= 2 {
                bias *= 1.1
            }
        }

        if let waterTemp, let band = waterTempBand {
            if band.contains(waterTemp) {
                bias *= 1.08
            } else {
                let distance = min(abs(waterTemp - band.lowerBound), abs(waterTemp - band.upperBound))
                bias *= distance > 5 ? 0.86 : 0.95
            }
        }

        return min(1.4, max(0.55, bias))
    }

    /// How far the personal record is allowed to move the general model.
    var blend: Double { 0.55 * confidence }

    // MARK: Building

    @MainActor
    static func build(spotID: UUID, store: AppStore) -> PersonalModel {
        let visits = store.visitCount(atSpot: spotID)
        let catches = store.catches(atSpot: spotID)

        var model = PersonalModel(spotID: spotID,
                                  visits: visits,
                                  catchCount: catches.count,
                                  catchesWithSnapshot: catches.filter { $0.snapshot != nil }.count)

        let calendar = Calendar.current
        for record in catches {
            let hour = calendar.component(.hour, from: record.time)
            model.hourHistogram[hour, default: 0] += 1

            guard let snapshot = record.snapshot else { continue }
            switch snapshot.pressureDirection {
            case .falling: model.fallingPressureCatches += 1
            case .rising: model.risingPressureCatches += 1
            case .steady: model.steadyPressureCatches += 1
            case nil: break
            }
            if let wind = snapshot.windCompass {
                model.catchesByWind[wind, default: 0] += 1
            }
            if let temp = snapshot.waterTempC {
                model.waterTempsWithFish.append(temp)
            }
        }

        // Which winds this spot has actually been fished in, catch or no catch.
        for session in store.sessions(atSpot: spotID) where !session.isRunning {
            let wind = session.startSnapshot?.windCompass
                ?? session.events.compactMap { $0.snapshot?.windCompass }.first
            if let wind { model.visitsByWind[wind, default: 0] += 1 }
        }

        var dead: [Compass] = []
        for (wind, visitCount) in model.visitsByWind {
            let fish: Int = model.catchesByWind[wind] ?? 0
            if visitCount >= 3 && fish == 0 { dead.append(wind) }
        }
        model.deadWinds = dead.sorted { $0.degrees < $1.degrees }

        // The two or three hours that hold most of the fish, as a run.
        if model.catchCount >= 4 {
            let ranked: [(hour: Int, count: Int)] = model.hourHistogram
                .map { (hour: $0.key, count: $0.value) }
                .sorted { $0.count > $1.count }
            var top: [Int] = []
            for entry in ranked.prefix(3) where entry.count > 0 {
                top.append(entry.hour)
            }
            top.sort()
            if let first = top.first, let last = top.last, top.count >= 2, last - first <= 4 {
                model.bestHours = Array(first...last)
            }
        }

        return model
    }
}
