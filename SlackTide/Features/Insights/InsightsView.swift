import SwiftUI

struct InsightsView: View {
    @EnvironmentObject private var store: AppStore

    private var sessionCount: Int { store.totalCompletedSessions }
    private var catches: [CatchRecord] { store.data.catches }

    var body: some View {
        NavigationStack {
            ScreenScaffold(title: "Insights",
                           subtitle: "Everything here comes from your own record",
                           trailing: AnyView(
                            NavigationLink(value: Route.settings) {
                                Image(systemName: "gearshape")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(Palette.teal)
                                    .frame(width: 44, height: 44)
                            }
                           )) {
                if sessionCount < 5 {
                    EmptyStateCard(
                        title: "More Trips Needed",
                        message: "Log at least five sessions to see your own patterns. You have \(sessionCount) so far. Until then the app has nothing of yours to work from, and it would rather say that than show you a table it made up."
                    )
                    progressCard
                } else {
                    bestConditionsCard
                    bestHoursCard
                    speciesCard
                    spotsRankedCard
                    luresCard
                    pressureVsCatchesCard
                    blanksCard
                    distanceCard
                }
            }
            .appRoutes()
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: Not enough yet

    private var progressCard: some View {
        WaveCard {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader("Where You Are")
                HStack(spacing: 18) {
                    stat("\(sessionCount)", "Sessions")
                    stat("\(catches.count)", "Fish")
                    stat("\(store.activeSpots.count)", "Spots")
                }
                LevelMeter(value: Double(sessionCount) / 5.0, color: Palette.teal)
                Text("\(max(0, 5 - sessionCount)) more to go.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.anchor.opacity(0.65))
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(Typo.numeric(26, weight: .black))
                .foregroundStyle(Palette.anchor)
            Text(label.uppercased())
                .font(Typo.small).tracking(1)
                .foregroundStyle(Palette.anchor.opacity(0.5))
        }
    }

    // MARK: Real insights

    private var snapshots: [ConditionsSnapshot] {
        catches.compactMap { $0.snapshot }
    }

    private var bestConditionsCard: some View {
        let withSnapshots = snapshots
        let falling = withSnapshots.filter { $0.pressureDirection == .falling }.count
        let rising = withSnapshots.filter { $0.pressureDirection == .rising }.count
        let steady = withSnapshots.filter { $0.pressureDirection == .steady }.count
        let total = max(1, falling + rising + steady)

        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Best Conditions for You")
            WaveCard(accent: Palette.teal) {
                VStack(alignment: .leading, spacing: 12) {
                    if withSnapshots.isEmpty {
                        Text("None of your catches carry a conditions snapshot yet. Snapshots are stored automatically when a catch is logged.")
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor.opacity(0.75))
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(headlineSentence(falling: falling, total: total))
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor)
                            .fixedSize(horizontal: false, vertical: true)
                        meterRow("Falling", falling, total, Palette.coral)
                        meterRow("Steady", steady, total, Palette.teal)
                        meterRow("Rising", rising, total, Palette.silt)

                        if let band = temperatureBand {
                            WaveDivider()
                            KeyValueRow(key: "Water temperature",
                                        value: "\(Fmt.one(band.lowerBound))–\(Fmt.one(band.upperBound)) °C",
                                        monospaced: true)
                        }
                        if let wind = commonestWind {
                            KeyValueRow(key: "Most fish in a", value: "\(wind.longName) wind")
                        }
                    }
                }
            }
        }
    }

    private func headlineSentence(falling: Int, total: Int) -> String {
        let share = Double(falling) / Double(total)
        if share >= 0.6 {
            return "\(falling) of your \(total) fish with conditions attached came on falling pressure."
        }
        if share <= 0.2 {
            return "Falling pressure is not your pattern — only \(falling) of \(total) fish came on a drop."
        }
        return "Your fish are spread fairly evenly across the barometer: \(falling) of \(total) on a drop."
    }

