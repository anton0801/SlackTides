import SwiftUI
import MapKit

struct SpotDetailView: View {
    let spotID: UUID

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var conditions: ConditionsCoordinator
    @Environment(\.dismiss) private var dismiss

    @State private var showEditor = false
    @State private var showCatchEditor = false
    @State private var showTripBuilder = false
    @State private var confirmDelete = false
    @State private var result: BiteWindowResult?
    @State private var isLoading = false

    private var spot: Spot? { store.spot(spotID) }
    private var today: Date { Calendar.current.startOfDay(for: Date()) }

    var body: some View {
        Group {
            if let spot {
                DetailScaffold(title: spot.name, subtitle: subtitle(spot)) {
                    header(spot)
                    windowCard(spot)
                    worksHereCard(spot)
                    factsCard(spot)
                    notesCard(spot)
                    regulationsCard(spot)
                    actions(spot)
                }
            } else {
                DetailScaffold(title: "Spot") {
                    ErrorCard(title: "Gone",
                              message: "This spot is no longer here. It was probably deleted from another screen.",
                              retryTitle: "Back") { dismiss() }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showEditor) {
            if let spot {
                SpotEditorView(existing: spot) { saved in
                    store.upsert(spot: saved)
                    Task { await load(force: true) }
                }
            }
        }
        .sheet(isPresented: $showCatchEditor) {
            if let spot {
                CatchEditorView(existing: nil, spotID: spot.id, tripID: nil, sessionID: nil)
            }
        }
        .sheet(isPresented: $showTripBuilder) {
            if let spot {
                TripBuilderView(existing: nil, presetSpotID: spot.id)
            }
        }
        .alert("Delete this spot?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                store.deleteSpot(spotID)
                dismiss()
            }
        } message: {
            let catches = store.catches(atSpot: spotID).count
            Text(catches == 0
                 ? "This removes the spot and its notes. It cannot be undone."
                 : "This removes the spot, its \(catches) logged \(catches == 1 ? "catch" : "catches") and their conditions. It cannot be undone. Archiving keeps the record instead.")
        }
        .task { await load() }
        .onChange(of: conditions.revision) { _, _ in rebuild() }
    }

    private func subtitle(_ spot: Spot) -> String {
        [spot.waterType.title, spot.access.title,
         spot.distanceKm.map { "\(Fmt.one($0)) km from home" }]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    // MARK: Header

    private func header(_ spot: Spot) -> some View {
        WaveCard {
            ZStack(alignment: .topLeading) {
                Bathymetry(rings: 6, seed: abs(spot.id.hashValue % 30) + 1,
                           color: Palette.anchor, opacity: 0.13,
                           center: UnitPoint(x: 0.8, y: 0.55))
                    .frame(height: 150)

                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("YOUR RATING")
                                .font(Typo.small).tracking(1.2)
                                .foregroundStyle(Palette.anchor.opacity(0.5))
                            Text(store.spotRating(spotID) == nil
                                 ? "No trips here yet"
                                 : "From your own results here")
                                .font(Typo.caption)
                                .foregroundStyle(Palette.anchor.opacity(0.7))
                        }
                        Spacer()
                        RatingBubble(value: store.spotRating(spotID))
                    }

                    HStack(spacing: 22) {
                        stat("Trips", "\(store.visitCount(atSpot: spotID))")
                        stat("Fish", "\(store.catches(atSpot: spotID).count)")
                        stat("Hours", Fmt.zero(store.hoursOnWater(atSpot: spotID)))
                    }
                }
            }
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(Typo.numeric(26, weight: .black))
                .foregroundStyle(Palette.anchor)
            Text(label.uppercased())
                .font(Typo.small).tracking(1)
                .foregroundStyle(Palette.anchor.opacity(0.5))
        }
    }

    // MARK: Today's window

    @ViewBuilder
    private func windowCard(_ spot: Spot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Window Today")
            if isLoading && result == nil {
                LoadingCard(message: "Reading the pressure trace…")
            } else if let result {
                WaveCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(result.headline)
                            .font(Typo.cardTitle)
                            .foregroundStyle(Palette.anchor)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(result.verdict)
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor.opacity(0.75))
                            .fixedSize(horizontal: false, vertical: true)
                        MiniRibbon(hours: result.hours, height: 36)
                        if let note = result.personalNote {
                            Text(note)
                                .font(Typo.caption)
                                .foregroundStyle(Palette.teal)
                        }
                        NavigationLink(value: Route.window(spot.id, today)) {
                            Text("OPEN THE FULL WINDOW")
                                .font(Typo.small).tracking(1.2)
                                .foregroundStyle(Palette.teal)
                                .padding(.top, 2)
                        }
                    }
                }
            } else {
                ErrorCard(title: "No window yet",
                          message: "Nothing has been worked out for this spot yet.",
                          retryTitle: "Try again") {
                    Task { await load(force: true) }
                }
            }
        }
    }

    // MARK: What actually works here

    private func worksHereCard(_ spot: Spot) -> some View {
        let personal = PersonalModel.build(spotID: spotID, store: store)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("What Actually Works Here")
            WaveCard(accent: personal.hasEnoughForStatements ? Palette.teal : nil) {
                VStack(alignment: .leading, spacing: 10) {
                    if personal.hasEnoughForStatements && !personal.statements.isEmpty {
                        ForEach(personal.statements, id: \.self) { line in
                            Text(line)
                                .font(Typo.body)
                                .foregroundStyle(Palette.anchor)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        NavigationLink(value: Route.spotStats(spotID)) {
                            Text("THE WHOLE RECORD")
                                .font(Typo.small).tracking(1.2)
                                .foregroundStyle(Palette.teal)
                                .padding(.top, 2)
                        }
                    } else {
                        Text("Not enough trips here yet. This is the general model.")
                            .font(Typo.bodyBold)
                            .foregroundStyle(Palette.anchor)
                        Text("Log a few sessions with what the conditions were, blanks included, and this turns into a list of what has actually produced on this water.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.7))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // MARK: Facts

    private func factsCard(_ spot: Spot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("The Water")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    KeyValueRow(key: "Water", value: spot.waterType.title)
                    if let depth = spot.depthText {
                        KeyValueRow(key: "Depth", value: depth, monospaced: true)
                    }
                    if let bottom = spot.bottom {
                        KeyValueRow(key: "Bottom", value: bottom.title)
                    }
                    if !spot.structures.isEmpty {
                        KeyValueRow(key: "Structure",
                                    value: spot.structures.map { $0.title }.sorted().joined(separator: ", "))
                    }
                    if !spot.species.isEmpty {
                        KeyValueRow(key: "Species", value: spot.species.joined(separator: ", "))
                    }
                    if !spot.bestWinds.isEmpty {
                        KeyValueRow(key: "Winds that work",
                                    value: spot.bestWinds.map { $0.title }.sorted().joined(separator: ", "))
                    }
                    if spot.waterType.usesTide {
                        KeyValueRow(key: "Lunitidal interval",
                                    value: spot.lunitidalIntervalMinutes.map { Fmt.duration(minutes: $0) } ?? "Not set",
                                    valueColor: spot.lunitidalIntervalMinutes == nil ? Palette.coral : nil,
                                    monospaced: true)
                    }
                    KeyValueRow(key: "Position",
                                value: String(format: "%.4f, %.4f", spot.latitude, spot.longitude),
                                monospaced: true)
                }
            }
        }
    }

    @ViewBuilder
    private func notesCard(_ spot: Spot) -> some View {
        if !spot.notes.trimmed.isEmpty || !spot.accessNotes.trimmed.isEmpty
            || !spot.bestConditionsNote.trimmed.isEmpty || !spot.photoIDs.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader("Notes")
                WaveCard {
                    VStack(alignment: .leading, spacing: 12) {
                        if !spot.accessNotes.trimmed.isEmpty {
                            labelled("Access", spot.accessNotes)
                        }
                        if !spot.bestConditionsNote.trimmed.isEmpty {
                            labelled("Best known conditions", spot.bestConditionsNote)
                        }
                        if !spot.notes.trimmed.isEmpty {
                            labelled("Notes", spot.notes)
                        }
                        PhotoRow(photoIDs: spot.photoIDs)
                    }
                }
            }
        }
    }

    private func labelled(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(Typo.small).tracking(1.1)
                .foregroundStyle(Palette.anchor.opacity(0.5))
            Text(body)
                .font(Typo.body)
                .foregroundStyle(Palette.anchor.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func regulationsCard(_ spot: Spot) -> some View {
        let rules = store.regulations(forSpot: spot.id)
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Rules")
            WaveCard(accent: rules.contains(where: { $0.expired || $0.expiresSoon }) ? Palette.coral : nil) {
                VStack(alignment: .leading, spacing: 10) {
                    if rules.isEmpty {
                        Text("Nothing recorded for this water.")
                            .font(Typo.bodyBold)
                            .foregroundStyle(Palette.anchor)
                    } else {
                        ForEach(rules) { rule in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(rule.water)
                                    .font(Typo.bodyBold)
                                    .foregroundStyle(Palette.anchor)
                                if let until = rule.validUntil {
                                    Text("Licence valid until \(Fmt.dayMonth(until))")
                                        .font(Typo.caption)
                                        .foregroundStyle(rule.expired ? Palette.coral : Palette.anchor.opacity(0.7))
                                }
                                Text("You confirmed this on \(Fmt.dayMonth(rule.confirmedOn))")
                                    .font(Typo.caption)
                                    .foregroundStyle(Palette.anchor.opacity(0.55))
                            }
                        }
                    }
                    Text("Fishing rules differ by water, by season and by species, and they change. This app stores what you checked and when. It does not tell you what is legal.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                    NavigationLink(value: Route.regulations) {
                        Text("OPEN RULES")
                            .font(Typo.small).tracking(1.2)
                            .foregroundStyle(Palette.teal)
                    }
                }
            }
        }
    }

    // MARK: Actions

    private func actions(_ spot: Spot) -> some View {
        VStack(spacing: 12) {
            PrimaryButton(title: store.activeSession == nil ? "Start a Session Here" : "Session Already Running",
                          enabled: store.activeSession == nil) {
                startSession(spot)
            }
            HStack(spacing: 12) {
                SecondaryButton(title: "Log a Catch") { showCatchEditor = true }
                SecondaryButton(title: "Plan a Trip") { showTripBuilder = true }
            }
            HStack(spacing: 12) {
                NavigationLink(value: Route.weather(spot.id)) {
                    SecondaryLinkLabel(title: "Weather")
                }
                SecondaryButton(title: "Edit") { showEditor = true }
            }
            HStack(spacing: 12) {
                SecondaryButton(title: spot.archived ? "Unarchive" : "Archive", tint: Palette.silt) {
                    store.setArchived(!spot.archived, spotID: spot.id)
                }
                SecondaryButton(title: "Delete", tint: Palette.coral) { confirmDelete = true }
            }
        }
        .padding(.top, 4)
    }

    private func startSession(_ spot: Spot) {
        let window = result ?? conditions.window(for: spot, day: Date(), store: store)
        let session = store.startSession(
            spotID: spot.id,
            tripID: store.nextTrip.flatMap { $0.spotIDs.contains(spot.id) ? $0.id : nil },
            windowEndsAt: window.windows.first?.end,
            predictedWindow: window.headline,
            predictedPeakHour: window.bestHour?.hour
        )
        var updated = session
        updated.startSnapshot = conditions.snapshot(for: spot, store: store)
        store.updateSession(updated)
        Haptics.success()
    }

    // MARK: Loading

    private func load(force: Bool = false) async {
        guard let spot else { return }
        isLoading = true
        rebuild()
        await conditions.ensureFresh(spot: spot, allowNetwork: store.settings.allowNetwork, force: force)
        rebuild()
        isLoading = false
    }

    private func rebuild() {
        guard let spot else { return }
        result = conditions.window(for: spot, day: today, store: store)
    }
}

