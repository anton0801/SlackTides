import SwiftUI

// MARK: - Editor

struct CatchEditorView: View {
    let existing: CatchRecord?
    let spotID: UUID
    let tripID: UUID?
    let sessionID: UUID?

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var conditions: ConditionsCoordinator
    @Environment(\.dismiss) private var dismiss

    @State private var record: CatchRecord
    @State private var confirmDelete = false
    @State private var releasedChosen: Bool

    init(existing: CatchRecord?, spotID: UUID, tripID: UUID?, sessionID: UUID?) {
        self.existing = existing
        self.spotID = spotID
        self.tripID = tripID
        self.sessionID = sessionID
        let seed = existing ?? CatchRecord(spotID: spotID, tripID: tripID, sessionID: sessionID,
                                           species: "", time: Date())
        _record = State(initialValue: seed)
        _releasedChosen = State(initialValue: existing != nil)
    }

    private var spot: Spot? { store.spot(record.spotID) }
    private var canSave: Bool { !record.species.trimmed.isEmpty && releasedChosen }

    private var suggestions: [String] {
        let recent = store.catches(atSpot: record.spotID).map { $0.species }
        let fromSpot = spot?.species ?? []
        var seen = Set<String>()
        return (recent + fromSpot + store.profile.targetSpecies).filter { seen.insert($0).inserted }
    }

    var body: some View {
        SheetScaffold(title: existing == nil ? "Log a Catch" : "Edit Catch",
                      canSave: canSave,
                      blockedReason: record.species.trimmed.isEmpty
                        ? "A catch needs a species."
                        : "Say whether it was released or kept — the app does not judge either way, but it keeps the two apart.",
                      onCancel: { dismiss() },
                      onSave: save) {
            FormSection(title: "The fish") {
                TideTextField(title: "Species", text: $record.species,
                              placeholder: "Pike", required: true)
                if !suggestions.isEmpty {
                    FlowLayout(spacing: 8, lineSpacing: 8) {
                        ForEach(suggestions.prefix(8), id: \.self) { suggestion in
                            Chip(title: suggestion, isActive: record.species == suggestion) {
                                record.species = suggestion
                            }
                        }
                    }
                }
                HStack(spacing: 12) {
                    TideNumberField(title: "Length", value: $record.lengthCm, unit: "cm")
                    TideNumberField(title: "Weight", value: $record.weightKg, unit: "kg")
                }
            }

            FormSection(title: "Where and when") {
                spotPicker
                TideDateRow(title: "Date", date: $record.time)
                TideDateRow(title: "Time", date: $record.time, components: [.hourAndMinute])
                TideNumberField(title: "Depth", value: $record.depthM, unit: "m")
            }

            FormSection(title: "How") {
                TideTextField(title: "Method", text: $record.method, placeholder: "Spinning, float, feeder")
                FlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(Catalog.methods, id: \.self) { method in
                        Chip(title: method, isActive: record.method == method) {
                            record.method = method
                        }
                    }
                }
                TideTextField(title: "Lure or bait", text: $record.lure, placeholder: "What it took")
                TideTextField(title: "Line", text: $record.line, placeholder: "Main line and trace")
            }

            FormSection(title: "Released or kept",
                        note: "Required. The app does not take a view on it, but it counts the two separately.") {
                HStack(spacing: 10) {
                    Chip(title: "Released", isActive: releasedChosen && record.released) {
                        record.released = true
                        releasedChosen = true
                    }
                    Chip(title: "Kept", isActive: releasedChosen && !record.released,
                         activeFill: Palette.coral) {
                        record.released = false
                        releasedChosen = true
                    }
                }
            }

            FormSection(title: "Notes and photo") {
                SinglePhotoPicker(photoID: $record.photoID)
                TideTextEditor(title: "Notes", text: $record.notes, minHeight: 80)
            }

            if let snapshot = record.snapshot {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader("Conditions Stored With It")
                    WaveCard {
                        VStack(alignment: .leading, spacing: 10) {
                            SnapshotRows(snapshot: snapshot)
                        }
                    }
                }
            }

            if existing != nil {
                SecondaryButton(title: "Delete Catch", tint: Palette.coral) { confirmDelete = true }
            }
        }
        .alert("Delete this catch?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                store.deleteCatch(record.id)
                dismiss()
            }
        } message: {
            Text("The conditions stored with it go too, and this spot's record changes accordingly.")
        }
    }

    private var spotPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: "Spot")
            FlowLayout(spacing: 8, lineSpacing: 8) {
                ForEach(store.activeSpots) { option in
                    Chip(title: option.name, isActive: record.spotID == option.id) {
                        record.spotID = option.id
                    }
                }
            }
        }
    }

    private func save() {
        guard canSave else { return }
        var result = record
        result.species = result.species.trimmed
        if result.snapshot == nil, let spot {
            result.snapshot = conditions.snapshot(for: spot, at: result.time, store: store)
        }
        store.upsert(catch: result)
        Haptics.success()
        dismiss()
    }
}

// MARK: - The whole log

struct CatchLogView: View {
    @EnvironmentObject private var store: AppStore

    @State private var speciesFilter: String?
    @State private var spotFilter: UUID?
    @State private var showEditor = false

    private var records: [CatchRecord] {
        store.recentCatches.filter { record in
            (speciesFilter == nil || record.species == speciesFilter)
                && (spotFilter == nil || record.spotID == spotFilter)
        }
    }