    private func meterRow(_ label: String, _ count: Int, _ total: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(Typo.caption).foregroundStyle(Palette.anchor.opacity(0.7))
                Spacer()
                Text("\(count)").font(Typo.numeric(13, weight: .bold)).foregroundStyle(color)
            }
            LevelMeter(value: Double(count) / Double(total), color: color)
        }
    }

    private var temperatureBand: ClosedRange<Double>? {
        let temperatures = snapshots.compactMap { $0.waterTempC }
        guard temperatures.count >= 3,
              let low = temperatures.min(), let high = temperatures.max(), high > low else { return nil }
        return low...high
    }

    private var commonestWind: Compass? {
        var counts: [Compass: Int] = [:]
        for snapshot in snapshots {
            if let wind = snapshot.windCompass { counts[wind, default: 0] += 1 }
        }
        return counts.max { $0.value < $1.value }?.key
    }

    private var bestHoursCard: some View {
        var histogram: [Int: Int] = [:]
        for record in catches {
            histogram[Calendar.current.component(.hour, from: record.time), default: 0] += 1
        }
        let best = histogram.max { $0.value < $1.value }?.key

        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Best Hours for You")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    if let best {
                        Text(String(format: "Most of your fish come between %02d:00 and %02d:00.", best, (best + 1) % 24))
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HourHistogram(counts: histogram, height: 90)
                }
            }
        }
    }

    private var speciesCard: some View {
        var bySpecies: [String: Int] = [:]
        for record in catches { bySpecies[record.species, default: 0] += 1 }
        let ranked = bySpecies.sorted { $0.value > $1.value }

        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Species by Season")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    if ranked.isEmpty {
                        Text("No catches logged yet.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.65))
                    } else {
                        ForEach(ranked.prefix(6), id: \.key) { entry in
                            KeyValueRow(key: entry.key,
                                        value: "\(entry.value) · \(seasonSpread(for: entry.key))")
                        }
                    }
                }
            }
        }
    }

    private func seasonSpread(for species: String) -> String {
        let months = catches.filter { $0.species == species }
            .map { Calendar.current.component(.month, from: $0.time) }
        guard let low = months.min(), let high = months.max() else { return "—" }
        let names = Calendar.current.shortMonthSymbols
        return low == high ? names[low - 1] : "\(names[low - 1])–\(names[high - 1])"
    }

    private var spotsRankedCard: some View {
        let ranked = store.activeSpots
            .map { spot in (spot: spot, rating: store.spotRating(spot.id) ?? 0,
                            fish: store.catches(atSpot: spot.id).count) }
            .sorted { $0.rating > $1.rating }

        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Spots Ranked by Your Results")
            WaveCard {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(ranked, id: \.spot.id) { entry in
                        HStack(spacing: 12) {
                            RatingBubble(value: store.spotRating(entry.spot.id), size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.spot.name)
                                    .font(Typo.bodyBold)
                                    .foregroundStyle(Palette.anchor)
                                Text("\(entry.fish) fish · \(store.visitCount(atSpot: entry.spot.id)) trips · \(Fmt.zero(store.hoursOnWater(atSpot: entry.spot.id))) h")
                                    .font(Typo.caption)
                                    .foregroundStyle(Palette.anchor.opacity(0.6))
                            }
                            Spacer()
                        }
                    }
                }
            }
        }
    }

    private var luresCard: some View {
        var byLure: [String: Int] = [:]
        for record in catches where !record.lure.trimmed.isEmpty {
            byLure[record.lure.trimmed, default: 0] += 1
        }
        let ranked = byLure.sorted { $0.value > $1.value }

        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Lures That Actually Worked")
            WaveCard {
                VStack(alignment: .leading, spacing: 8) {
                    if ranked.isEmpty {
                        Text("Put a lure or bait against your catches and this fills in.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.65))
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        ForEach(ranked.prefix(8), id: \.key) { entry in
                            KeyValueRow(key: entry.key, value: "\(entry.value)", monospaced: true)
                        }
                    }
                }
            }
        }
    }

    private var pressureVsCatchesCard: some View {
        let withPressure = catches.compactMap { record -> (Double, Date)? in
            guard let change = record.snapshot?.pressureChange3h else { return nil }
            return (change, record.time)
        }

        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Pressure Trend vs Catches")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    if withPressure.isEmpty {
                        Text("No catch has a pressure reading against it yet.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.65))
                    } else {
                        let average = withPressure.map { $0.0 }.reduce(0, +) / Double(withPressure.count)
                        BigNumber(value: Fmt.signed(average, decimals: 2), unit: "hPa / 3 h", size: 40,
                                  color: average < 0 ? Palette.coral : Palette.silt)
                        Text(average < -0.2
                             ? "On average the barometer was dropping when your fish took."
                             : (average > 0.2
                                ? "On average the barometer was rising when your fish took — which runs against the usual rule, and this app follows your record, not the rule."
                                : "On average the barometer was flat when your fish took."))
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor.opacity(0.8))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var blanksCard: some View {
        let blanks = store.data.trips.filter {
            $0.status == .completed && store.catches(forTrip: $0.id).isEmpty
        }

        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Trips Without a Catch", trailing: "\(blanks.count)")
            WaveCard(accent: Palette.silt) {
                VStack(alignment: .leading, spacing: 10) {
                    BigNumber(value: "\(blanks.count)", unit: "of \(store.completedTrips.count)", size: 44)
                    Text("These are not hidden. A trip that produced nothing tells the app which conditions to stop recommending on that water.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(blanks.prefix(4)) { trip in
                        NavigationLink(value: Route.trip(trip.id)) {
                            HStack {
                                Text(trip.name)
                                    .font(Typo.caption)
                                    .foregroundStyle(Palette.anchor.opacity(0.8))
                                Spacer()
                                Text(Fmt.dayMonth(trip.date))
                                    .font(Typo.numeric(12, weight: .bold))
                                    .foregroundStyle(Palette.anchor.opacity(0.5))
                            }
                        }
                    }
                }
            }
        }
    }

    private var distanceCard: some View {
        let completed = store.completedTrips
        let distance = completed.reduce(0.0) { total, trip in
            total + (trip.spotIDs.compactMap { store.spot($0)?.distanceKm }.first ?? 0) * 2
        }
        let perFish = catches.isEmpty ? nil : distance / Double(catches.count)

        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Distance Travelled per Fish")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    if let perFish, distance > 0 {
                        BigNumber(value: Fmt.one(perFish), unit: "km per fish", size: 42)
                        Text("\(Fmt.zero(distance)) km driven across \(completed.count) trips for \(catches.count) fish.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.7))
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("Put a distance from home on your spots and this works itself out.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.65))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}
