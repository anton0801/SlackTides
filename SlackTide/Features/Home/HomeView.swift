import SwiftUI

struct HomeView: View {
    let switchTab: (AppTab) -> Void

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var conditions: ConditionsCoordinator

    @State private var windows: [UUID: BiteWindowResult] = [:]
    @State private var ribbonSpotID: UUID?
    @State private var selectedHour: Int?
    @State private var showSpotEditor = false
    @State private var showHowItWorks = false
    @State private var isLoading = false

    private var today: Date { Calendar.current.startOfDay(for: Date()) }
    private var currentHour: Int { Calendar.current.component(.hour, from: Date()) }

    private var rankedSpots: [(spot: Spot, result: BiteWindowResult)] {
        store.activeSpots.compactMap { spot in
            guard let result = windows[spot.id] else { return nil }
            return (spot, result)
        }
        .sorted { $0.result.dayScore > $1.result.dayScore }
    }

    private var ribbonPair: (spot: Spot, result: BiteWindowResult)? {
        if let ribbonSpotID, let pair = rankedSpots.first(where: { $0.spot.id == ribbonSpotID }) {
            return pair
        }
        return rankedSpots.first
    }

    var body: some View {
        NavigationStack {
            ScreenScaffold(title: "Today's\nWindow",
                           subtitle: Fmt.fullDate(Date())) {
                if store.activeSpots.isEmpty {
                    emptyState
                } else {
                    content
                }
            }
            .appRoutes()
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $showSpotEditor) {
            SpotEditorView(existing: nil) { saved in
                store.upsert(spot: saved)
                Task { await load(force: true) }
            }
        }
        .sheet(isPresented: $showHowItWorks) {
            HowTheWindowWorksView()
        }
        .task { await load() }
        .onChange(of: conditions.revision) { _, _ in rebuild() }
        .onChange(of: store.data.spots.count) { _, _ in
            Task { await load() }
        }
        .onChange(of: store.wantsFirstSpotEditor) { _, wants in
            if wants {
                store.wantsFirstSpotEditor = false
                showSpotEditor = true
            }
        }
        .onAppear {
            if store.wantsFirstSpotEditor {
                store.wantsFirstSpotEditor = false
                showSpotEditor = true
            }
        }
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 16) {
            EmptyStateCard(
                title: "No Spots Yet",
                message: "Add a spot and the app starts working out when it is worth going there.",
                primaryTitle: "Add a Spot",
                primaryAction: { showSpotEditor = true },
                secondaryTitle: "How the Window Works",
                secondaryAction: { showHowItWorks = true }
            )
        }
    }

    // MARK: Filled

    @ViewBuilder
    private var content: some View {
        if isLoading && windows.isEmpty {
            LoadingCard(message: "Working out today's window…")
        }

        if let pair = ribbonPair {
            ribbonCard(pair)
            bestSpotCard(pair)
        }

        pressureCard
        nextTripCard
        nextStepCard
        recentCatchesCard
        neverFishedCard

        Text(BiteWindowResult.disclaimer)
            .font(Typo.caption)
            .foregroundStyle(Palette.anchor.opacity(0.55))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
    }

    private func ribbonCard(_ pair: (spot: Spot, result: BiteWindowResult)) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if rankedSpots.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(rankedSpots, id: \.spot.id) { entry in
                            Chip(title: entry.spot.name,
                                 isActive: entry.spot.id == pair.spot.id) {
                                ribbonSpotID = entry.spot.id
                                selectedHour = nil
                            }
                        }
                    }
                    .padding(.horizontal, 2)
                }
            }

            WaveCard {
                VStack(alignment: .leading, spacing: 6) {
                    SectionHeader("Today's Window", trailing: pair.spot.name)

                    Text(pair.result.headline)
                        .font(Typo.cardTitle)
                        .foregroundStyle(Palette.anchor)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(pair.result.verdict)
                        .font(Typo.body)
                        .foregroundStyle(Palette.anchor.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)

                    HourRibbon(hours: pair.result.hours,
                               currentHour: currentHour,
                               selectedHour: selectedHour) { hour in
                        selectedHour = selectedHour == hour ? nil : hour
                    }

                    if let hour = selectedHour, let scored = pair.result.hour(hour) {
                        VStack(alignment: .leading, spacing: 6) {
                            WaveDivider()
                            Text(String(format: "%02d:00 — %@", hour, scored.level.label))
                                .font(Typo.numeric(14, weight: .black))
                                .foregroundStyle(scored.level.color)
                            ForEach(scored.factors.filter { $0.score != nil }.prefix(3)) { factor in
                                NoteLine(text: factor.reason)
                            }
                        }
                    }

                    NavigationLink(value: Route.window(pair.spot.id, today)) {
                        HStack(spacing: 6) {
                            Text("OPEN THE FULL WINDOW")
                                .font(Typo.small)
                                .tracking(1.2)
                            Image(systemName: "arrow.right")
                                .font(.system(size: 11, weight: .black))
                        }
                        .foregroundStyle(Palette.teal)
                        .padding(.top, 4)
                    }
                }
            }
            .background(alignment: .topTrailing) {
                SlotAccent(asset: "slot-fish", size: 92, opacity: 0.18)
                    .offset(x: 14, y: -18)
            }
        }
    }

    private func bestSpotCard(_ pair: (spot: Spot, result: BiteWindowResult)) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Best Spot Today")
            RouteCard(route: .spot(pair.spot.id)) {
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(pair.spot.name)
                            .font(Typo.cardTitle)
                            .foregroundStyle(Palette.anchor)
                        Text(pair.result.verdict)
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor.opacity(0.75))
                            .fixedSize(horizontal: false, vertical: true)
                        if let note = pair.result.personalNote {
                            Text(note)
                                .font(Typo.caption)
                                .foregroundStyle(Palette.teal)
                        }
                        TagPill(text: pair.result.dayLevel.label, color: pair.result.dayLevel.color)
                            .padding(.top, 2)
                    }
                    Spacer(minLength: 0)
                    RatingBubble(value: store.spotRating(pair.spot.id))
                }
            }
            .background(alignment: .bottomTrailing) {
                SlotAccent(asset: "slot-anchor", size: 76, opacity: 0.14)
                    .offset(x: 12, y: 12)
            }
        }
    }

    private var pressureCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Pressure Trend")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    PressureTrendLine(series: ribbonPair.flatMap { conditions.cached(for: $0.spot.id) })
                    if let pair = ribbonPair {
                        PressureTrace(series: conditions.cached(for: pair.spot.id), height: 56, showAxis: false)
                        NavigationLink(value: Route.weather(pair.spot.id)) {
                            Text("WEATHER AND WATER")
                                .font(Typo.small)
                                .tracking(1.2)
                                .foregroundStyle(Palette.teal)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var nextTripCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Next Trip")
            if let trip = store.nextTrip {
                RouteCard(route: .trip(trip.id)) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(trip.name)
                            .font(Typo.cardTitle)
                            .foregroundStyle(Palette.anchor)
                        Text("\(Fmt.relativeDay(trip.date)) · \(Fmt.clock(trip.startTime)) · \(spotNames(trip))")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.7))
                        if let leave = trip.logistics.leaveAt {
                            Text("Leave at \(Fmt.clock(leave))")
                                .font(Typo.numeric(15, weight: .bold))
                                .foregroundStyle(Palette.coral)
                        }
                    }
                }
            } else {
                WaveCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Nothing planned.")
                            .font(Typo.bodyBold)
                            .foregroundStyle(Palette.anchor)
                        Text("A trip carries the logistics, the kit and the leave-at time worked back from the window.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.7))
                            .fixedSize(horizontal: false, vertical: true)
                        SecondaryButton(title: "Plan a Trip") { switchTab(.trips) }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var nextStepCard: some View {
        if let step = nextStep {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader("Next Step")
                WaveCard(accent: Palette.coral) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(step.title)
                            .font(Typo.cardTitle)
                            .foregroundStyle(Palette.anchor)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(step.detail)
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor.opacity(0.75))
                            .fixedSize(horizontal: false, vertical: true)
                        step.action
                    }
                }
            }
        }
    }

    private struct NextStep {
        let title: String
        let detail: String
        let action: AnyView
    }

    private var nextStep: NextStep? {
        // Gear not packed for the next trip.
        if let trip = store.nextTrip, trip.gearItemIDs.isEmpty && trip.kitIDs.isEmpty {
            return NextStep(
                title: "Gear Not Packed for \(Fmt.weekdayLong(trip.date))",
                detail: "\(trip.name) has no kit against it yet. The app checks what you pick against the conditions for that day.",
                action: AnyView(
                    NavigationLink(value: Route.trip(trip.id)) {
                        Text("OPEN THE TRIP")
                            .font(Typo.small).tracking(1.2)
                            .foregroundStyle(Palette.coral)
                    }
                )
            )
        }

        // A finished trip with nothing written down.
        if let trip = store.completedTrips.first(where: { $0.recap == nil }) {
            let spotName = store.spot(trip.primarySpotID)?.name ?? "the water"
            return NextStep(
                title: "Log What Happened at \(spotName)",
                detail: "The recap is what turns a trip into data. Without it the app cannot tell whether its own call was right.",
                action: AnyView(
                    NavigationLink(value: Route.recap(trip.id)) {
                        Text("WRITE THE RECAP")
                            .font(Typo.small).tracking(1.2)
                            .foregroundStyle(Palette.coral)
                    }
                )
            )
        }

        // A spot with no record at all.
        if let spot = store.spotsNeverFished.first {
            return NextStep(
                title: "This Spot Has No Data Yet",
                detail: "\(spot.name) has never been fished in the app, so its window is the general model. One trip changes that.",
                action: AnyView(
                    NavigationLink(value: Route.spot(spot.id)) {
                        Text("OPEN THE SPOT")
                            .font(Typo.small).tracking(1.2)
                            .foregroundStyle(Palette.coral)
                    }
                )
            )
        }

        if !store.consumablesNeedingRefill.isEmpty {
            let items = store.consumablesNeedingRefill.prefix(3).map { $0.name }.joined(separator: ", ")
            return NextStep(
                title: "Consumables Running Low",
                detail: "\(items) — at or below the level you set to reorder.",
                action: AnyView(
                    NavigationLink(value: Route.gearCategory(.consumables)) {
                        Text("OPEN CONSUMABLES")
                            .font(Typo.small).tracking(1.2)
                            .foregroundStyle(Palette.coral)
                    }
                )
            )
        }

        return nil
    }

    @ViewBuilder
    private var recentCatchesCard: some View {
        let recent = Array(store.recentCatches.prefix(3))
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader("Recent Catches", trailing: "\(store.data.catches.count) total")
                ForEach(recent) { record in
                    RouteCard(route: .catchDetail(record.id), accent: Palette.catchMark) {
                        HStack(spacing: 12) {
                            Circle()
                                .fill(Palette.catchMark)
                                .frame(width: 12, height: 12)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(record.species)
                                    .font(Typo.bodyBold)
                                    .foregroundStyle(Palette.anchor)
                                Text([store.spot(record.spotID)?.name,
                                      Fmt.relativeDay(record.time),
                                      Fmt.clock(record.time),
                                      record.sizeText]
                                    .compactMap { $0 }
                                    .joined(separator: " · "))
                                    .font(Typo.caption)
                                    .foregroundStyle(Palette.anchor.opacity(0.65))
                            }
                            Spacer(minLength: 0)
                            if record.released {
                                TagPill(text: "Released", color: Palette.teal)
                            }
                        }
                    }
                }
                NavigationLink(value: Route.allCatches) {
                    Text("ALL CATCHES")
                        .font(Typo.small).tracking(1.2)
                        .foregroundStyle(Palette.teal)
                }
            }
        }
    }

    @ViewBuilder
    private var neverFishedCard: some View {
        let never = store.spotsNeverFished
        if !never.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader("Spots Not Visited", trailing: "\(never.count)")
                WaveCard {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(never.prefix(4)) { spot in
                            NavigationLink(value: Route.spot(spot.id)) {
                                HStack {
                                    Text(spot.name)
                                        .font(Typo.bodyBold)
                                        .foregroundStyle(Palette.anchor)
                                    Spacer()
                                    if let result = windows[spot.id] {
                                        Text(result.dayLevel.label.uppercased())
                                            .font(Typo.small).tracking(1)
                                            .foregroundStyle(result.dayLevel.color)
                                    }
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(Palette.anchor.opacity(0.35))
                                }
                            }
                            if spot.id != never.prefix(4).last?.id { WaveDivider() }
                        }
                    }
                }
            }
        }
    }

    private func spotNames(_ trip: Trip) -> String {
        let names = trip.spotIDs.compactMap { store.spot($0)?.name }
        return names.isEmpty ? "No spot yet" : names.joined(separator: ", ")
    }

    // MARK: Loading

    private func load(force: Bool = false) async {
        isLoading = true
        rebuild()
        for spot in store.activeSpots.prefix(10) {
            await conditions.ensureFresh(spot: spot,
                                         allowNetwork: store.settings.allowNetwork,
                                         force: force)
        }
        rebuild()
        isLoading = false
    }

    private func rebuild() {
        var built: [UUID: BiteWindowResult] = [:]
        for spot in store.activeSpots.prefix(10) {
            built[spot.id] = conditions.window(for: spot, day: today, store: store)
        }
        windows = built
        if ribbonSpotID == nil || windows[ribbonSpotID!] == nil {
            ribbonSpotID = rankedSpots.first?.spot.id
        }
    }
}

