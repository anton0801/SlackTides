import SwiftUI

/// The rhythm of the day: one bar an hour, height by how strong the window is.
/// Peaks are coral, dead hours are silt, the hour you are in is outlined.
struct HourRibbon: View {
    let hours: [HourScore]
    var currentHour: Int?
    var selectedHour: Int?
    var barWidth: CGFloat = 26
    var maxHeight: CGFloat = 160
    var minHeight: CGFloat = 40
    var onSelect: ((Int) -> Void)?

    @State private var grown = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(hours) { hour in
                        bar(hour)
                            .id(hour.hour)
                    }
                }
                .padding(.horizontal, 2)
                .padding(.top, 22)
            }
            .frame(height: maxHeight + 52)
            .onAppear {
                withAnimation(.easeOut(duration: 0.01)) { grown = true }
                scrollToNow(proxy)
            }
            .onChange(of: hours.first?.date) { _, _ in scrollToNow(proxy) }
        }
    }

    /// The hour you are in should be on screen without scrolling for it. Waits for the
    /// card's entrance animation to finish so the scroll is not eaten by it.
    private func scrollToNow(_ proxy: ScrollViewProxy) {
        guard let target = currentHour ?? hours.max(by: { $0.score < $1.score })?.hour else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.75) {
            withAnimation(.easeOut(duration: 0.45)) {
                proxy.scrollTo(max(0, target - 2), anchor: .leading)
            }
        }
    }

    private func bar(_ hour: HourScore) -> some View {
        let height = minHeight + CGFloat(min(1, max(0, hour.score))) * (maxHeight - minHeight)
        let isCurrent = currentHour == hour.hour
        let isSelected = selectedHour == hour.hour

        return VStack(spacing: 6) {
            Text("\(Int((hour.score * 100).rounded()))")
                .font(Typo.numeric(10, weight: .bold))
                .foregroundStyle(Palette.anchor.opacity(isSelected || isCurrent ? 0.9 : 0.4))

            RibbonBarShape()
                .fill(hour.level.color)
                .frame(width: barWidth, height: grown ? height : 4)
                .overlay(
                    RibbonBarShape()
                        .strokeBorder(Palette.anchor, lineWidth: isCurrent ? 3 : 0)
                        .frame(width: barWidth, height: grown ? height : 4)
                )
                .overlay(
                    RibbonBarShape()
                        .strokeBorder(Palette.catchMark, lineWidth: isSelected && !isCurrent ? 2.5 : 0)
                        .frame(width: barWidth, height: grown ? height : 4)
                )
                .animation(.spring(response: 0.42, dampingFraction: 0.78)
                    .delay(Double(hour.hour) * 0.02), value: grown)

            Text(String(format: "%02d", hour.hour))
                .font(Typo.numeric(11, weight: isCurrent ? .black : .bold))
                .foregroundStyle(Palette.anchor.opacity(isCurrent ? 1 : 0.55))
        }
        .frame(height: maxHeight + 44, alignment: .bottom)
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.select()
            onSelect?(hour.hour)
        }
    }
}

/// Forty-eight hours of barometer behind you, with the direction called out.
/// This is the single most important number in the app, so it gets its own shape.
struct PressureTrace: View {
    let series: ConditionsSeries?
    var reference: Date = Date()
    var height: CGFloat = 74
    var hoursBack: Double = 48
    var showAxis: Bool = true

    @Environment(\.tideTheme) private var theme

    private var points: [(date: Date, value: Double)] {
        guard let series else { return [] }
        let start = reference.addingTimeInterval(-hoursBack * 3600)
        return series.hours
            .filter { $0.time >= start && $0.time <= reference }
            .compactMap { hour in
                guard let pressure = hour.pressureHpa else { return nil }
                return (hour.time, pressure)
            }
    }

    var direction: PressureDirection? {
        guard let change = series?.pressureChange(at: reference, overHours: 9) else { return nil }
        if change <= -0.7 { return .falling }
        if change >= 0.7 { return .rising }
        return .steady
    }

