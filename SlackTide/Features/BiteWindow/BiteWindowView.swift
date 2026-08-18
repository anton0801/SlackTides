import SwiftUI

struct BiteWindowView: View {
    let spotID: UUID
    let day: Date

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var conditions: ConditionsCoordinator
    @Environment(\.dismiss) private var dismiss

    @State private var selectedDay: Date
    @State private var selectedHour: Int?
    @State private var result: BiteWindowResult?
    @State private var isLoading = false
    @State private var failure: String?

    init(spotID: UUID, day: Date) {
        self.spotID = spotID
        self.day = day
        _selectedDay = State(initialValue: Calendar.current.startOfDay(for: day))
    }

    private var spot: Spot? { store.spot(spotID) }

    private var currentHour: Int? {
        Calendar.current.isDateInToday(selectedDay)
            ? Calendar.current.component(.hour, from: Date())
            : nil
    }

    var body: some View {
        Group {
            if let spot {
                DetailScaffold(title: "Bite Window", subtitle: spot.name) {
                    dayPicker
                    if let result {
                        headlineCard(result)
                        ribbonCard(result)
                        hourCard(result)
                        reasonsCard(result)
                        sunMoonCard(result)
                        if let events = result.tideEvents {
                            tideCard(events, result: result)
                        }
                        personalCard(result)
                        notesCard(result)
                        actions(spot, result: result)
                    } else if isLoading {
                        LoadingCard(message: "Working out the window…")
                    } else if let failure {
                        ErrorCard(title: "Could not load conditions", message: failure) {
                            Task { await load(force: true) }
                        }
                    }
                }
            } else {
                DetailScaffold(title: "Bite Window") {
                    ErrorCard(title: "Gone", message: "This spot no longer exists.", retryTitle: "Back") {
                        dismiss()
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
        .onChange(of: selectedDay) { _, _ in rebuild() }
        .onChange(of: conditions.revision) { _, _ in rebuild() }
    }

    // MARK: Day strip

    private var dayPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(-1...3, id: \.self) { offset in
                    let date = Calendar.current.startOfDay(
                        for: Calendar.current.date(byAdding: .day, value: offset, to: Date()) ?? Date()
                    )
                    Chip(title: Fmt.relativeDay(date),
                         isActive: Calendar.current.isDate(date, inSameDayAs: selectedDay)) {
                        selectedDay = date
                        selectedHour = nil
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    // MARK: Cards

    private func headlineCard(_ result: BiteWindowResult) -> some View {
        WaveCard(accent: result.dayLevel.color) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(result.headline)
                            .font(Typo.cardTitle)
                            .foregroundStyle(Palette.anchor)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(result.verdict)
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor.opacity(0.78))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 8)
                    VStack(spacing: 2) {
                        Text("\(Int((result.dayScore * 100).rounded()))")
                            .font(Typo.numeric(34, weight: .black))
                            .foregroundStyle(result.dayLevel.color)
                        Text(result.dayLevel.label.uppercased())
                            .font(Typo.small).tracking(1)
                            .foregroundStyle(Palette.anchor.opacity(0.5))
                    }
                }

                if result.windows.count > 1 {
                    WaveDivider()
                    ForEach(result.windows.dropFirst().prefix(2)) { window in
                        Text("Also \(Fmt.span(window.start, window.end)) · peak \(Fmt.clock(window.peak))")
                            .font(Typo.numeric(13, weight: .bold))
                            .foregroundStyle(Palette.anchor.opacity(0.7))
                    }
                }

                Text(BiteWindowResult.disclaimer)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.coral)
                    .padding(.top, 2)
            }
        }
    }

