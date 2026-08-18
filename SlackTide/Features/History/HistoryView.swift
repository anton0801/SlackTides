import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var store: AppStore

    @State private var search = ""
    @State private var spotFilter: UUID?
    @State private var speciesFilter: String?

    private var trips: [Trip] {
        store.completedTrips.filter { trip in
            let matchesSearch = search.trimmed.isEmpty
                || trip.name.localizedCaseInsensitiveContains(search.trimmed)
            let matchesSpot = spotFilter == nil || trip.spotIDs.contains(spotFilter!)
            let matchesSpecies = speciesFilter == nil
                || store.catches(forTrip: trip.id).contains { $0.species == speciesFilter }
            return matchesSearch && matchesSpot && matchesSpecies
        }
    }

    private var allSpecies: [String] {
        Array(Set(store.data.catches.map { $0.species })).sorted()
    }

    var body: some View {
        DetailScaffold(title: "History",
                       subtitle: "\(store.completedTrips.count) completed trips") {
            if store.completedTrips.isEmpty {
                EmptyStateCard(title: "Nothing Finished Yet",
                               message: "Completed trips are kept whole: the conditions, the catches, the kit you took and what you wrote afterwards.")
            } else {
                TideTextField(title: "Search", text: $search, placeholder: "Trip name")
                filters

                if trips.isEmpty {
                    WaveCard {
                        Text("Nothing matches that.")
                            .font(Typo.bodyBold)
                            .foregroundStyle(Palette.anchor)
                    }
                } else {
                    ForEach(trips) { trip in
                        WaveCard {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(trip.name)
                                            .font(Typo.cardTitle)
                                            .foregroundStyle(Palette.anchor)
                                        Text([Fmt.fullDate(trip.date),
                                              trip.spotIDs.compactMap { store.spot($0)?.name }.joined(separator: ", ")]
                                            .filter { !$0.isEmpty }
                                            .joined(separator: " · "))
                                            .font(Typo.caption)
                                            .foregroundStyle(Palette.anchor.opacity(0.65))
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 0) {
                                        Text("\(store.catches(forTrip: trip.id).count)")
                                            .font(Typo.numeric(26, weight: .black))
                                            .foregroundStyle(store.catches(forTrip: trip.id).isEmpty
                                                             ? Palette.silt : Palette.catchMark)
                                        Text("FISH")
                                            .font(Typo.small).tracking(1)
                                            .foregroundStyle(Palette.anchor.opacity(0.5))
                                    }
                                }

                                if let recap = trip.recap {
                                    if !recap.whatWorked.trimmed.isEmpty {
                                        Text(recap.whatWorked)
                                            .font(Typo.body)
                                            .foregroundStyle(Palette.anchor.opacity(0.8))
                                            .lineLimit(3)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    KeyValueRow(key: "Hours on the water",
                                                value: Fmt.one(recap.hoursOnWater), monospaced: true)
                                } else {
                                    TagPill(text: "No recap", color: Palette.coral)
                                }

                                HStack(spacing: 12) {
                                    NavigationLink(value: Route.recap(trip.id)) {
                                        Text("OPEN RECAP")
                                            .font(Typo.small).tracking(1.2)
                                            .foregroundStyle(Palette.teal)
                                    }
                                    NavigationLink(value: Route.trip(trip.id)) {
                                        Text("THE TRIP")
                                            .font(Typo.small).tracking(1.2)
                                            .foregroundStyle(Palette.teal)
                                    }
                                    Spacer()
                                }
                            }
                        }
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 8) {
            if store.activeSpots.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Chip(title: "All spots", isActive: spotFilter == nil) { spotFilter = nil }
                        ForEach(store.activeSpots) { spot in
                            Chip(title: spot.name, isActive: spotFilter == spot.id) {
                                spotFilter = spotFilter == spot.id ? nil : spot.id
                            }
                        }
                    }
                    .padding(.horizontal, 2)
                }
            }
            if !allSpecies.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Chip(title: "All species", isActive: speciesFilter == nil) { speciesFilter = nil }
                        ForEach(allSpecies, id: \.self) { species in
                            Chip(title: species, isActive: speciesFilter == species) {
                                speciesFilter = speciesFilter == species ? nil : species
                            }
                        }
                    }
                    .padding(.horizontal, 2)
                }
            }
        }
    }
}

// MARK: - Companions

struct CompanionsView: View {
    @EnvironmentObject private var store: AppStore

    @State private var editing: Companion?
    @State private var showEditor = false

    var body: some View {
        DetailScaffold(title: "Companions",
                       subtitle: "Local profiles on this device only") {
            if store.data.companions.isEmpty {
                EmptyStateCard(title: "Nobody Yet",
                               message: "Who drives, who has the boat, who can get away by five. Kept on this device — nothing about them is shared or sent anywhere.",
                               primaryTitle: "Add Someone",
                               primaryAction: { showEditor = true })
            } else {
                ForEach(store.data.companions) { companion in
                    Button {
                        editing = companion
                    } label: {
                        WaveCard {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(companion.name)
                                    .font(Typo.cardTitle)
                                    .foregroundStyle(Palette.anchor)
                                HStack(spacing: 8) {
                                    if companion.canDrive { TagPill(text: "Drives", color: Palette.teal) }
                                    if companion.hasBoat { TagPill(text: "Boat", color: Palette.teal) }
                                    Spacer()
                                }
                                if !companion.availability.trimmed.isEmpty {
                                    KeyValueRow(key: "Available", value: companion.availability)
                                }
                                if !companion.brings.trimmed.isEmpty {
                                    KeyValueRow(key: "Brings", value: companion.brings)
                                }
                            }
                        }
                    }
                    .buttonStyle(PressableCardStyle())
                }
                PrimaryButton(title: "Add Someone") { showEditor = true }
                    .padding(.top, 6)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showEditor) { CompanionEditorView(existing: nil) }
        .sheet(item: $editing) { companion in CompanionEditorView(existing: companion) }
    }
}

struct CompanionEditorView: View {
    let existing: Companion?

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var companion: Companion
    @State private var confirmDelete = false

    init(existing: Companion?) {
        self.existing = existing
        _companion = State(initialValue: existing ?? Companion(name: ""))
    }

    private var canSave: Bool { !companion.name.trimmed.isEmpty }

    var body: some View {
        SheetScaffold(title: existing == nil ? "New Companion" : "Edit Companion",
                      canSave: canSave,
                      blockedReason: "A name is needed.",
                      onCancel: { dismiss() },
                      onSave: save) {
            FormSection(title: "Who",
                        note: "This is a note to yourself. Nothing is looked up, matched or sent.") {
                TideTextField(title: "Name", text: $companion.name, placeholder: "Their name", required: true)
                TideTextField(title: "Phone", text: $companion.phone, placeholder: "Optional")
                TideToggleRow(title: "Can drive", isOn: $companion.canDrive)
                TideToggleRow(title: "Has a boat", isOn: $companion.hasBoat)
                TideTextField(title: "When they can go", text: $companion.availability,
                              placeholder: "Weekends, after five")
                TideTextField(title: "What they bring", text: $companion.brings,
                              placeholder: "Net, flask, bait")
            }

            if existing != nil {
                SecondaryButton(title: "Delete", tint: Palette.coral) { confirmDelete = true }
            }
        }
        .alert("Delete this companion?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                store.deleteCompanion(companion.id)
                dismiss()
            }
        } message: {
            Text("They are taken off every trip they were on.")
        }
    }

    private func save() {
        guard canSave else { return }
        var result = companion
        result.name = result.name.trimmed
        store.upsert(companion: result)
        Haptics.success()
        dismiss()
    }
}
