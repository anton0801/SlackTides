import SwiftUI

struct TripBuilderView: View {
    let existing: Trip?
    let presetSpotID: UUID?

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var conditions: ConditionsCoordinator
    @Environment(\.dismiss) private var dismiss

    @State private var trip: Trip
    @State private var step = 0
    @State private var window: BiteWindowResult?
    @State private var isLoadingWindow = false

    private let steps = ["Basics", "Who Is Going", "Conditions", "Gear", "Logistics", "Review"]

    init(existing: Trip?, presetSpotID: UUID?) {
        self.existing = existing
        self.presetSpotID = presetSpotID

        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        let day = calendar.startOfDay(for: tomorrow)
        let seed = existing ?? Trip(
            name: "",
            date: day,
            spotIDs: presetSpotID.map { [$0] } ?? [],
            startTime: day.addingTimeInterval(6 * 3600),
            expectedEnd: day.addingTimeInterval(12 * 3600)
        )
        _trip = State(initialValue: seed)
    }

    private var primarySpot: Spot? { store.spot(trip.spotIDs.first) }

    private var canSave: Bool {
        !trip.name.trimmed.isEmpty && !trip.spotIDs.isEmpty
    }

    var body: some View {
        SheetScaffold(
            title: existing == nil ? "New Trip" : "Edit Trip",
            saveTitle: step == steps.count - 1 ? (existing == nil ? "Create Trip" : "Save Trip") : "Next",
            canSave: step == steps.count - 1 ? canSave : canLeaveStep,
            blockedReason: blockedReason,
            onCancel: { dismiss() },
            onSave: advance
        ) {
            stepIndicator

            switch step {
            case 0: basicsStep
            case 1: companionsStep
            case 2: conditionsStep
            case 3: gearStep
            case 4: logisticsStep
            default: reviewStep
            }

            if step > 0 {
                SecondaryButton(title: "Back") {
                    withAnimation(.easeOut(duration: 0.2)) { step -= 1 }
                }
                .padding(.top, 4)
            }
        }
        .task { await loadWindow() }
        .onChange(of: trip.spotIDs) { _, _ in Task { await loadWindow() } }
        .onChange(of: trip.date) { _, newValue in
            syncTimes(to: newValue)
            Task { await loadWindow() }
        }
    }

    private var canLeaveStep: Bool {
        switch step {
        case 0: return !trip.name.trimmed.isEmpty && !trip.spotIDs.isEmpty
        default: return true
        }
    }

    private var blockedReason: String? {
        guard step == 0, !canLeaveStep else { return nil }
        if trip.name.trimmed.isEmpty { return "Give the trip a name." }
        return "Pick at least one spot."
    }

