import SwiftUI

struct TripDetailView: View {
    let tripID: UUID

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var conditions: ConditionsCoordinator
    @Environment(\.dismiss) private var dismiss

    @State private var showBuilder = false
    @State private var confirmDelete = false
    @State private var window: BiteWindowResult?
    @State private var shareText: String?

    private var trip: Trip? { store.trip(tripID) }
    private var primarySpot: Spot? { store.spot(trip?.spotIDs.first) }

    private var packedItems: [GearItem] {
        guard let trip else { return [] }
        var ids = trip.gearItemIDs
        for kitID in trip.kitIDs {
            if let kit = store.data.kits.first(where: { $0.id == kitID }) {
                ids.formUnion(kit.itemIDs)
            }
        }
        return ids.compactMap { store.gearItem($0) }
    }

    var body: some View {
        Group {
            if let trip {
                DetailScaffold(title: trip.name,
                               subtitle: "\(Fmt.fullDate(trip.date)) · \(Fmt.clock(trip.startTime)) to \(Fmt.clock(trip.expectedEnd))") {
                    statusCard(trip)
                    windowCard(trip)
                    gearCard(trip)
                    logisticsCard(trip)
                    peopleCard(trip)
                    catchesCard(trip)
                    actions(trip)
                }
            } else {
                DetailScaffold(title: "Trip") {
                    ErrorCard(title: "Gone", message: "This trip is no longer here.", retryTitle: "Back") {
                        dismiss()
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showBuilder) {
            if let trip {
                TripBuilderView(existing: trip, presetSpotID: nil)
            }
        }
        .sheet(item: Binding(get: { shareText.map { SharePayload(text: $0) } },
                             set: { shareText = $0?.text })) { payload in
            ShareSheet(text: payload.text)
        }
        .alert("Delete this trip?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                store.deleteTrip(tripID)
                dismiss()
            }
        } message: {
            Text("Catches logged against it are kept, but they lose the link to the trip.")
        }
        .task { await loadWindow() }
    }

    // MARK: Cards

    private func statusCard(_ trip: Trip) -> some View {
        WaveCard(accent: trip.status == .active ? Palette.catchMark : nil) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    TagPill(text: trip.status.title,
                            color: trip.status == .active ? Palette.catchMark
                                : (trip.status == .completed ? Palette.silt : Palette.teal))
                    Spacer()
                    if let leave = trip.logistics.leaveAt, trip.status == .planned {
                        VStack(alignment: .trailing, spacing: 0) {
                            Text("LEAVE AT")
                                .font(Typo.small).tracking(1.2)
                                .foregroundStyle(Palette.anchor.opacity(0.5))
                            Text(Fmt.clock(leave))
                                .font(Typo.numeric(26, weight: .black))
                                .foregroundStyle(Palette.coral)
                        }
                    }
                }
                KeyValueRow(key: "Spots",
                            value: trip.spotIDs.compactMap { store.spot($0)?.name }.joined(separator: ", "))
                KeyValueRow(key: "On the water",
                            value: "\(Fmt.clock(trip.startTime)) to \(Fmt.clock(trip.expectedEnd))",
                            monospaced: true)
                if !trip.conditionsNote.trimmed.isEmpty {
                    Text(trip.conditionsNote)
                        .font(Typo.body)
                        .foregroundStyle(Palette.anchor.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private func windowCard(_ trip: Trip) -> some View {
        if let spot = primarySpot {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader("Window That Day", trailing: spot.name)
                WaveCard {
                    VStack(alignment: .leading, spacing: 8) {
                        if let window {
                            Text(window.headline)
                                .font(Typo.cardTitle)
                                .foregroundStyle(Palette.anchor)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(window.verdict)
                                .font(Typo.body)
                                .foregroundStyle(Palette.anchor.opacity(0.78))
                                .fixedSize(horizontal: false, vertical: true)
                            MiniRibbon(hours: window.hours, height: 34)
                        } else {
                            Text("Working it out…")
                                .font(Typo.caption)
                                .foregroundStyle(Palette.anchor.opacity(0.6))
                        }
                        NavigationLink(value: Route.window(spot.id, trip.date)) {
                            Text("OPEN THE FULL WINDOW")
                                .font(Typo.small).tracking(1.2)
                                .foregroundStyle(Palette.teal)
                        }
                    }
                }
            }
        }
    }

    private func gearCard(_ trip: Trip) -> some View {
        let peak = window?.bestHour?.date ?? trip.startTime
        let series = primarySpot.flatMap { conditions.cached(for: $0.id) }
        let warnings = GearCheck.run(items: packedItems,
                                     windSpeedMs: series?.hour(at: peak)?.windSpeedMs,
                                     waterTempC: trip.manualWaterTempC ?? series?.waterTemp(at: peak),
                                     waterType: primarySpot?.waterType ?? .fresh,
                                     species: store.profile.targetSpecies)

        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Gear", trailing: "\(packedItems.count) items")
            WaveCard(accent: warnings.contains(where: { $0.severity == .blocking }) ? Palette.coral : nil) {
                VStack(alignment: .leading, spacing: 10) {
                    if packedItems.isEmpty {
                        Text("Nothing packed for this trip yet.")
                            .font(Typo.bodyBold)
                            .foregroundStyle(Palette.coral)
                    } else {
                        ForEach(GearCategory.allCases) { category in
                            let items = packedItems.filter { $0.category == category }
                            if !items.isEmpty {
                                KeyValueRow(key: category.title,
                                            value: items.map { $0.name }.joined(separator: ", "))
                            }
                        }
                    }
                    if !warnings.isEmpty {
                        WaveDivider()
                        ForEach(warnings) { warning in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: warning.severity == .blocking
                                      ? "exclamationmark.triangle.fill" : "info.circle")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(warning.severity == .blocking ? Palette.coral : Palette.sun)
                                    .padding(.top, 2)
                                Text(warning.text)
                                    .font(Typo.body)
                                    .foregroundStyle(Palette.anchor.opacity(0.85))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
    }

    private func logisticsCard(_ trip: Trip) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Logistics")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    KeyValueRow(key: "Driving", value: Fmt.duration(minutes: trip.logistics.drivingMinutes))
                    KeyValueRow(key: "Rigging up", value: Fmt.duration(minutes: trip.logistics.rigUpMinutes))
                    if !trip.logistics.parking.trimmed.isEmpty {
                        KeyValueRow(key: "Parking", value: trip.logistics.parking)
                    }
                    KeyValueRow(key: "Permit checked",
                                value: trip.logistics.permitChecked ? "Yes" : "No",
                                valueColor: trip.logistics.permitChecked ? Palette.teal : Palette.coral)
                    KeyValueRow(key: "Boat", value: trip.logistics.takingBoat ? "Yes" : "No")
                    if !trip.logistics.food.trimmed.isEmpty {
                        KeyValueRow(key: "Food", value: trip.logistics.food)
                    }
                    if let spot = primarySpot, !spot.accessNotes.trimmed.isEmpty {
                        WaveDivider()
                        Text(spot.accessNotes)
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor.opacity(0.8))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func peopleCard(_ trip: Trip) -> some View {
        if !trip.companionIDs.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader("Who Is Going")
                WaveCard {
                    VStack(alignment: .leading, spacing: 10) {
                        KeyValueRow(key: "Driving",
                                    value: trip.driverID.flatMap { store.companion($0)?.name } ?? "Me")
                        ForEach(trip.companionIDs, id: \.self) { id in
                            if let companion = store.companion(id) {
                                KeyValueRow(key: companion.name,
                                            value: [companion.hasBoat ? "boat" : nil,
                                                    companion.canDrive ? "can drive" : nil,
                                                    companion.brings.trimmed.isEmpty ? nil : companion.brings]
                                                .compactMap { $0 }
                                                .joined(separator: ", "))
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func catchesCard(_ trip: Trip) -> some View {
        let records = store.catches(forTrip: trip.id)
        if !records.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader("Catches", trailing: "\(records.count)")
                ForEach(records) { record in
                    RouteCard(route: .catchDetail(record.id), accent: Palette.catchMark) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(record.species)
                                    .font(Typo.bodyBold)
                                    .foregroundStyle(Palette.anchor)
                                Text([Fmt.clock(record.time), record.sizeText, record.lure]
                                    .compactMap { $0 }
                                    .filter { !$0.isEmpty }
                                    .joined(separator: " · "))
                                    .font(Typo.caption)
                                    .foregroundStyle(Palette.anchor.opacity(0.65))
                            }
                            Spacer()
                            if record.released { TagPill(text: "Released", color: Palette.teal) }
                        }
                    }
                }
            }
        }
    }

    // MARK: Actions

    private func actions(_ trip: Trip) -> some View {
        VStack(spacing: 12) {
            if trip.status != .completed {
                PrimaryButton(title: store.activeSession == nil ? "Start the Session" : "Session Already Running",
                              enabled: store.activeSession == nil && primarySpot != nil) {
                    startSession(trip)
                }
            }

            if trip.status == .completed || trip.recap != nil {
                NavigationLink(value: Route.recap(trip.id)) {
                    SecondaryLinkLabel(title: trip.recap == nil ? "Write the Recap" : "Open the Recap",
                                       tint: trip.recap == nil ? Palette.coral : nil)
                }
            } else {
                SecondaryButton(title: "Mark as Completed") {
                    var updated = trip
                    updated.status = .completed
                    store.upsert(trip: updated)
                    Haptics.success()
                }
            }

            HStack(spacing: 12) {
                SecondaryButton(title: "Edit") { showBuilder = true }
                SecondaryButton(title: "Share") { shareText = TripSummary.text(for: trip, store: store) }
            }

            SecondaryButton(title: "Delete", tint: Palette.coral) { confirmDelete = true }
        }
        .padding(.top, 4)
    }

    private func startSession(_ trip: Trip) {
        guard let spot = primarySpot else { return }
        let result = window ?? conditions.window(for: spot, day: Date(), store: store)
        let session = store.startSession(spotID: spot.id,
                                         tripID: trip.id,
                                         windowEndsAt: result.windows.first?.end,
                                         predictedWindow: result.headline,
                                         predictedPeakHour: result.bestHour?.hour)
        var updated = session
        updated.startSnapshot = conditions.snapshot(for: spot, store: store)
        store.updateSession(updated)
        Haptics.success()
    }

    private func loadWindow() async {
        guard let trip, let spot = primarySpot else { return }
        await conditions.ensureFresh(spot: spot, allowNetwork: store.settings.allowNetwork)
        window = conditions.window(for: spot, day: trip.date, store: store)
    }
}

// MARK: - Sharing a trip as plain text

struct SharePayload: Identifiable {
    var id: String { text }
    let text: String
}

enum TripSummary {
    @MainActor
    static func text(for trip: Trip, store: AppStore) -> String {
        var lines: [String] = []
        lines.append(trip.name)
        lines.append(Fmt.fullDate(trip.date))
        let spots = trip.spotIDs.compactMap { store.spot($0)?.name }
        if !spots.isEmpty { lines.append("Spot: \(spots.joined(separator: ", "))") }
        lines.append("On the water \(Fmt.clock(trip.startTime))–\(Fmt.clock(trip.expectedEnd))")
        if let leave = trip.logistics.leaveAt {
            lines.append("Leaving at \(Fmt.clock(leave))")
        }
        if !trip.logistics.parking.trimmed.isEmpty {
            lines.append("Parking: \(trip.logistics.parking)")
        }
        let people = trip.companionIDs.compactMap { store.companion($0)?.name }
        if !people.isEmpty { lines.append("Going: \(people.joined(separator: ", "))") }
        if let driver = trip.driverID.flatMap({ store.companion($0)?.name }) {
            lines.append("Driving: \(driver)")
        }
        let catches = store.catches(forTrip: trip.id)
        if !catches.isEmpty {
            lines.append("")
            lines.append("Catches:")
            for record in catches {
                let size = record.sizeText.map { " (\($0))" } ?? ""
                lines.append("· \(Fmt.clock(record.time)) \(record.species)\(size)")
            }
        }
        if let recap = trip.recap {
            lines.append("")
            lines.append("Hours on the water: \(Fmt.one(recap.hoursOnWater))")
            if !recap.whatWorked.trimmed.isEmpty { lines.append("Worked: \(recap.whatWorked)") }
            if !recap.whatDidNot.trimmed.isEmpty { lines.append("Did not: \(recap.whatDidNot)") }
        }
        return lines.joined(separator: "\n")
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let text: String

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [text], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}