    private var allSpecies: [String] {
        Array(Set(store.data.catches.map { $0.species })).sorted()
    }

    var body: some View {
        DetailScaffold(title: "Catch Log",
                       subtitle: "\(store.data.catches.count) logged · \(store.data.catches.filter { $0.released }.count) released") {
            if store.data.catches.isEmpty {
                if store.activeSpots.isEmpty {
                    EmptyStateCard(title: "Nothing Logged",
                                   message: "Every catch here keeps the conditions it came in. Add a spot first — a catch has to belong somewhere.")
                } else {
                    EmptyStateCard(title: "Nothing Logged",
                                   message: "Every catch here keeps the conditions it came in. Without that a catch record is just a photograph.",
                                   primaryTitle: "Log a Catch",
                                   primaryAction: { showEditor = true })
                }
            } else {
                filters
                ForEach(records) { record in
                    RouteCard(route: .catchDetail(record.id), accent: Palette.catchMark) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(record.species)
                                    .font(Typo.bodyBold)
                                    .foregroundStyle(Palette.anchor)
                                Spacer()
                                Text(Fmt.dayMonth(record.time))
                                    .font(Typo.numeric(13, weight: .bold))
                                    .foregroundStyle(Palette.anchor.opacity(0.55))
                            }
                            Text([store.spot(record.spotID)?.name,
                                  Fmt.clock(record.time),
                                  record.sizeText,
                                  record.lure.trimmed.isEmpty ? nil : record.lure]
                                .compactMap { $0 }
                                .joined(separator: " · "))
                                .font(Typo.caption)
                                .foregroundStyle(Palette.anchor.opacity(0.65))
                            HStack(spacing: 8) {
                                TagPill(text: record.released ? "Released" : "Kept",
                                        color: record.released ? Palette.teal : Palette.coral)
                                if record.snapshot != nil {
                                    TagPill(text: "Conditions stored", color: Palette.anchor)
                                }
                            }
                        }
                    }
                }
                if !store.activeSpots.isEmpty {
                    PrimaryButton(title: "Log a Catch") { showEditor = true }
                        .padding(.top, 6)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showEditor) {
            if let spot = store.activeSpots.first {
                CatchEditorView(existing: nil, spotID: spotFilter ?? spot.id, tripID: nil, sessionID: nil)
            }
        }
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
            if allSpecies.count > 1 {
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

// MARK: - One catch

struct CatchDetailView: View {
    let catchID: UUID

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var showEditor = false

    private var record: CatchRecord? { store.data.catches.first { $0.id == catchID } }

    var body: some View {
        Group {
            if let record {
                DetailScaffold(title: record.species,
                               subtitle: "\(Fmt.fullDate(record.time)) · \(Fmt.clock(record.time))") {
                    if let photoID = record.photoID, let image = Persistence.shared.loadPhoto(photoID) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 220)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                            .overlay(RoundedRectangle(cornerRadius: 18)
                                .strokeBorder(Palette.anchor, lineWidth: 2.5))
                    }

                    WaveCard(accent: Palette.catchMark) {
                        VStack(alignment: .leading, spacing: 10) {
                            if let size = record.sizeText {
                                BigNumber(value: size, size: 34, color: Palette.catchMark)
                            }
                            KeyValueRow(key: "Spot", value: store.spot(record.spotID)?.name ?? "—")
                            if let depth = record.depthM {
                                KeyValueRow(key: "Depth", value: "\(Fmt.one(depth)) m", monospaced: true)
                            }
                            if !record.method.trimmed.isEmpty {
                                KeyValueRow(key: "Method", value: record.method)
                            }
                            if !record.lure.trimmed.isEmpty {
                                KeyValueRow(key: "Lure or bait", value: record.lure)
                            }
                            if !record.line.trimmed.isEmpty {
                                KeyValueRow(key: "Line", value: record.line)
                            }
                            KeyValueRow(key: "Released or kept",
                                        value: record.released ? "Released" : "Kept",
                                        valueColor: record.released ? Palette.teal : Palette.coral)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader("Conditions Snapshot")
                        WaveCard {
                            VStack(alignment: .leading, spacing: 10) {
                                if let snapshot = record.snapshot {
                                    SnapshotRows(snapshot: snapshot)
                                } else {
                                    Text("No conditions were stored with this catch. It was probably logged after the fact with nothing cached for that moment.")
                                        .font(Typo.body)
                                        .foregroundStyle(Palette.anchor.opacity(0.75))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }

                    if !record.notes.trimmed.isEmpty {
                        WaveCard {
                            Text(record.notes)
                                .font(Typo.body)
                                .foregroundStyle(Palette.anchor.opacity(0.85))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    VStack(spacing: 12) {
                        SecondaryButton(title: "Edit") { showEditor = true }
                        NavigationLink(value: Route.spot(record.spotID)) {
                            SecondaryLinkLabel(title: "The Spot")
                        }
                    }
                    .padding(.top, 4)
                }
            } else {
                DetailScaffold(title: "Catch") {
                    ErrorCard(title: "Gone", message: "This catch is no longer here.", retryTitle: "Back") {
                        dismiss()
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showEditor) {
            if let record {
                CatchEditorView(existing: record, spotID: record.spotID,
                                tripID: record.tripID, sessionID: record.sessionID)
            }
        }
    }
}
