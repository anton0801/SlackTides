import SwiftUI

enum Typo {
    /// Section headers: uppercase, tracked out, solid.
    static let section = Font.system(size: 15, weight: .bold)
    /// Large solid numerals. Titles are the only outlined type in the app.
    static func bigNumber(_ size: CGFloat = 62) -> Font { .system(size: size, weight: .black) }
    /// Pressure, temperature, clock times.
    static let numeric = Font.system(size: 16, weight: .bold).monospacedDigit()
    static func numeric(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight).monospacedDigit()
    }
    static let body = Font.system(size: 16, weight: .regular)
    static let bodyBold = Font.system(size: 16, weight: .semibold)
    static let caption = Font.system(size: 13, weight: .semibold)
    static let small = Font.system(size: 11, weight: .semibold)
    static let button = Font.system(size: 17, weight: .black)
    static let tabLabel = Font.system(size: 10, weight: .bold)
    static let cardTitle = Font.system(size: 20, weight: .black)
}

struct SectionHeader: View {
    let text: String
    var trailing: String? = nil

    @Environment(\.tideTheme) private var theme

    init(_ text: String, trailing: String? = nil) {
        self.text = text
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text.uppercased())
                .font(Typo.section)
                .tracking(1.5)
                .foregroundStyle(theme.ink)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing.uppercased())
                    .font(Typo.small)
                    .tracking(1.0)
                    .foregroundStyle(theme.muted)
            }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    func bodyText() -> some View {
        font(Typo.body)
    }
}

// MARK: - Formatting used across screens

enum Fmt {
    static func clock(_ date: Date, timeZone: TimeZone? = nil) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "HH:mm"
        if let timeZone { f.timeZone = timeZone }
        return f.string(from: date)
    }

    static func dayMonth(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "d MMM"
        return f.string(from: date)
    }

    static func weekdayLong(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "EEEE"
        return f.string(from: date)
    }

    static func fullDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "EEE d MMM yyyy"
        return f.string(from: date)
    }

    static func relativeDay(_ date: Date, now: Date = Date()) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "Today" }
        if cal.isDateInTomorrow(date) { return "Tomorrow" }
        if cal.isDateInYesterday(date) { return "Yesterday" }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: date)).day ?? 0
        if days > 0 && days < 7 { return Fmt.weekdayLong(date) }
        return Fmt.dayMonth(date)
    }

    static func one(_ value: Double) -> String { String(format: "%.1f", value) }
    static func zero(_ value: Double) -> String { String(format: "%.0f", value) }

    static func signed(_ value: Double, decimals: Int = 1) -> String {
        let formatted = String(format: "%.\(decimals)f", abs(value))
        if value > 0.05 { return "+\(formatted)" }
        if value < -0.05 { return "−\(formatted)" }
        return formatted
    }

    static func duration(minutes: Int) -> String {
        let h = minutes / 60
        let m = minutes % 60
        if h == 0 { return "\(m) min" }
        if m == 0 { return "\(h) h" }
        return "\(h) h \(m) min"
    }

    static func span(_ start: Date, _ end: Date) -> String {
        "\(clock(start)) to \(clock(end))"
    }

    static func compass(_ degrees: Double) -> String {
        let names = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE",
                     "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
        let index = Int((degrees.truncatingRemainder(dividingBy: 360) + 360)
            .truncatingRemainder(dividingBy: 360) / 22.5 + 0.5) % 16
        return names[index]
    }

    static func compassLong(_ degrees: Double) -> String {
        switch compass(degrees) {
        case "N": return "north"
        case "NNE", "NE", "ENE": return "north east"
        case "E": return "east"
        case "ESE", "SE", "SSE": return "south east"
        case "S": return "south"
        case "SSW", "SW", "WSW": return "south west"
        case "W": return "west"
        default: return "north west"
        }
    }
}
