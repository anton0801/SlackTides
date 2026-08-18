import SwiftUI

// The whole palette of the app. Nothing outside this file invents a colour.
enum Palette {
    /// Top of the background gradient — the light shallows.
    static let shallow = Color(hex: 0xFFF4E0)
    /// Bottom of the background gradient — where it goes deep.
    static let deep = Color(hex: 0xCFE9E4)

    static let card = Color(hex: 0xFFFDF6)
    static let anchor = Color(hex: 0x10333B)

    /// Water, confirmed things, an open window.
    static let teal = Color(hex: 0x17B3A3)
    /// Peak of the bite, the one important action on a screen.
    static let coral = Color(hex: 0xFF5C39)
    /// First and last light, time of day.
    static let sun = Color(hex: 0xFFC233)
    /// Dead hours, a closed window.
    static let silt = Color(hex: 0x7FA23F)
    /// Catches. This colour is used for nothing else.
    static let catchMark = Color(hex: 0xE0407A)

    // On the water — the only dark screen.
    static let nightTop = Color(hex: 0x10333B)
    static let nightBottom = Color(hex: 0x071E24)
    static let nightCard = Color(hex: 0x16404A)
    static let nightInk = Color(hex: 0xE6F4F1)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: 1.0
        )
    }
}

/// Day screens and the single night screen share every component; they differ only here.
enum TideTheme {
    case day
    case night

    var cardFill: Color { self == .day ? Palette.card : Palette.nightCard }
    var line: Color { self == .day ? Palette.anchor : Palette.teal }
    var ink: Color { self == .day ? Palette.anchor : Palette.nightInk }
    var titleStroke: Color { self == .day ? Palette.anchor : Palette.teal }
    var muted: Color { ink.opacity(0.55) }
    var fieldFill: Color { self == .day ? Palette.anchor.opacity(0.04) : Color.white.opacity(0.06) }
}

private struct TideThemeKey: EnvironmentKey {
    static let defaultValue: TideTheme = .day
}

extension EnvironmentValues {
    var tideTheme: TideTheme {
        get { self[TideThemeKey.self] }
        set { self[TideThemeKey.self] = newValue }
    }
}

/// Strength of a bite window, mapped to the palette. Used by bars, dots and map pins.
enum BiteLevel: Int, Comparable {
    case dead = 0
    case slow = 1
    case fair = 2
    case good = 3
    case peak = 4

    static func < (lhs: BiteLevel, rhs: BiteLevel) -> Bool { lhs.rawValue < rhs.rawValue }

    init(score: Double) {
        switch score {
        case ..<0.28: self = .dead
        case ..<0.44: self = .slow
        case ..<0.60: self = .fair
        case ..<0.76: self = .good
        default: self = .peak
        }
    }

    var color: Color {
        switch self {
        case .dead: return Palette.silt
        case .slow: return Palette.silt.opacity(0.85)
        case .fair: return Palette.teal.opacity(0.75)
        case .good: return Palette.teal
        case .peak: return Palette.coral
        }
    }

    var label: String {
        switch self {
        case .dead: return "Dead"
        case .slow: return "Slow"
        case .fair: return "Fair"
        case .good: return "Good"
        case .peak: return "Peak"
        }
    }
}
