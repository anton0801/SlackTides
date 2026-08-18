import SwiftUI

/// The most honest screen in the app: it puts what was predicted next to what happened
/// and does not hide the misses. Those misses are what correct the spot's model.
struct TripRecapView: View {
    let tripID: UUID

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var conditions: ConditionsCoordinator
    @Environment(\.dismiss) private var dismiss

    @State private var recap = TripRecap()
    @State private var loaded = false
    @State private var saved = false

    private var trip: Trip? { store.trip(tripID) }
    private var spot: Spot? { store.spot(trip?.spotIDs.first) }

    private var sessions: [FishingSession] {
        store.sessions(forTrip: tripID)
    }

    private var catches: [CatchRecord] {
        store.catches(forTrip: tripID)
    }

    private var missedFromSession: Int {
        sessions.flatMap { $0.events }.filter { $0.kind == .missedTake }.count
    }

    var body: some View {
        Group {
            if let trip {
                DetailScaffold(title: "Trip Recap", subtitle: "\(trip.name) · \(Fmt.fullDate(trip.date))") {
                    hoursCard
                    resultCard
                    comparisonCard(trip)
                    notesCard
                    conditionsCard
                    saveButton(trip)
                }
            } else {
                DetailScaffold(title: "Trip Recap") {
                    ErrorCard(title: "Gone", message: "This trip is no longer here.", retryTitle: "Back") {
                        dismiss()
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear(perform: prefill)
    }

    // MARK: Cards

    private var hoursCard: some View {
        FormSection(title: "Time on the water",
                    note: sessions.isEmpty
                    ? "No live session was recorded, so put the hours in by hand."
                    : "Taken from the session you ran on the water. You can correct it.") {
            TideNumberField(title: "Hours",
                            value: Binding(get: { recap.hoursOnWater == 0 ? nil : recap.hoursOnWater },
                                           set: { recap.hoursOnWater = $0 ?? 0 }),
                            unit: "h")
            TideIntStepper(title: "Missed takes", value: $recap.missedTakes, range: 0...200)
        }
    }

    private var resultCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("What Came Out", trailing: "\(catches.count)")
            WaveCard(accent: catches.isEmpty ? Palette.silt : Palette.catchMark) {
                VStack(alignment: .leading, spacing: 10) {
                    if catches.isEmpty {
                        Text("A blank.")
                            .font(Typo.cardTitle)
                            .foregroundStyle(Palette.anchor)
                        Text("Blanks are kept and counted. They are the only way the app finds out which conditions do not work on this water.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.7))
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        ForEach(catches) { record in
                            KeyValueRow(key: Fmt.clock(record.time),
                                        value: [record.species, record.sizeText]
                                            .compactMap { $0 }
                                            .joined(separator: " · "))
                        }
                    }
                }
            }
        }
    }

    private func comparisonCard(_ trip: Trip) -> some View {
        let predicted = sessions.first?.predictedWindowText ?? recap.predictedWindowText
        let predictedPeak = sessions.first?.predictedPeakHour ?? recap.predictedPeakHour
        let actual = actualBestHour

        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Against the Predicted Window")
            WaveCard(accent: verdictColour(predictedPeak, actual)) {
                VStack(alignment: .leading, spacing: 10) {
                    if let predicted {
                        KeyValueRow(key: "The app said", value: predicted)
                    } else {
                        KeyValueRow(key: "The app said", value: "Nothing recorded")
                    }
                    if let actual {
                        KeyValueRow(key: "Fish came at",
                                    value: String(format: "%02d:00", actual),
                                    valueColor: Palette.catchMark,
                                    monospaced: true)
                    } else {
                        KeyValueRow(key: "Fish came at", value: "Nothing came")
                    }
                    Text(comparisonText(predictedPeak, actual))
                        .font(Typo.body)
                        .foregroundStyle(Palette.anchor.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var actualBestHour: Int? {
        guard !catches.isEmpty else { return nil }
        var histogram: [Int: Int] = [:]
        for record in catches {
            histogram[Calendar.current.component(.hour, from: record.time), default: 0] += 1
        }
        return histogram.max { $0.value < $1.value }?.key
    }

    private func verdictColour(_ predicted: Int?, _ actual: Int?) -> Color {
        guard let predicted, let actual else { return Palette.silt }
        return abs(predicted - actual) <= 1 ? Palette.teal : Palette.coral
    }

    private func comparisonText(_ predicted: Int?, _ actual: Int?) -> String {
        guard let actual else {
            return "Nothing came, so there is nothing to compare. The conditions of this trip are still stored and still count against this spot."
        }
        guard let predicted else {
            return "No prediction was recorded for this trip, so the app has nothing to hold itself to."
        }
        let gap = abs(predicted - actual)
        if gap == 0 { return "The app called the hour exactly." }
        if gap == 1 { return "The app was an hour out. Close enough to count." }
        return "The app was \(gap) hours out. That miss is fed back into this spot's model — it is worth more than the times it got it right."
    }

    private var notesCard: some View {
        FormSection(title: "What worked and what did not") {
            TideTextEditor(title: "What worked", text: $recap.whatWorked, minHeight: 80)
            TideTextEditor(title: "What did not", text: $recap.whatDidNot, minHeight: 80)
            TideTextEditor(title: "Anything else", text: $recap.notes, minHeight: 70)
        }
    }

    @ViewBuilder
    private var conditionsCard: some View {
        if let snapshot = sessions.first?.startSnapshot {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader("Conditions During the Session")
                WaveCard {
                    VStack(alignment: .leading, spacing: 10) {
                        SnapshotRows(snapshot: snapshot)
                    }
                }
            }
        }
    }

    private func saveButton(_ trip: Trip) -> some View {
        VStack(spacing: 10) {
            PrimaryButton(title: saved ? "Saved" : "Save the Recap", enabled: !saved) {
                var updated = trip
                var result = recap
                result.completedAt = Date()
                result.actualBestHour = actualBestHour
                result.predictedWindowText = sessions.first?.predictedWindowText ?? recap.predictedWindowText
                result.predictedPeakHour = sessions.first?.predictedPeakHour ?? recap.predictedPeakHour
                updated.recap = result
                updated.status = .completed
                store.upsert(trip: updated)
                saved = true
                Haptics.success()
            }
            if saved {
                Text("Stored. This trip now counts towards what the app knows about that spot.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.teal)
            }
        }
        .padding(.top, 4)
    }

    // MARK: Prefill

    private func prefill() {
        guard !loaded else { return }
        loaded = true
        if let existing = trip?.recap {
            recap = existing
            return
        }
        var seed = TripRecap()
        let hours = sessions.reduce(0.0) { total, session in
            guard let end = session.endedAt else { return total }
            return total + end.timeIntervalSince(session.startedAt) / 3600
        }
        seed.hoursOnWater = hours > 0 ? (hours * 10).rounded() / 10 : 0
        seed.missedTakes = missedFromSession
        seed.predictedWindowText = sessions.first?.predictedWindowText
        seed.predictedPeakHour = sessions.first?.predictedPeakHour
        recap = seed
    }
}

/// Shared read-out of a stored snapshot, used by the recap and the catch detail.
struct SnapshotRows: View {
    let snapshot: ConditionsSnapshot

    var body: some View {
        if let pressure = snapshot.pressureHpa {
            KeyValueRow(key: "Pressure",
                        value: "\(Fmt.zero(pressure)) hPa" + (snapshot.pressureChange3h.map { ", \(Fmt.signed($0)) in 3 h" } ?? ""),
                        valueColor: snapshot.pressureDirection?.color,
                        monospaced: true)
        }
        if let wind = snapshot.windSpeedMs {
            KeyValueRow(key: "Wind",
                        value: "\(Fmt.one(wind)) m/s" + (snapshot.windDirectionDeg.map { " from the \(Fmt.compassLong($0))" } ?? ""),
                        monospaced: true)
        }
        if let air = snapshot.airTempC {
            KeyValueRow(key: "Air", value: "\(Fmt.one(air)) °C", monospaced: true)
        }
        if let water = snapshot.waterTempC {
            KeyValueRow(key: "Water",
                        value: "\(Fmt.one(water)) °C" + (snapshot.source == "measured" ? " · measured by you" : ""),
                        valueColor: snapshot.source == "measured" ? Palette.teal : nil,
                        monospaced: true)
        }
        if let cloud = snapshot.cloudPercent {
            KeyValueRow(key: "Cloud", value: "\(Fmt.zero(cloud))%", monospaced: true)
        }
        if let illumination = snapshot.moonIllumination {
            KeyValueRow(key: "Moon", value: "\(Fmt.zero(illumination * 100))% lit", monospaced: true)
        }
        if let tide = snapshot.tideStage {
            KeyValueRow(key: "Tide", value: tide.title)
        }
        if let sunrise = snapshot.minutesFromSunrise {
            KeyValueRow(key: "From sunrise",
                        value: sunrise >= 0 ? "\(sunrise) min after" : "\(-sunrise) min before",
                        monospaced: true)
        }
        if snapshot.isEmpty {
            Text("No conditions were captured for this moment — the app had no data at the time.")
                .font(Typo.caption)
                .foregroundStyle(Palette.anchor.opacity(0.65))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