    private var stepIndicator: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                ForEach(steps.indices, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(index <= step ? Palette.teal : Palette.anchor.opacity(0.15))
                        .frame(height: 5)
                }
            }
            Text("STEP \(step + 1) OF \(steps.count) · \(steps[step].uppercased())")
                .font(Typo.small).tracking(1.2)
                .foregroundStyle(Palette.anchor.opacity(0.6))
        }
    }

    // MARK: Step 1

    private var basicsStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            FormSection(title: "The trip") {
                TideTextField(title: "Trip name", text: $trip.name,
                              placeholder: "Saturday morning", required: true)
                TideDateRow(title: "Date", date: $trip.date)
                TideDateRow(title: "Start", date: $trip.startTime, components: [.hourAndMinute])
                TideDateRow(title: "Expected end", date: $trip.expectedEnd, components: [.hourAndMinute])
            }

            FormSection(title: "Spots",
                        note: "The first spot is the one the window and the leave-at time are worked out from.") {
                if store.activeSpots.isEmpty {
                    Text("No spots yet.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.coral)
                } else {
                    FlowLayout(spacing: 8, lineSpacing: 8) {
                        ForEach(store.activeSpots) { spot in
                            Chip(title: spot.name, isActive: trip.spotIDs.contains(spot.id)) {
                                if let index = trip.spotIDs.firstIndex(of: spot.id) {
                                    trip.spotIDs.remove(at: index)
                                } else {
                                    trip.spotIDs.append(spot.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Step 2

    private var companionsStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            FormSection(title: "Who is going",
                        note: "Companions are local profiles on this device. Nothing about them is shared anywhere.") {
                if store.data.companions.isEmpty {
                    Text("No companions saved yet. You can add them under Settings, or go alone.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    FlowLayout(spacing: 8, lineSpacing: 8) {
                        ForEach(store.data.companions) { companion in
                            Chip(title: companion.name,
                                 isActive: trip.companionIDs.contains(companion.id)) {
                                if let index = trip.companionIDs.firstIndex(of: companion.id) {
                                    trip.companionIDs.remove(at: index)
                                    if trip.driverID == companion.id { trip.driverID = nil }
                                } else {
                                    trip.companionIDs.append(companion.id)
                                }
                            }
                        }
                    }
                }
            }

            if !trip.companionIDs.isEmpty {
                FormSection(title: "Who drives") {
                    FlowLayout(spacing: 8, lineSpacing: 8) {
                        Chip(title: "Me", isActive: trip.driverID == nil) { trip.driverID = nil }
                        ForEach(trip.companionIDs, id: \.self) { id in
                            if let companion = store.companion(id) {
                                Chip(title: companion.name, isActive: trip.driverID == id) {
                                    trip.driverID = id
                                }
                            }
                        }
                    }
                    ForEach(trip.companionIDs, id: \.self) { id in
                        if let companion = store.companion(id), !companion.brings.trimmed.isEmpty {
                            KeyValueRow(key: companion.name, value: companion.brings)
                        }
                    }
                }
            }
        }
    }

    // MARK: Step 3

    private var conditionsStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            if isLoadingWindow {
                LoadingCard(message: "Pulling the conditions for that day…")
            } else if let window {
                FormSection(title: "What the day looks like") {
                    Text(window.headline)
                        .font(Typo.cardTitle)
                        .foregroundStyle(Palette.anchor)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(window.verdict)
                        .font(Typo.body)
                        .foregroundStyle(Palette.anchor.opacity(0.78))
                        .fixedSize(horizontal: false, vertical: true)
                    MiniRibbon(hours: window.hours, height: 34)
                    ForEach(window.dataNotes.prefix(2), id: \.self) { note in
                        NoteLine(text: note)
                    }
                }
            } else {
                FormSection(title: "What the day looks like") {
                    Text("No conditions for this spot yet.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.7))
                }
            }

            FormSection(title: "Your own readings",
                        note: "A water temperature you took yourself beats anything the network gives back, and the app will say so.") {
                TideNumberField(title: "Water temperature", value: $trip.manualWaterTempC, unit: "°C")
                TideTextEditor(title: "Notes on conditions", text: $trip.conditionsNote, minHeight: 70)
            }
        }
    }

    // MARK: Step 4

    private var gearStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !store.data.kits.isEmpty {
                FormSection(title: "Kits") {
                    FlowLayout(spacing: 8, lineSpacing: 8) {
                        ForEach(store.data.kits) { kit in
                            Chip(title: kit.name, isActive: trip.kitIDs.contains(kit.id)) {
                                if trip.kitIDs.contains(kit.id) {
                                    trip.kitIDs.remove(kit.id)
                                } else {
                                    trip.kitIDs.insert(kit.id)
                                }
                            }
                        }
                    }
                }
            }

            FormSection(title: "Individual items") {
                if store.data.gear.isEmpty {
                    Text("No gear saved yet. You can add it under Gear and come back — a trip does not need it to exist.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(GearCategory.allCases) { category in
                        let items = store.gear(in: category)
                        if !items.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                FieldLabel(text: category.title)
                                FlowLayout(spacing: 8, lineSpacing: 8) {
                                    ForEach(items) { item in
                                        Chip(title: item.name, isActive: trip.gearItemIDs.contains(item.id)) {
                                            if trip.gearItemIDs.contains(item.id) {
                                                trip.gearItemIDs.remove(item.id)
                                            } else {
                                                trip.gearItemIDs.insert(item.id)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            gearCheckCard
        }
    }

    private var packedItems: [GearItem] {
        var ids = trip.gearItemIDs
        for kitID in trip.kitIDs {
            if let kit = store.data.kits.first(where: { $0.id == kitID }) {
                ids.formUnion(kit.itemIDs)
            }
        }
        return ids.compactMap { store.gearItem($0) }
    }

    private var gearCheckCard: some View {
        let peak = window?.bestHour?.date ?? trip.startTime
        let series = primarySpot.flatMap { conditions.cached(for: $0.id) }
        let wind = series?.hour(at: peak)?.windSpeedMs
        let water = trip.manualWaterTempC ?? series?.waterTemp(at: peak)
        let warnings = GearCheck.run(items: packedItems,
                                     windSpeedMs: wind,
                                     waterTempC: water,
                                     waterType: primarySpot?.waterType ?? .fresh,
                                     species: store.profile.targetSpecies)

        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Kit Against the Day")
            WaveCard(accent: warnings.contains(where: { $0.severity == .blocking }) ? Palette.coral : Palette.teal) {
                VStack(alignment: .leading, spacing: 10) {
                    if warnings.isEmpty {
                        Text("Nothing to flag. \(packedItems.count) items packed.")
                            .font(Typo.bodyBold)
                            .foregroundStyle(Palette.teal)
                    } else {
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

    // MARK: Step 5

    private var logisticsStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            FormSection(title: "Getting there") {
                TideIntStepper(title: "Driving", value: $trip.logistics.drivingMinutes,
                               range: 0...600, step: 5, unit: "min")
                TideIntStepper(title: "Rigging up", value: $trip.logistics.rigUpMinutes,
                               range: 0...180, step: 5, unit: "min")
                TideTextField(title: "Parking", text: $trip.logistics.parking,
                              placeholder: "Where you leave the car")
                TideToggleRow(title: "Permit checked", isOn: $trip.logistics.permitChecked)
                TideToggleRow(title: "Taking a boat", isOn: $trip.logistics.takingBoat)
                TideTextField(title: "Food and drink", text: $trip.logistics.food,
                              placeholder: "What you are taking")
            }

            leaveAtCard
        }
    }

    private var leaveAtCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("When to Leave")
            WaveCard(accent: Palette.coral) {
                VStack(alignment: .leading, spacing: 10) {
                    if let window, let first = window.windows.first {
                        let total = trip.logistics.drivingMinutes + trip.logistics.rigUpMinutes
                        let leave = first.start.addingTimeInterval(Double(-total) * 60)
                        Text("The window opens at \(Fmt.clock(first.start)). With \(trip.logistics.drivingMinutes) minutes of driving and \(trip.logistics.rigUpMinutes) to rig up, leave at \(Fmt.clock(leave)).")
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor)
                            .fixedSize(horizontal: false, vertical: true)
                        BigNumber(value: Fmt.clock(leave), size: 46, color: Palette.coral)
                        TideToggleRow(title: "Set my own leave time",
                                      isOn: Binding(get: { trip.logistics.leaveAtIsManual },
                                                    set: { manual in
                                                        trip.logistics.leaveAtIsManual = manual
                                                        if !manual { trip.logistics.leaveAt = leave }
                                                    }))
                        if trip.logistics.leaveAtIsManual {
                            TideDateRow(title: "Leave at",
                                        date: Binding(get: { trip.logistics.leaveAt ?? leave },
                                                      set: { trip.logistics.leaveAt = $0 }),
                                        components: [.hourAndMinute])
                        }
                    } else {
                        Text("No window worked out for this day yet, so the app will not guess a leave time. Set one by hand if you need it.")
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor.opacity(0.8))
                            .fixedSize(horizontal: false, vertical: true)
                        TideDateRow(title: "Leave at",
                                    date: Binding(get: { trip.logistics.leaveAt ?? trip.startTime.addingTimeInterval(-3600) },
                                                  set: {
                                                      trip.logistics.leaveAt = $0
                                                      trip.logistics.leaveAtIsManual = true
                                                  }),
                                    components: [.hourAndMinute])
                    }
                }
            }
        }
    }

    // MARK: Step 6

    private var reviewStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            FormSection(title: "What is set") {
                KeyValueRow(key: "Trip", value: trip.name.trimmed.isEmpty ? "—" : trip.name)
                KeyValueRow(key: "Date", value: Fmt.fullDate(trip.date))
                KeyValueRow(key: "Spots", value: trip.spotIDs.compactMap { store.spot($0)?.name }.joined(separator: ", "))
                KeyValueRow(key: "Start", value: Fmt.clock(trip.startTime), monospaced: true)
                if let leave = trip.logistics.leaveAt {
                    KeyValueRow(key: "Leave at", value: Fmt.clock(leave), valueColor: Palette.coral, monospaced: true)
                }
                KeyValueRow(key: "Packed", value: "\(packedItems.count) items")
                KeyValueRow(key: "Going", value: trip.companionIDs.isEmpty ? "Alone" : "\(trip.companionIDs.count + 1) people")
            }

            let open = openItems
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader("Still Open", trailing: open.isEmpty ? "nothing" : "\(open.count)")
                WaveCard(accent: open.isEmpty ? Palette.teal : Palette.sun) {
                    VStack(alignment: .leading, spacing: 8) {
                        if open.isEmpty {
                            Text("Nothing outstanding.")
                                .font(Typo.bodyBold)
                                .foregroundStyle(Palette.teal)
                        } else {
                            ForEach(open, id: \.self) { item in
                                NoteLine(text: item, tint: Palette.anchor)
                            }
                        }
                    }
                }
            }
        }
    }

    private var openItems: [String] {
        var items: [String] = []
        if packedItems.isEmpty { items.append("No gear packed.") }
        if !trip.logistics.permitChecked, primarySpot?.permitRequired == true {
            items.append("This spot needs a permit and you have not ticked it off.")
        }
        if trip.logistics.parking.trimmed.isEmpty { items.append("No parking noted.") }
        if trip.logistics.leaveAt == nil { items.append("No leave time set.") }
        if trip.companionIDs.isEmpty { items.append("Going alone — nobody else has been added.") }
        return items
    }

    // MARK: Actions

    private func advance() {
        if step < steps.count - 1 {
            guard canLeaveStep else { return }
            withAnimation(.easeOut(duration: 0.2)) { step += 1 }
            return
        }
        guard canSave else { return }

        var result = trip
        result.name = result.name.trimmed
        if !result.logistics.leaveAtIsManual, let first = window?.windows.first {
            let total = result.logistics.drivingMinutes + result.logistics.rigUpMinutes
            result.logistics.leaveAt = first.start.addingTimeInterval(Double(-total) * 60)
        }
        if let temperature = result.manualWaterTempC, let spot = primarySpot {
            store.addManualWaterTemp(spotID: spot.id, celsius: temperature, takenAt: result.date)
        }
        store.upsert(trip: result)
        Haptics.success()
        dismiss()
    }

    private func syncTimes(to day: Date) {
        let calendar = Calendar.current
        func move(_ date: Date) -> Date {
            let time = calendar.dateComponents([.hour, .minute], from: date)
            return calendar.date(bySettingHour: time.hour ?? 6, minute: time.minute ?? 0,
                                 second: 0, of: day) ?? date
        }
        trip.startTime = move(trip.startTime)
        trip.expectedEnd = move(trip.expectedEnd)
    }

    private func loadWindow() async {
        guard let spot = primarySpot else {
            window = nil
            return
        }
        isLoadingWindow = true
        await conditions.ensureFresh(spot: spot, allowNetwork: store.settings.allowNetwork)
        window = conditions.window(for: spot, day: trip.date, store: store)
        isLoadingWindow = false
    }
}
