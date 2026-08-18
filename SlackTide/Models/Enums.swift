import SwiftUI

enum WaterType: String, Codable, CaseIterable, Identifiable {
    case fresh, salt, both
    var id: String { rawValue }

    var title: String {
        switch self {
        case .fresh: return "Freshwater"
        case .salt: return "Saltwater"
        case .both: return "Both"
        }
    }

    /// Tide only enters the calculation where there is one.
    var usesTide: Bool { self != .fresh }

    func matches(_ other: WaterType) -> Bool {
        self == .both || other == .both || self == other
    }
}

enum FishingStyle: String, Codable, CaseIterable, Identifiable {
    case shore, boat, floatTube, ice, fly
    var id: String { rawValue }

    var title: String {
        switch self {
        case .shore: return "Shore"
        case .boat: return "Boat"
        case .floatTube: return "Float Tube"
        case .ice: return "Ice"
        case .fly: return "Fly"
        }
    }
}

enum AccessType: String, Codable, CaseIterable, Identifiable {
    case openAccess, permit, privateWater, boatOnly, longWalk
    var id: String { rawValue }

    var title: String {
        switch self {
        case .openAccess: return "Public"
        case .permit: return "Permit"
        case .privateWater: return "Private"
        case .boatOnly: return "Boat Only"
        case .longWalk: return "Long Walk"
        }
    }
}

enum StructureType: String, Codable, CaseIterable, Identifiable {
    case weedBed, dropOff, rocks, reeds, bridge, riverMouth, openWater, snags
    var id: String { rawValue }

    var title: String {
        switch self {
        case .weedBed: return "Weed Bed"
        case .dropOff: return "Drop-Off"
        case .rocks: return "Rocks"
        case .reeds: return "Reeds"
        case .bridge: return "Bridge"
        case .riverMouth: return "River Mouth"
        case .openWater: return "Open Water"
        case .snags: return "Snags"
        }
    }
}

enum BottomType: String, Codable, CaseIterable, Identifiable {
    case sand, gravel, rock, mud, silt, clay, weed, mixed
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum UnitSystem: String, Codable, CaseIterable, Identifiable {
    case metric, imperial
    var id: String { rawValue }
    var title: String { self == .metric ? "Metric" : "Imperial" }

    var lengthUnit: String { self == .metric ? "cm" : "in" }
    var weightUnit: String { self == .metric ? "kg" : "lb" }
    var tempUnit: String { self == .metric ? "°C" : "°F" }
    var speedUnit: String { self == .metric ? "m/s" : "mph" }
    var distanceUnit: String { self == .metric ? "km" : "mi" }
    var depthUnit: String { self == .metric ? "m" : "ft" }

    func length(_ cm: Double) -> Double { self == .metric ? cm : cm / 2.54 }
    func weight(_ kg: Double) -> Double { self == .metric ? kg : kg * 2.20462 }
    func temp(_ celsius: Double) -> Double { self == .metric ? celsius : celsius * 9 / 5 + 32 }
    func speed(_ ms: Double) -> Double { self == .metric ? ms : ms * 2.23694 }
    func distance(_ km: Double) -> Double { self == .metric ? km : km / 1.60934 }
    func depth(_ metres: Double) -> Double { self == .metric ? metres : metres * 3.28084 }

    func lengthToCm(_ value: Double) -> Double { self == .metric ? value : value * 2.54 }
    func weightToKg(_ value: Double) -> Double { self == .metric ? value : value / 2.20462 }
    func tempToCelsius(_ value: Double) -> Double { self == .metric ? value : (value - 32) * 5 / 9 }
    func depthToMetres(_ value: Double) -> Double { self == .metric ? value : value / 3.28084 }
    func distanceToKm(_ value: Double) -> Double { self == .metric ? value : value * 1.60934 }
}

enum Compass: String, Codable, CaseIterable, Identifiable {
    case n, ne, e, se, s, sw, w, nw
    var id: String { rawValue }
    var title: String { rawValue.uppercased() }

    var degrees: Double {
        switch self {
        case .n: return 0
        case .ne: return 45
        case .e: return 90
        case .se: return 135
        case .s: return 180
        case .sw: return 225
        case .w: return 270
        case .nw: return 315
        }
    }

    var longName: String {
        switch self {
        case .n: return "north"
        case .ne: return "north east"
        case .e: return "east"
        case .se: return "south east"
        case .s: return "south"
        case .sw: return "south west"
        case .w: return "west"
        case .nw: return "north west"
        }
    }

    static func from(degrees: Double) -> Compass {
        let normalised = (degrees.truncatingRemainder(dividingBy: 360) + 360)
            .truncatingRemainder(dividingBy: 360)
        let index = Int((normalised / 45).rounded()) % 8
        return Compass.allCases[index]
    }
}

enum GearCategory: String, Codable, CaseIterable, Identifiable {
    case rods, reels, lines, terminal, lures, clothing, boatSafety, consumables
    var id: String { rawValue }

    var title: String {
        switch self {
        case .rods: return "Rods"
        case .reels: return "Reels"
        case .lines: return "Lines"
        case .terminal: return "Terminal Tackle"
        case .lures: return "Lures and Baits"
        case .clothing: return "Clothing"
        case .boatSafety: return "Boat and Safety"
        case .consumables: return "Consumables"
        }
    }

    var icon: String {
        switch self {
        case .rods: return "line.diagonal"
        case .reels: return "circle.circle"
        case .lines: return "scribble"
        case .terminal: return "link"
        case .lures: return "drop.fill"
        case .clothing: return "tshirt"
        case .boatSafety: return "shield"
        case .consumables: return "shippingbox"
        }
    }
}

enum GearCondition: String, Codable, CaseIterable, Identifiable {
    case new, good, worn, needsRepair, retired
    var id: String { rawValue }