// MARK: - The whole record for one spot

struct SpotStatsView: View {
    let spotID: UUID

    @EnvironmentObject private var store: AppStore

    var body: some View {
        let spot = store.spot(spotID)
        let personal = PersonalModel.build(spotID: spotID, store: store)
        let catches = store.catches(atSpot: spotID)

        DetailScaffold(title: "What Works Here",
                       subtitle: spot?.name) {
            if personal.visits == 0 && catches.isEmpty {
                EmptyStateCard(title: "Nothing Logged Yet",
                               message: "Once you have fished here and written down what happened, this screen fills with your own record — including the conditions that produced nothing.")
            } else {
                summaryCard(personal, catches: catches)
                if !personal.statements.isEmpty {
                    statementsCard(personal)
                }
                hourCard(personal)
                pressureCard(personal)
                windCard(personal)
                blanksCard(personal, catches: catches)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func summaryCard(_ personal: PersonalModel, catches: [CatchRecord]) -> some View {
        WaveCard {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader("The Numbers")
                HStack(spacing: 20) {
                    stat("\(personal.visits)", "Trips")
                    stat("\(catches.count)", "Fish")
                    stat(Fmt.zero(store.hoursOnWater(atSpot: spotID)), "Hours")
                    stat("\(Int((personal.confidence * 100).rounded()))%", "Weight")
                }
                Text(personal.confidence > 0
                     ? "Your own record carries \(Int((personal.blend * 100).rounded()))% of this spot's window."
                     : "Three trips here and the app starts weighting the window with your own results.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.anchor.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(Typo.numeric(22, weight: .black))
                .foregroundStyle(Palette.anchor)
            Text(label.uppercased())
                .font(Typo.small).tracking(1)
                .foregroundStyle(Palette.anchor.opacity(0.5))
        }
    }

    private func statementsCard(_ personal: PersonalModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("In Plain Words")
            WaveCard(accent: Palette.teal) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(personal.statements, id: \.self) { line in
                        Text(line)
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func hourCard(_ personal: PersonalModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Fish by Hour")
            WaveCard {
                if personal.hourHistogram.isEmpty {
                    Text("No catches logged here yet.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.7))
                } else {
                    HourHistogram(counts: personal.hourHistogram, height: 90)
                }
            }
        }
    }

    private func pressureCard(_ personal: PersonalModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Fish by Pressure Trend")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    bar("Falling", personal.fallingPressureCatches, Palette.coral, personal)
                    bar("Steady", personal.steadyPressureCatches, Palette.teal, personal)
                    bar("Rising", personal.risingPressureCatches, Palette.silt, personal)
                    if personal.catchesWithSnapshot == 0 {
                        Text("No catch here has a conditions snapshot yet. Snapshots are stored automatically when you log a catch with the app open.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.65))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func bar(_ label: String, _ count: Int, _ color: Color, _ personal: PersonalModel) -> some View {
        let total = max(1, personal.fallingPressureCatches + personal.risingPressureCatches + personal.steadyPressureCatches)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.anchor.opacity(0.7))
                Spacer()
                Text("\(count)")
                    .font(Typo.numeric(13, weight: .bold))
                    .foregroundStyle(color)
            }
            LevelMeter(value: Double(count) / Double(total), color: color)
        }
    }

    private func windCard(_ personal: PersonalModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Wind")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    if personal.visitsByWind.isEmpty {
                        Text("The app records the wind at the start of every session. Fish a few and this fills in.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.7))
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        ForEach(Compass.allCases) { wind in
                            let trips = personal.visitsByWind[wind] ?? 0
                            if trips > 0 {
                                HStack {
                                    Text(wind.longName.capitalized)
                                        .font(Typo.caption)
                                        .foregroundStyle(Palette.anchor.opacity(0.75))
                                    Spacer()
                                    Text("\(personal.catchesByWind[wind] ?? 0) fish · \(trips) trips")
                                        .font(Typo.numeric(12, weight: .bold))
                                        .foregroundStyle(personal.deadWinds.contains(wind) ? Palette.coral : Palette.anchor)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func blanksCard(_ personal: PersonalModel, catches: [CatchRecord]) -> some View {
        let blanks = max(0, personal.visits - store.visitsWithFish(spotID))
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Trips Without a Catch")
            WaveCard(accent: Palette.silt) {
                VStack(alignment: .leading, spacing: 8) {
                    BigNumber(value: "\(blanks)", unit: blanks == 1 ? "trip" : "trips", size: 46)
                    Text("Blanks are not hidden here. They are what tells the app which conditions do not work on this water.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
