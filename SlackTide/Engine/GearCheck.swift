import Foundation

struct GearWarning: Identifiable, Hashable {
    var id: String { text }
    let text: String
    let severity: Severity

    enum Severity {
        case blocking   // the trip will not work with this
        case caution    // worth a look
    }
}

/// Checks a packed kit against the conditions for the day the trip is on.
/// Everything it says has to be traceable to a number the user can see somewhere else.
enum GearCheck {
    static func run(items: [GearItem],
                    windSpeedMs: Double?,
                    waterTempC: Double?,
                    waterType: WaterType,
                    species: [String]) -> [GearWarning] {
        var warnings: [GearWarning] = []

        guard !items.isEmpty else {
            return [GearWarning(text: "Nothing packed yet. The app checks your kit against the conditions once there is something in it.",
                                severity: .caution)]
        }

        if !items.contains(where: { $0.category == .rods }) {
            warnings.append(GearWarning(text: "No rod in this kit.", severity: .blocking))
        }
        if !items.contains(where: { $0.category == .reels }) {
            warnings.append(GearWarning(text: "No reel in this kit.", severity: .caution))
        }

        let lures = items.filter { $0.category == .lures }

        // Wind against lure weight.
        if let wind = windSpeedMs, wind >= 7, !lures.isEmpty {
            let weights = lures.compactMap { $0.weightGrams }
            if let heaviest = weights.max(), heaviest < 15 {
                warnings.append(GearWarning(
                    text: "Wind is \(Fmt.zero(wind)) m/s. Your kit has nothing heavier than \(Fmt.zero(heaviest)) grams.",
                    severity: .blocking))
            } else if weights.isEmpty {
                warnings.append(GearWarning(
                    text: "Wind is \(Fmt.zero(wind)) m/s and none of your lures have a weight against them, so the app cannot check whether you can cast into it.",
                    severity: .caution))
            }
        }

        // Water temperature against what the kit is meant for.
        if let temperature = waterTempC, !lures.isEmpty {
            let outOfBand = lures.filter { item in
                guard let band = item.seasonHint.band else { return false }
                return !band.contains(temperature)
            }
            if outOfBand.count == lures.count, let first = lures.first {
                let hint = first.seasonHint == .warm ? "summer" : (first.seasonHint == .cold ? "cold water" : "mid season")
                warnings.append(GearWarning(
                    text: "Water is \(Fmt.zero(temperature)) degrees. Everything in this kit is a \(hint) lure.",
                    severity: .blocking))
            } else if !outOfBand.isEmpty {
                warnings.append(GearWarning(
                    text: "\(outOfBand.count) of \(lures.count) lures here are outside the water temperature you are going into.",
                    severity: .caution))
            }
        }

        // Salt and fresh.
        let wrongWater = items.filter { !$0.forWater.matches(waterType) }
        if !wrongWater.isEmpty {
            warnings.append(GearWarning(
                text: "\(wrongWater.count) \(wrongWater.count == 1 ? "item is" : "items are") set for \(wrongWater[0].forWater.title.lowercased()) and this trip is \(waterType.title.lowercased()).",
                severity: .caution))
        }

        // Condition of what is going out.
        let broken = items.filter { $0.condition == .needsRepair || $0.condition == .retired }
        if !broken.isEmpty {
            warnings.append(GearWarning(
                text: "\(broken.map { $0.name }.joined(separator: ", ")) — marked as needing repair or retired.",
                severity: .blocking))
        }

        // Consumables that are already low.
        let low = items.filter { $0.needsRefill }
        if !low.isEmpty {
            warnings.append(GearWarning(
                text: "Running low: \(low.map { $0.name }.joined(separator: ", ")).",
                severity: .caution))
        }

        // Species the kit does not cover, when the user has said what they are after.
        if !species.isEmpty {
            let covered = Set(items.flatMap { $0.forSpecies })
            let missing = species.filter { !covered.contains($0) }
            if !covered.isEmpty, missing.count == species.count {
                warnings.append(GearWarning(
                    text: "Nothing in this kit is marked for \(species.joined(separator: " or ")).",
                    severity: .caution))
            }
        }

        return warnings
    }
}
