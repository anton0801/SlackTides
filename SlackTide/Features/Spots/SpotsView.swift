import SwiftUI

struct SpotsView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var conditions: ConditionsCoordinator

    @State private var filter: SpotFilter = .all
    @State private var showEditor = false
    @State private var windows: [UUID: BiteWindowResult] = [:]
    @State private var search = ""

    enum SpotFilter: String, CaseIterable, Identifiable {
        case all, bestNow, neverFished, fresh, salt, archived
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return "All Spots"
            case .bestNow: return "Best Right Now"
            case .neverFished: return "Never Fished"
            case .fresh: return "Freshwater"
            case .salt: return "Saltwater"
            case .archived: return "Archived"
            }
        }
    }

    private var today: Date { Calendar.current.startOfDay(for: Date()) }

    private var visible: [Spot] {
        let base: [Spot]
        switch filter {
        case .all: base = store.activeSpots
        case .bestNow:
            base = store.activeSpots.sorted {
                (windows[$0.id]?.dayScore ?? 0) > (windows[$1.id]?.dayScore ?? 0)
            }
        case .neverFished: base = store.spotsNeverFished
        case .fresh: base = store.activeSpots.filter { $0.waterType == .fresh }
        case .salt: base = store.activeSpots.filter { $0.waterType == .salt }
        case .archived: base = store.archivedSpots
        }
        guard !search.trimmed.isEmpty else { return base }
        return base.filter { $0.name.localizedCaseInsensitiveContains(search.trimmed) }
    }

    var body: some View {
        NavigationStack {
            ScreenScaffold(title: "Spots",
                           subtitle: "\(store.activeSpots.count) active · \(store.archivedSpots.count) archived",
                           trailing: AnyView(
                            NavigationLink(value: Route.map) {
                                Image(systemName: "map")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(Palette.teal)
                                    .frame(width: 44, height: 44)
                            }
                           )) {
                if store.data.spots.isEmpty {
                    EmptyStateCard(
                        title: "No Spots Yet",
                        message: "A spot is a place you actually fish, with its own depth, structure and record. Everything else in the app hangs off it.",
                        primaryTitle: "Add a Spot",
                        primaryAction: { showEditor = true }
                    )
                } else {
                    filterRow

                    if store.data.spots.count > 4 {
                        TideTextField(title: "Search", text: $search, placeholder: "Spot name")
                    }

                    if visible.isEmpty {
                        WaveCard {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Nothing under this filter.")
                                    .font(Typo.bodyBold)
                                    .foregroundStyle(Palette.anchor)
                                Text("Try another one, or add a spot.")
                                    .font(Typo.caption)
                                    .foregroundStyle(Palette.anchor.opacity(0.7))
                            }
                        }
                    } else {
                        ForEach(visible) { spot in
                            SpotCard(spot: spot,
                                     rating: store.spotRating(spot.id),
                                     result: windows[spot.id],
                                     lastVisit: store.lastVisit(atSpot: spot.id))
                        }
                    }

                    PrimaryButton(title: "Add a Spot") { showEditor = true }
                        .padding(.top, 6)
                }
            }
            .appRoutes()
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $showEditor) {
            SpotEditorView(existing: nil) { saved in
                store.upsert(spot: saved)
                Task { await load() }
            }
        }
        .task { await load() }
        .onChange(of: conditions.revision) { _, _ in rebuild() }
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SpotFilter.allCases) { option in
                    Chip(title: option.title, isActive: filter == option) {
                        filter = option
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func load() async {
        rebuild()
        for spot in store.activeSpots.prefix(12) {
            await conditions.ensureFresh(spot: spot, allowNetwork: store.settings.allowNetwork)
        }
        rebuild()
    }

    private func rebuild() {
        var built: [UUID: BiteWindowResult] = [:]
        for spot in store.data.spots {
            built[spot.id] = conditions.window(for: spot, day: today, store: store)
        }
        windows = built
    }
}

struct SpotCard: View {
    let spot: Spot
    let rating: Int?
    let result: BiteWindowResult?
    let lastVisit: Date?

    var body: some View {
        RouteCard(route: .spot(spot.id)) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(spot.name)
                            .font(Typo.cardTitle)
                            .foregroundStyle(Palette.anchor)
                            .fixedSize(horizontal: false, vertical: true)
                        Text([spot.waterType.title,
                              spot.access.title,
                              spot.distanceKm.map { "\(Fmt.one($0)) km" }]
                            .compactMap { $0 }
                            .joined(separator: " · "))
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.65))
                    }
                    Spacer(minLength: 0)
                    RatingBubble(value: rating)
                }

                if let result {
                    HStack(spacing: 10) {
                        MiniRibbon(hours: result.hours)
                            .frame(width: 120)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(result.dayLevel.label.uppercased())
                                .font(Typo.small).tracking(1.1)
                                .foregroundStyle(result.dayLevel.color)
                            Text(result.headline)
                                .font(Typo.caption)
                                .foregroundStyle(Palette.anchor.opacity(0.7))
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                HStack(spacing: 6) {
                    Text(lastVisit.map { "Last visit \(Fmt.relativeDay($0))" } ?? "Never fished")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.55))
                    Spacer()
                    if spot.permitRequired {
                        TagPill(text: "Permit", color: Palette.sun)
                    }
                    if spot.archived {
                        TagPill(text: "Archived", color: Palette.silt)
                    }
                }
            }
        }
    }
}
