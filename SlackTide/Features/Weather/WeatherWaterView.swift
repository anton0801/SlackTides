import SwiftUI

/// Everything that feeds the calculation, shown plainly, with its age and its source.
struct WeatherWaterView: View {
    let spotID: UUID

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var conditions: ConditionsCoordinator
    @Environment(\.dismiss) private var dismiss

    @State private var isLoading = false
    @State private var manualTemp: Double?
    @State private var showManualEntry = false

    private var spot: Spot? { store.spot(spotID) }
    private var series: ConditionsSeries? { conditions.cached(for: spotID) }

    var body: some View {
        Group {
            if let spot {
                DetailScaffold(title: "Weather\nand Water", subtitle: spot.name) {
                    statusCard
                    pressureCard
                    windCard
                    temperatureCard(spot)
                    skyCard
                    sunMoonCard(spot)
                    tideCard(spot)
                    sourceCard
                }
            } else {
                DetailScaffold(title: "Weather and Water") {
                    ErrorCard(title: "Gone", message: "This spot no longer exists.", retryTitle: "Back") {
                        dismiss()
                    }
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { await load() }
    }

    // MARK: Cards

    @ViewBuilder
    private var statusCard: some View {
        if isLoading && series == nil {
            LoadingCard(message: "Asking for the pressure trace…")
        } else if series == nil {
            ErrorCard(title: "No data yet",
                      message: statusMessage,
                      retryTitle: "Try again") {
                Task { await load(force: true) }
            }
        } else if let series, series.isStale {
            WaveCard(accent: Palette.sun) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Last update \(series.ageText)")
                        .font(Typo.bodyBold)
                        .foregroundStyle(Palette.anchor)
                    Text("Sun, moon and tide are worked out on the device and are never stale. Pressure, wind and water temperature are from that last update.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                    SecondaryButton(title: "Refresh") { Task { await load(force: true) } }
                }
            }
        }
    }

    private var statusMessage: String {
        if case .failed(let message) = conditions.status(for: spotID) { return message }
        if !store.settings.allowNetwork {
            return ConditionsError.networkOff.localizedDescription
        }
        return ConditionsError.offline.localizedDescription
    }

    private var pressureCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Pressure and Its Trend", trailing: "the main factor")
            WaveCard(accent: Palette.coral) {
                VStack(alignment: .leading, spacing: 12) {
                    if let now = series?.pressure(at: Date()) {
                        HStack(alignment: .lastTextBaseline) {
                            BigNumber(value: Fmt.zero(now), unit: "hPa", size: 52)
                            Spacer()
                            if let change = series?.pressureChange(at: Date(), overHours: 9) {
                                let direction: PressureDirection = change <= -0.7 ? .falling
                                    : (change >= 0.7 ? .rising : .steady)
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(direction.title.uppercased())
                                        .font(Typo.section).tracking(1.4)
                                        .foregroundStyle(direction.color)
                                    Text("\(Fmt.signed(change)) in 9 h")
                                        .font(Typo.numeric(14, weight: .bold))
                                        .foregroundStyle(Palette.anchor.opacity(0.7))
                                }
                            }
                        }
                    }
                    PressureTrace(series: series, height: 90)
                    if let change3 = series?.pressureChange(at: Date(), overHours: 3) {
                        KeyValueRow(key: "Last 3 hours", value: "\(Fmt.signed(change3)) hPa", monospaced: true)
                    }
                    if let change24 = series?.pressureChange(at: Date(), overHours: 24) {
                        KeyValueRow(key: "Last 24 hours", value: "\(Fmt.signed(change24)) hPa", monospaced: true)
                    }
                }
            }
        }
    }

    private var windCard: some View {
        let hour = series?.hour(at: Date())
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Wind")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    if let speed = hour?.windSpeedMs {
                        HStack(alignment: .lastTextBaseline) {
                            BigNumber(value: Fmt.one(speed), unit: "m/s", size: 44)
                            Spacer()
                            if let degrees = hour?.windDirectionDeg {
                                VStack(alignment: .trailing, spacing: 2) {
                                    Image(systemName: "arrow.up")
                                        .font(.system(size: 20, weight: .black))
                                        .rotationEffect(.degrees(degrees + 180))
                                        .foregroundStyle(Palette.teal)
                                    Text("from the \(Fmt.compassLong(degrees))")
                                        .font(Typo.caption)
                                        .foregroundStyle(Palette.anchor.opacity(0.7))
                                }
                            }
                        }
                        if let spot, !spot.bestWinds.isEmpty, let degrees = hour?.windDirectionDeg {
                            let compass = Compass.from(degrees: degrees)
                            Text(spot.bestWinds.contains(compass)
                                 ? "This is one of the directions you marked as working here."
                                 : "Not one of the directions you marked as working here.")
                                .font(Typo.caption)
                                .foregroundStyle(spot.bestWinds.contains(compass) ? Palette.teal : Palette.anchor.opacity(0.65))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        Text("No wind data.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.65))
                    }
                }
            }
        }
    }

    private func temperatureCard(_ spot: Spot) -> some View {
        let hour = series?.hour(at: Date())
        let measured = store.manualWaterTemp(spotID: spotID)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Air and Water")
            WaveCard(accent: measured != nil ? Palette.teal : nil) {
                VStack(alignment: .leading, spacing: 12) {
                    if let air = hour?.airTempC {
                        KeyValueRow(key: "Air", value: "\(Fmt.one(air)) °C", monospaced: true)
                    }
                    if let measured {
                        KeyValueRow(key: "Water",
                                    value: "\(Fmt.one(measured.celsius)) °C",
                                    valueColor: Palette.teal, monospaced: true)
                        Text("Measured by You · \(Fmt.relativeDay(measured.takenAt)) at \(Fmt.clock(measured.takenAt))")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.teal)
                        if let network = hour?.waterTempC {
                            Text("The network says \(Fmt.one(network)) °C. Yours is used instead.")
                                .font(Typo.caption)
                                .foregroundStyle(Palette.anchor.opacity(0.6))
                        }
                    } else if let water = hour?.waterTempC {
                        KeyValueRow(key: "Water", value: "\(Fmt.one(water)) °C", monospaced: true)
                    } else {
                        Text("No water temperature. Freshwater spots rarely have one from the network — take it with a thermometer.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.7))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if showManualEntry {
                        TideNumberField(title: "Your reading", value: $manualTemp, unit: "°C")
                        HStack(spacing: 10) {
                            SecondaryButton(title: "Cancel") {
                                showManualEntry = false
                                manualTemp = nil
                            }
                            PrimaryButton(title: "Save", enabled: manualTemp != nil) {
                                if let manualTemp {
                                    store.addManualWaterTemp(spotID: spotID, celsius: manualTemp)
                                    Haptics.success()
                                }
                                showManualEntry = false
                                manualTemp = nil
                            }
                        }
                    } else {
                        SecondaryButton(title: "Enter a Reading") { showManualEntry = true }
                    }
                }
            }
        }
    }

    private var skyCard: some View {
        let hour = series?.hour(at: Date())
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Sky")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    if let cloud = hour?.cloudPercent {
                        KeyValueRow(key: "Cloud cover", value: "\(Fmt.zero(cloud))%", monospaced: true)
                    }
                    if let rain = hour?.precipitationMm {
                        KeyValueRow(key: "Precipitation", value: "\(Fmt.one(rain)) mm", monospaced: true)
                    }
                    if hour == nil {
                        Text("No sky data right now.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.65))
                    }
                }
            }
        }
    }

    private func sunMoonCard(_ spot: Spot) -> some View {
        let astro = Astro.day(for: Date(), latitude: spot.latitude, longitude: spot.longitude)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Sun and Moon", trailing: "on the device, always available")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    if let sunrise = astro.sunrise {
                        KeyValueRow(key: "Sunrise", value: Fmt.clock(sunrise), monospaced: true)
                    }
                    if let sunset = astro.sunset {
                        KeyValueRow(key: "Sunset", value: Fmt.clock(sunset), monospaced: true)
                    }
                    if let minutes = astro.daylightMinutes {
                        KeyValueRow(key: "Daylight", value: Fmt.duration(minutes: minutes), monospaced: true)
                    }
                    KeyValueRow(key: "Moon phase", value: astro.phase.name)
                    KeyValueRow(key: "Illuminated",
                                value: "\(Fmt.zero(astro.phase.illumination * 100))%", monospaced: true)
                    if let moonrise = astro.moonrise {
                        KeyValueRow(key: "Moonrise", value: Fmt.clock(moonrise), monospaced: true)
                    }
                    if let moonset = astro.moonset {
                        KeyValueRow(key: "Moonset", value: Fmt.clock(moonset), monospaced: true)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func tideCard(_ spot: Spot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Tide")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    if !spot.waterType.usesTide {
                        Text("No tide data for this spot. Freshwater spots do not need it.")
                            .font(Typo.body)
                            .foregroundStyle(Palette.anchor.opacity(0.75))
                            .fixedSize(horizontal: false, vertical: true)
                    } else if let events = TideModel.events(onDay: Date(), for: spot) {
                        ForEach(events) { event in
                            KeyValueRow(key: "\(event.title) water",
                                        value: Fmt.clock(event.time),
                                        valueColor: event.isHigh ? Palette.teal : Palette.silt,
                                        monospaced: true)
                        }
                        Text("Worked out from the moon and the lunitidal interval on this spot. Not an official tide table.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.6))
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("No tide times for this spot yet. Add its lunitidal interval — the delay between the moon crossing overhead and high water here — in the spot editor.")
                            .font(Typo.body)
                            .foregroundStyle(Palette.coral)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var sourceCard: some View {
        WaveCard {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader("Where This Comes From")
                Text(WeatherSource.attribution)
                    .font(Typo.caption)
                    .foregroundStyle(Palette.anchor.opacity(0.7))
                Text("Pressure history, wind, air and water temperature, cloud and rain are requested for this spot's coordinates — once when you ask for them, and at most once a day otherwise. Sunrise, sunset, moon phase and position, and tide are calculated on the device and need no network at all.")
                    .font(Typo.caption)
                    .foregroundStyle(Palette.anchor.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
                if let series {
                    KeyValueRow(key: "Cached hours", value: "\(series.hours.count)", monospaced: true)
                    KeyValueRow(key: "Last update", value: series.ageText)
                }
            }
        }
    }

    private func load(force: Bool = false) async {
        guard let spot else { return }
        isLoading = true
        await conditions.ensureFresh(spot: spot, allowNetwork: store.settings.allowNetwork, force: force)
        isLoading = false
    }
}