// MARK: - How the window works

struct HowTheWindowWorksView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .bottom) {
            TideBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    OutlineTitle(text: "How the\nWindow Works", size: 30)
                        .padding(.top, 20)

                    Text("The app scores every ten minutes of the day out of the six things below, then reads the windows off that curve. Nothing here is a secret and every factor can be switched off in Settings.")
                        .font(Typo.body)
                        .foregroundStyle(Palette.anchor.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)

                    ForEach(FactorKind.allCases) { factor in
                        WaveCard(accent: factor.color) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(factor.title.uppercased())
                                        .font(Typo.section).tracking(1.4)
                                        .foregroundStyle(factor.color)
                                    Spacer()
                                    Text("\(Int(factor.defaultWeight * 100))%")
                                        .font(Typo.numeric(14, weight: .black))
                                        .foregroundStyle(Palette.anchor.opacity(0.6))
                                }
                                Text(factor.oneLiner)
                                    .font(Typo.body)
                                    .foregroundStyle(Palette.anchor.opacity(0.8))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }

                    WaveCard(accent: Palette.teal) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("AND THEN YOUR OWN RECORD")
                                .font(Typo.section).tracking(1.4)
                                .foregroundStyle(Palette.teal)
                            Text("Every catch stores the conditions it came in, and so does every outing that produced nothing. Once a spot has a few trips behind it, the app weights that spot's window with what has actually worked there and says so on the screen. Until then it tells you plainly that it is running the general model.")
                                .font(Typo.body)
                                .foregroundStyle(Palette.anchor.opacity(0.8))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    Text(BiteWindowResult.disclaimer)
                        .font(Typo.bodyBold)
                        .foregroundStyle(Palette.coral)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 110)
            }

            PrimaryButton(title: "Got It") { dismiss() }
                .padding(.horizontal, 20)
                .padding(.bottom, 18)
        }
    }
}