    var title: String {
        switch self {
        case .new: return "New"
        case .good: return "Good"
        case .worn: return "Worn"
        case .needsRepair: return "Needs Repair"
        case .retired: return "Retired"
        }
    }

    var color: Color {
        switch self {
        case .new, .good: return Palette.teal
        case .worn: return Palette.sun
        case .needsRepair: return Palette.coral
        case .retired: return Palette.silt
        }
    }
}

enum SeasonHint: String, Codable, CaseIterable, Identifiable {
    case cold, mid, warm, anySeason
    var id: String { rawValue }

    var title: String {
        switch self {
        case .cold: return "Cold water"
        case .mid: return "Mid season"
        case .warm: return "Warm water"
        case .anySeason: return "Any water"
        }
    }

    /// Water temperature band this piece of kit is meant for, in Celsius.
    var band: ClosedRange<Double>? {
        switch self {
        case .cold: return -2...9
        case .mid: return 8...17
        case .warm: return 16...32
        case .anySeason: return nil
        }
    }
}

enum TripStatus: String, Codable, CaseIterable {
    case planned, active, completed

    var title: String {
        switch self {
        case .planned: return "Planned"
        case .active: return "On the water"
        case .completed: return "Completed"
        }
    }
}

enum SessionEventKind: String, Codable, CaseIterable, Identifiable {
    case changedLure, movedSpot, missedTake, nothingHappening, weatherChanged, note
    var id: String { rawValue }

    var title: String {
        switch self {
        case .changedLure: return "Changed Lure"
        case .movedSpot: return "Moved Spot"
        case .missedTake: return "Missed a Take"
        case .nothingHappening: return "Nothing Happening"
        case .weatherChanged: return "Weather Changed"
        case .note: return "Note"
        }
    }

    var icon: String {
        switch self {
        case .changedLure: return "arrow.triangle.2.circlepath"
        case .movedSpot: return "figure.walk"
        case .missedTake: return "exclamationmark.triangle"
        case .nothingHappening: return "zzz"
        case .weatherChanged: return "cloud.sun"
        case .note: return "text.alignleft"
        }
    }
}

enum TideStage: String, Codable, CaseIterable {
    case rising, falling, highSlack, lowSlack, unknown

    var title: String {
        switch self {
        case .rising: return "Rising"
        case .falling: return "Falling"
        case .highSlack: return "Slack, high"
        case .lowSlack: return "Slack, low"
        case .unknown: return "Unknown"
        }
    }
}

enum PressureDirection: String, Codable {
    case falling, rising, steady

    var title: String {
        switch self {
        case .falling: return "Falling"
        case .rising: return "Rising"
        case .steady: return "Steady"
        }
    }

    var color: Color {
        switch self {
        case .falling: return Palette.coral
        case .rising: return Palette.silt
        case .steady: return Palette.teal
        }
    }

    var arrow: String {
        switch self {
        case .falling: return "arrow.down.right"
        case .rising: return "arrow.up.right"
        case .steady: return "arrow.right"
        }
    }
}

/// The factors the window is built from. The user can switch any of them off.
enum FactorKind: String, Codable, CaseIterable, Identifiable {
    case pressure, light, moon, wind, waterTemp, tide
    var id: String { rawValue }

    var title: String {
        switch self {
        case .pressure: return "Pressure Trend"
        case .light: return "First and Last Light"
        case .moon: return "Moon"
        case .wind: return "Wind"
        case .waterTemp: return "Water Temperature"
        case .tide: return "Tide"
        }
    }

    var oneLiner: String {
        switch self {
        case .pressure: return "Which way the barometer has moved over the last day, not the number itself."
        case .light: return "The hour either side of sunrise and sunset."
        case .moon: return "Moon overhead or underfoot, moonrise and moonset, and the phase."
        case .wind: return "Strength, and whether it pushes food onto a bank you can reach."
        case .waterTemp: return "Where the water sits in the band your species feeds in, and which way it is moving."
        case .tide: return "Moving water against slack, for saltwater spots only."
        }
    }

    var defaultWeight: Double {
        switch self {
        case .pressure: return 0.28
        case .light: return 0.22
        case .moon: return 0.17
        case .wind: return 0.14
        case .waterTemp: return 0.11
        case .tide: return 0.08
        }
    }

    var color: Color {
        switch self {
        case .pressure: return Palette.coral
        case .light: return Palette.sun
        case .moon: return Palette.anchor
        case .wind: return Palette.teal
        case .waterTemp: return Palette.silt
        case .tide: return Palette.teal
        }
    }
}

/// Reference lists for the pickers. Not sample data — nothing here is ever stored for the user.
enum Catalog {
    static let freshwaterSpecies = [
        "Pike", "Perch", "Zander", "Trout", "Grayling", "Carp", "Bream", "Tench",
        "Roach", "Rudd", "Chub", "Barbel", "Eel", "Asp", "Catfish", "Whitefish"
    ]

    static let saltwaterSpecies = [
        "Sea Bass", "Cod", "Pollack", "Mackerel", "Flounder", "Plaice", "Garfish",
        "Sea Trout", "Herring", "Wrasse", "Bream", "Mullet", "Turbot", "Dab"
    ]

    static func species(for water: WaterType) -> [String] {
        switch water {
        case .fresh: return freshwaterSpecies
        case .salt: return saltwaterSpecies
        case .both: return (freshwaterSpecies + saltwaterSpecies).sorted()
        }
    }

    static let methods = [
        "Spinning", "Float", "Ledger", "Feeder", "Fly", "Jigging", "Trolling",
        "Drop shot", "Carolina rig", "Deadbait", "Livebait", "Bottom"
    ]
}
