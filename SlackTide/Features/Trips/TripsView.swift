import SwiftUI

struct TripsView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var conditions: ConditionsCoordinator

    @State private var showBuilder = false
    @State private var showSpotEditor = false
    @State private var filter: TripFilter = .planned

    enum TripFilter: String, CaseIterable, Identifiable {
        case planned, completed
        var id: String { rawValue }
        var title: String { self == .planned ? "Planned" : "Done" }
    }

    private var visible: [Trip] {
        filter == .planned ? store.plannedTrips : store.completedTrips
    }

    var body: some View {
        NavigationStack {
            ScreenScaffold(title: "Trips",
                           subtitle: "\(store.plannedTrips.count) planned · \(store.completedTrips.count) completed",
                           trailing: AnyView(
                            NavigationLink(value: Route.history) {
                                Image(systemName: "clock.arrow.circlepath")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(Palette.teal)
                                    .frame(width: 44, height: 44)
                            }
                           )) {
                if store.data.spots.isEmpty {
                    EmptyStateCard(
                        title: "A Trip Needs a Spot",
                        message: "A trip is built around a spot, and the time you leave the house is worked back from that spot's window. Add one first.",
                        primaryTitle: "Add a Spot",
                        primaryAction: { showSpotEditor = true }
                    )
                } else if store.data.trips.isEmpty {
                    EmptyStateCard(
                        title: "Nothing Planned",
                        message: "A trip carries the logistics, the people, the kit and the time you have to leave the house — worked back from when the window opens, not from a round number.",
                        primaryTitle: "Plan a Trip",
                        primaryAction: { showBuilder = true }
                    )
                } else {
                    HStack(spacing: 8) {
                        ForEach(TripFilter.allCases) { option in
                            Chip(title: option.title, isActive: filter == option) { filter = option }
                        }
                    }

                    if visible.isEmpty {
                        WaveCard {
                            Text(filter == .planned
                                 ? "Nothing planned right now."
                                 : "No completed trips yet.")
                                .font(Typo.bodyBold)
                                .foregroundStyle(Palette.anchor)
                        }
                    } else {
                        ForEach(visible) { trip in
                            TripCard(trip: trip)
                        }
                    }

                    PrimaryButton(title: "Plan a Trip") { showBuilder = true }
                        .padding(.top, 6)
                }
            }
            .appRoutes()
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $showBuilder) {
            TripBuilderView(existing: nil, presetSpotID: nil)
        }
        .sheet(isPresented: $showSpotEditor) {
            SpotEditorView(existing: nil) { saved in
                store.upsert(spot: saved)
            }
        }
    }
}

struct TripCard: View {
    let trip: Trip

    @EnvironmentObject private var store: AppStore

    var body: some View {
        RouteCard(route: .trip(trip.id),
                  accent: trip.status == .active ? Palette.catchMark : nil) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(trip.name)
                            .font(Typo.cardTitle)
                            .foregroundStyle(Palette.anchor)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(spotNames)
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.65))
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(Fmt.relativeDay(trip.date).uppercased())
                            .font(Typo.small).tracking(1)
                            .foregroundStyle(Palette.teal)
                        Text(Fmt.clock(trip.startTime))
                            .font(Typo.numeric(17, weight: .black))
                            .foregroundStyle(Palette.anchor)
                    }
                }

                HStack(spacing: 8) {
                    if trip.status == .active {
                        TagPill(text: "On the water", color: Palette.catchMark)
                    }
                    if trip.status == .completed {
                        TagPill(text: trip.recap == nil ? "No recap" : "Recapped",
                                color: trip.recap == nil ? Palette.coral : Palette.silt)
                    }
                    if trip.gearItemIDs.isEmpty && trip.kitIDs.isEmpty && trip.status == .planned {
                        TagPill(text: "No gear", color: Palette.coral)
                    }
                    if !trip.companionIDs.isEmpty {
                        TagPill(text: "\(trip.companionIDs.count) going", color: Palette.teal)
                    }
                    Spacer()
                }

                if let leave = trip.logistics.leaveAt, trip.status == .planned {
                    Text("Leave at \(Fmt.clock(leave))")
                        .font(Typo.numeric(14, weight: .bold))
                        .foregroundStyle(Palette.coral)
                }
            }
        }
    }

    private var spotNames: String {
        let names = trip.spotIDs.compactMap { store.spot($0)?.name }
        return names.isEmpty ? "No spot" : names.joined(separator: ", ")
    }
}
