import SwiftUI
import MapKit

struct SpotMapView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var conditions: ConditionsCoordinator
    @Environment(\.dismiss) private var dismiss

    @State private var camera: MapCameraPosition = .automatic
    @State private var windows: [UUID: BiteWindowResult] = [:]
    @State private var selected: UUID?
    @State private var newSpotCoordinate: CLLocationCoordinate2D?
    @State private var showEditor = false
    @State private var showAccessNotes = false

    private var today: Date { Calendar.current.startOfDay(for: Date()) }

    var body: some View {
        ZStack(alignment: .bottom) {
            MapReader { proxy in
                Map(position: $camera, selection: $selected) {
                    ForEach(store.activeSpots) { spot in
                        Annotation(spot.name, coordinate: spot.coordinate) {
                            pin(for: spot)
                        }
                        .tag(spot.id)
                    }
                }
                .mapStyle(.standard(elevation: .flat))
                .ignoresSafeArea(edges: .top)
                // A long press anywhere on the water creates a spot there.
                .gesture(
                    LongPressGesture(minimumDuration: 0.45)
                        .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .local))
                        .onEnded { value in
                            guard case .second(true, let drag?) = value,
                                  let coordinate = proxy.convert(drag.location, from: .local) else { return }
                            newSpotCoordinate = coordinate
                            Haptics.success()
                            showEditor = true
                        }
                )
            }

            VStack(spacing: 12) {
                topBar
                Spacer()
                if let selected, let spot = store.spot(selected) {
                    calloutCard(spot)
                } else {
                    hintCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 54)
            .padding(.bottom, 24)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showEditor) {
            SpotEditorView(existing: nil, initialCoordinate: newSpotCoordinate) { saved in
                store.upsert(spot: saved)
                Task { await load() }
            }
        }
        .sheet(isPresented: $showAccessNotes) {
            AccessNotesView()
        }
        .task { await load() }
        .onChange(of: conditions.revision) { _, _ in rebuild() }
    }

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .black))
                    Text("BACK").font(Typo.small).tracking(1.2)
                }
                .foregroundStyle(Palette.anchor)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(Capsule().fill(Palette.card))
                .overlay(Capsule().strokeBorder(Palette.anchor, lineWidth: 2))
            }
            Spacer()
            Button {
                showAccessNotes = true
            } label: {
                Text("ACCESS NOTES")
                    .font(Typo.small).tracking(1.2)
                    .foregroundStyle(Palette.anchor)
                    .padding(.horizontal, 14)
                    .frame(height: 44)
                    .background(Capsule().fill(Palette.card))
                    .overlay(Capsule().strokeBorder(Palette.anchor, lineWidth: 2))
            }
        }
        .padding(.top, 8)
    }

    private func pin(for spot: Spot) -> some View {
        let level = windows[spot.id]?.dayLevel ?? .fair
        return VStack(spacing: 2) {
            ZStack {
                Circle()
                    .fill(windows[spot.id] == nil ? Palette.anchor.opacity(0.4) : level.color)
                    .frame(width: 30, height: 30)
                Circle()
                    .strokeBorder(Palette.anchor, lineWidth: 2.5)
                    .frame(width: 30, height: 30)
                if let rating = store.spotRating(spot.id) {
                    Text("\(rating)")
                        .font(Typo.numeric(12, weight: .black))
                        .foregroundStyle(.white)
                }
            }
            Text(spot.name)
                .font(Typo.small)
                .foregroundStyle(Palette.anchor)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Palette.card.opacity(0.9)))
        }
    }

    private var hintCard: some View {
        WaveCard {
            VStack(alignment: .leading, spacing: 6) {
                Text("Press and hold on the map to add a spot there.")
                    .font(Typo.bodyBold)
                    .foregroundStyle(Palette.anchor)
                Text("Pins are coloured by how strong today's window is at each one.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.anchor.opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func calloutCard(_ spot: Spot) -> some View {
        WaveCard(accent: windows[spot.id]?.dayLevel.color) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(spot.name)
                            .font(Typo.cardTitle)
                            .foregroundStyle(Palette.anchor)
                        Text([spot.waterType.title,
                              spot.distanceKm.map { "\(Fmt.one($0)) km away" }]
                            .compactMap { $0 }
                            .joined(separator: " · "))
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.65))
                    }
                    Spacer()
                    RatingBubble(value: store.spotRating(spot.id), size: 44)
                }
                if let result = windows[spot.id] {
                    Text(result.headline)
                        .font(Typo.body)
                        .foregroundStyle(Palette.anchor.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                    MiniRibbon(hours: result.hours, height: 26)
                }
                if !spot.accessNotes.trimmed.isEmpty {
                    Text(spot.accessNotes)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }
                NavigationLink(value: Route.spot(spot.id)) {
                    Text("OPEN THE SPOT")
                        .font(Typo.small).tracking(1.2)
                        .foregroundStyle(Palette.teal)
                }
            }
        }
    }

    private func load() async {
        rebuild()
        for spot in store.activeSpots.prefix(12) {
            await conditions.ensureFresh(spot: spot, allowNetwork: store.settings.allowNetwork)
        }
        rebuild()
        if let first = store.activeSpots.first {
            camera = .region(MKCoordinateRegion(center: first.coordinate,
                                                span: MKCoordinateSpan(latitudeDelta: 0.5, longitudeDelta: 0.5)))
        }
    }

    private func rebuild() {
        var built: [UUID: BiteWindowResult] = [:]
        for spot in store.activeSpots {
            built[spot.id] = conditions.window(for: spot, day: today, store: store)
        }
        windows = built
    }
}

/// Everything the map cannot show: gates, parking, the track that floods.
struct AccessNotesView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .bottom) {
            TideBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    OutlineTitle(text: "Access Notes", size: 30)
                        .padding(.top, 20)
                    Text("What a map will not tell you: where to park, which gate is locked, where the track is impassable after rain.")
                        .font(Typo.body)
                        .foregroundStyle(Palette.anchor.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)

                    let withNotes = store.activeSpots.filter { !$0.accessNotes.trimmed.isEmpty }
                    if withNotes.isEmpty {
                        EmptyStateCard(title: "Nothing Written Down",
                                       message: "Open a spot, edit it, and put the access notes in. They show up here and on the map.")
                    } else {
                        ForEach(withNotes) { spot in
                            WaveCard {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(spot.name)
                                        .font(Typo.bodyBold)
                                        .foregroundStyle(Palette.anchor)
                                    Text(spot.accessNotes)
                                        .font(Typo.body)
                                        .foregroundStyle(Palette.anchor.opacity(0.8))
                                        .fixedSize(horizontal: false, vertical: true)
                                    if spot.access != .openAccess {
                                        TagPill(text: spot.access.title, color: Palette.sun)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 110)
            }
            PrimaryButton(title: "Close") { dismiss() }
                .padding(.horizontal, 20)
                .padding(.bottom, 18)
        }
    }
}