    private func ribbonCard(_ result: BiteWindowResult) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Hour by Hour", trailing: Fmt.relativeDay(selectedDay))
            WaveCard {
                HourRibbon(hours: result.hours,
                           currentHour: currentHour,
                           selectedHour: selectedHour) { hour in
                    selectedHour = selectedHour == hour ? nil : hour
                }
            }
        }
    }

    @ViewBuilder
    private func hourCard(_ result: BiteWindowResult) -> some View {
        if let hour = selectedHour, let scored = result.hour(hour) {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(String(format: "%02d:00", hour), trailing: scored.level.label)
                WaveCard(accent: scored.level.color) {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(scored.factors) { factor in
                            factorRow(factor)
                        }
                    }
                }
            }
        }
    }

    private func factorRow(_ factor: FactorScore) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(factor.kind.title.uppercased())
                    .font(Typo.small).tracking(1.1)
                    .foregroundStyle(factor.kind.color)
                Spacer()
                if let score = factor.score {
                    Text("\(Int((score * 100).rounded()))")
                        .font(Typo.numeric(13, weight: .black))
                        .foregroundStyle(Palette.anchor.opacity(0.75))
                } else {
                    Text("NO DATA")
                        .font(Typo.small).tracking(1)
                        .foregroundStyle(Palette.coral)
                }
            }
            if let score = factor.score {
                LevelMeter(value: score, color: factor.kind.color, height: 8)
            }
            Text(factor.reason)
                .font(Typo.body)
                .foregroundStyle(Palette.anchor.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func reasonsCard(_ result: BiteWindowResult) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Why", trailing: "at the peak")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(result.explanation, id: \.self) { line in
                        Text(line)
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor.opacity(0.86))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func sunMoonCard(_ result: BiteWindowResult) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Sun and Moon", trailing: "worked out on the device")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    if let sunrise = result.astro.sunrise {
                        KeyValueRow(key: "Sunrise", value: Fmt.clock(sunrise), monospaced: true)
                    }
                    if let sunset = result.astro.sunset {
                        KeyValueRow(key: "Sunset", value: Fmt.clock(sunset), monospaced: true)
                    }
                    KeyValueRow(key: "Moon",
                                value: "\(result.astro.phase.name), \(Fmt.zero(result.astro.phase.illumination * 100))%")
                    if let overhead = result.astro.moonOverhead {
                        KeyValueRow(key: "Moon overhead", value: Fmt.clock(overhead), monospaced: true)
                    }
                    if let underfoot = result.astro.moonUnderfoot {
                        KeyValueRow(key: "Moon underfoot", value: Fmt.clock(underfoot), monospaced: true)
                    }
                    ForEach(Array(result.astro.majorPeriods.enumerated()), id: \.offset) { _, period in
                        KeyValueRow(key: "Major period",
                                    value: Fmt.span(period.start, period.end),
                                    valueColor: Palette.coral, monospaced: true)
                    }
                    ForEach(Array(result.astro.minorPeriods.enumerated()), id: \.offset) { _, period in
                        KeyValueRow(key: "Minor period",
                                    value: Fmt.span(period.start, period.end),
                                    valueColor: Palette.sun, monospaced: true)
                    }
                }
            }
        }
    }

    private func tideCard(_ events: [TideEvent], result: BiteWindowResult) -> some View {
        let dayEvents = events.filter {
            Calendar.current.isDate($0.time, inSameDayAs: selectedDay)
        }
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Tide")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    if dayEvents.isEmpty {
                        Text("No tide events fall inside this day.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.7))
                    } else {
                        ForEach(dayEvents) { event in
                            KeyValueRow(key: "\(event.title) water",
                                        value: Fmt.clock(event.time),
                                        valueColor: event.isHigh ? Palette.teal : Palette.silt,
                                        monospaced: true)
                        }
                    }
                    Text("Worked out on the device from the moon and this spot's lunitidal interval. It is not an official tide table.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private func personalCard(_ result: BiteWindowResult) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Your Own Record")
            WaveCard(accent: result.personalStatements.isEmpty ? nil : Palette.teal) {
                VStack(alignment: .leading, spacing: 8) {
                    if let note = result.personalNote {
                        Text(note)
                            .font(Typo.bodyBold)
                            .foregroundStyle(result.personalStatements.isEmpty ? Palette.anchor : Palette.teal)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(result.personalStatements, id: \.self) { line in
                        Text(line)
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor.opacity(0.85))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    NavigationLink(value: Route.spotStats(spotID)) {
                        Text("THE WHOLE RECORD")
                            .font(Typo.small).tracking(1.2)
                            .foregroundStyle(Palette.teal)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func notesCard(_ result: BiteWindowResult) -> some View {
        if !result.dataNotes.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader("What This Is Built On")
                WaveCard {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(result.dataNotes, id: \.self) { note in
                            NoteLine(text: note)
                        }
                        if let age = result.seriesAge {
                            NoteLine(text: "Weather data updated \(age).")
                        }
                    }
                }
            }
        }
    }

    private func actions(_ spot: Spot, result: BiteWindowResult) -> some View {
        VStack(spacing: 12) {
            PrimaryButton(title: "Refresh Conditions") {
                Task { await load(force: true) }
            }
            HStack(spacing: 12) {
                NavigationLink(value: Route.weather(spot.id)) {
                    SecondaryLinkLabel(title: "Weather")
                }
                NavigationLink(value: Route.spot(spot.id)) {
                    SecondaryLinkLabel(title: "The Spot")
                }
            }
        }
        .padding(.top, 4)
    }

    // MARK: Loading

    private func load(force: Bool = false) async {
        guard let spot else { return }
        isLoading = true
        failure = nil
        rebuild()
        await conditions.ensureFresh(spot: spot, allowNetwork: store.settings.allowNetwork, force: force)
        if case .failed(let message) = conditions.status(for: spot.id), conditions.cached(for: spot.id) == nil {
            failure = message
        }
        rebuild()
        isLoading = false
    }

    private func rebuild() {
        guard let spot else { return }
        result = conditions.window(for: spot, day: selectedDay, store: store)
    }
}