    var body: some View {
        let values = points
        if values.count < 3 {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 13, weight: .bold))
                Text("No pressure history yet.")
                    .font(Typo.caption)
            }
            .foregroundStyle(theme.muted)
            .frame(height: height, alignment: .leading)
        } else {
            let low = values.map { $0.value }.min() ?? 0
            let high = values.map { $0.value }.max() ?? 1
            let span = max(1.5, high - low)
            let tint = direction?.color ?? Palette.teal

            VStack(alignment: .leading, spacing: 4) {
                Canvas { context, size in
                    var line = Path()
                    for (index, point) in values.enumerated() {
                        let x = size.width * CGFloat(index) / CGFloat(max(1, values.count - 1))
                        let y = size.height * (1 - CGFloat((point.value - low) / span)) * 0.86 + size.height * 0.07
                        if index == 0 { line.move(to: CGPoint(x: x, y: y)) }
                        else { line.addLine(to: CGPoint(x: x, y: y)) }
                    }
                    context.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))

                    if let last = line.currentPoint {
                        let dot = Path(ellipseIn: CGRect(x: last.x - 4, y: last.y - 4, width: 8, height: 8))
                        context.fill(dot, with: .color(tint))
                    }
                }
                .frame(height: height)

                if showAxis {
                    HStack {
                        Text("\(Fmt.zero(low)) hPa")
                        Spacer()
                        Text("48 h")
                        Spacer()
                        Text("\(Fmt.zero(high)) hPa")
                    }
                    .font(Typo.numeric(10, weight: .semibold))
                    .foregroundStyle(theme.muted)
                }
            }
        }
    }
}

/// One line of pressure for Home: which way, how far, where it is now.
struct PressureTrendLine: View {
    let series: ConditionsSeries?
    var reference: Date = Date()

    @Environment(\.tideTheme) private var theme

    var body: some View {
        let change = series?.pressureChange(at: reference, overHours: 9)
        let now = series?.pressure(at: reference)

        HStack(spacing: 12) {
            if let change, let now {
                let direction: PressureDirection = change <= -0.7 ? .falling : (change >= 0.7 ? .rising : .steady)
                Image(systemName: direction.arrow)
                    .font(.system(size: 15, weight: .black))
                    .foregroundStyle(direction.color)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(direction.title.uppercased()) · \(Fmt.signed(change)) hPa in 9 h")
                        .font(Typo.numeric(13, weight: .bold))
                        .foregroundStyle(theme.ink)
                    Text("Now \(Fmt.zero(now)) hPa")
                        .font(Typo.caption)
                        .foregroundStyle(theme.muted)
                }
            } else {
                Image(systemName: "wifi.slash")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(theme.muted)
                Text("No pressure data yet for this spot.")
                    .font(Typo.caption)
                    .foregroundStyle(theme.muted)
            }
            Spacer(minLength: 8)
        }
    }
}

/// Catches by hour of the day. Used for one spot and for the whole record.
struct HourHistogram: View {
    let counts: [Int: Int]
    var tint: Color = Palette.catchMark
    var height: CGFloat = 90

    @Environment(\.tideTheme) private var theme

    var body: some View {
        let peak = max(1, counts.values.max() ?? 1)
        VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(0..<24, id: \.self) { hour in
                    let count = counts[hour] ?? 0
                    RoundedRectangle(cornerRadius: 2)
                        .fill(count > 0 ? tint : theme.line.opacity(0.12))
                        .frame(maxWidth: .infinity)
                        .frame(height: max(3, CGFloat(count) / CGFloat(peak) * height))
                }
            }
            .frame(height: height, alignment: .bottom)

            HStack(spacing: 0) {
                ForEach([0, 6, 12, 18], id: \.self) { hour in
                    Text(String(format: "%02d", hour))
                        .font(Typo.numeric(10, weight: .bold))
                        .foregroundStyle(theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

/// Small bars used on the map callout and in lists where the full ribbon does not fit.
struct MiniRibbon: View {
    let hours: [HourScore]
    var height: CGFloat = 28

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(hours) { hour in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(hour.level.color)
                    .frame(height: max(3, CGFloat(hour.score) * height))
            }
        }
        .frame(height: height, alignment: .bottom)
    }
}
