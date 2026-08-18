import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var conditions: ConditionsCoordinator
    @EnvironmentObject private var auth: AuthStore
    @EnvironmentObject private var sync: SyncEngine
    @StateObject private var notifications = NotificationService.shared

    @State private var profile = Profile()
    @State private var shareURL: URL?
    @State private var confirmClearHistory = false
    @State private var confirmDeleteAll = false
    @State private var confirmClearCache = false
    @State private var exportMessage: String?
    @State private var diskUsage: Int64 = 0

    var body: some View {
        DetailScaffold(title: "Settings", subtitle: "Everything is stored on this device") {
            elsewhereCard
            profileCard
            factorsCard
            externalDataCard
            notificationsCard
            dataCard
            aboutCard
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: Binding(get: { shareURL.map { ExportFile(url: $0) } },
                             set: { shareURL = $0?.url })) { file in
            ShareFileSheet(url: file.url)
        }
        .alert("Clear history?", isPresented: $confirmClearHistory) {
            Button("Cancel", role: .cancel) { }
            Button("Clear", role: .destructive) { store.clearHistory() }
        } message: {
            Text("This removes every catch, session and completed trip, and the photos attached to them. Spots, gear and companions stay. It cannot be undone.")
        }
        .alert("Delete all app data?", isPresented: $confirmDeleteAll) {
            Button("Cancel", role: .cancel) { }
            Button("Delete everything", role: .destructive) {
                store.deleteAllData()
                conditions.clearCache()
            }
        } message: {
            Text("Spots, trips, catches, gear, companions, rules, photos and the weather cache. The app goes back to the state it was in when you installed it. It cannot be undone.")
        }
        .alert("Clear the weather cache?", isPresented: $confirmClearCache) {
            Button("Cancel", role: .cancel) { }
            Button("Clear", role: .destructive) { conditions.clearCache() }
        } message: {
            Text("Your own records are untouched. The pressure archive is downloaded again the next time you open a spot.")
        }
        .task {
            profile = store.profile
            await notifications.refreshStatus()
            diskUsage = Persistence.shared.diskUsageBytes()
        }
    }

    // MARK: The rest of the app

    private var elsewhereCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Elsewhere")
            WaveCard {
                VStack(alignment: .leading, spacing: 0) {
                    link("Account", accountSubtitle, .account)
                    WaveDivider()
                    link("Rules", "You keep, the app stores", .regulations)
                    WaveDivider()
                    link("Companions", "Who goes with you", .companions)
                    WaveDivider()
                    link("History", "Every completed trip", .history)
                    WaveDivider()
                    link("Catch Log", "Everything you have logged", .allCatches)
                    WaveDivider()
                    link("Spot Map", "All your spots, coloured by today", .map)
                }
            }
        }
    }

    private var accountSubtitle: String {
        let email = auth.state.user?.email ?? "Signed in"
        let pending = store.sync.pendingCount
        return pending == 0 ? email : "\(email) · \(pending) waiting to sync"
    }

    private func link(_ title: String, _ subtitle: String, _ route: Route) -> some View {
        NavigationLink(value: route) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(Typo.bodyBold)
                        .foregroundStyle(Palette.anchor)
                    Text(subtitle)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.6))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.anchor.opacity(0.35))
            }
            .padding(.vertical, 8)
        }
    }

    // MARK: Profile

    private var profileCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Profile")
            WaveCard {
                VStack(alignment: .leading, spacing: 16) {
                    TideTextField(title: "Display name", text: $profile.displayName,
                                  placeholder: "What the app calls you")
                    EnumChips(title: "Water type", options: WaterType.allCases,
                              label: { $0.title }, selection: $profile.waterType)
                    MultiChips(title: "Fishing style", options: FishingStyle.allCases,
                               label: { $0.title }, selection: $profile.styles)
                    TokenListField(title: "Target species",
                                   suggestions: Catalog.species(for: profile.waterType),
                                   values: $profile.targetSpecies)
                    EnumChips(title: "Units", options: UnitSystem.allCases,
                              label: { $0.title }, selection: $profile.units)
                    TideTextField(title: "Home", text: $profile.homeName, placeholder: "Home")
                    PrimaryButton(title: "Save Profile",
                                  enabled: !profile.targetSpecies.isEmpty && !profile.styles.isEmpty) {
                        store.saveProfile(profile)
                    }
                }
            }
        }
    }

    // MARK: Factors

    private var factorsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Factors in the Model", trailing: "the maths is not hidden")
            WaveCard {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Switch a factor off and the window is worked out again without it, and the explanation changes to match. Nothing here is a black box.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)

                    ForEach(FactorKind.allCases) { factor in
                        let setting = store.settings.setting(factor)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(factor.title)
                                        .font(Typo.bodyBold)
                                        .foregroundStyle(Palette.anchor)
                                    Text(factor.oneLiner)
                                        .font(Typo.caption)
                                        .foregroundStyle(Palette.anchor.opacity(0.65))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 10)
                                Toggle("", isOn: Binding(
                                    get: { setting.enabled },
                                    set: { value in store.updateSettings { $0.set(factor, enabled: value) } }
                                ))
                                .labelsHidden()
                                .tint(factor.color)
                            }
                            if setting.enabled {
                                HStack(spacing: 10) {
                                    LevelMeter(value: setting.weight / 0.4, color: factor.color, height: 8)
                                    Text("\(Int((setting.weight * 100).rounded()))%")
                                        .font(Typo.numeric(12, weight: .bold))
                                        .foregroundStyle(Palette.anchor.opacity(0.6))
                                        .frame(width: 40, alignment: .trailing)
                                }
                                Slider(value: Binding(
                                    get: { setting.weight },
                                    set: { value in store.updateSettings { $0.set(factor, weight: value) } }
                                ), in: 0.02...0.4)
                                .tint(factor.color)
                            }
                            WaveDivider()
                        }
                    }

                    SecondaryButton(title: "Reset to Defaults") {
                        store.updateSettings { settings in
                            for factor in FactorKind.allCases {
                                settings.set(factor, enabled: true)
                                settings.set(factor, weight: factor.defaultWeight)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: External data

    private var externalDataCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("External Data")
            WaveCard {
                VStack(alignment: .leading, spacing: 14) {
                    TideToggleRow(title: "Allow network requests",
                                  subtitle: "Pressure, wind and water temperature come from the network. Sun, moon and tide are worked out on the device and keep working with this off.",
                                  isOn: Binding(get: { store.settings.allowNetwork },
                                                set: { value in store.updateSettings { $0.allowNetwork = value } }))
                    KeyValueRow(key: "Source", value: "Open-Meteo")
                    KeyValueRow(key: "Requests", value: "On your action, or once a day per spot")
                    KeyValueRow(key: "Archive", value: "Kept for good")
                    KeyValueRow(key: "Forecast", value: "Refreshed after 6 hours")
                    Text("Before release, the terms of the weather and tide source have to be checked for commercial use. That check is a release blocker.")
                        .font(Typo.caption)
                        .foregroundStyle(Palette.coral)
                        .fixedSize(horizontal: false, vertical: true)
                    SecondaryButton(title: "Clear Weather Cache") { confirmClearCache = true }
                }
            }
        }
    }

    // MARK: Notifications

    private var notificationsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Notifications", trailing: "local only")
            WaveCard {
                VStack(alignment: .leading, spacing: 14) {
                    if notifications.authorization == .notDetermined {
                        Text("Reminders are scheduled on the device. Nothing is registered with a server.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.anchor.opacity(0.7))
                            .fixedSize(horizontal: false, vertical: true)
                        SecondaryButton(title: "Turn Reminders On") {
                            Task {
                                await notifications.requestAuthorization()
                                await notifications.rebuild(store: store, coordinator: conditions)
                            }
                        }
                    } else if notifications.authorization == .denied {
                        Text("Notifications are off for Slack Tide in iOS Settings. Everything else works without them.")
                            .font(Typo.caption)
                            .foregroundStyle(Palette.coral)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        toggleRow("Window opens tomorrow morning",
                                  get: { store.settings.notifyWindowTomorrow },
                                  set: { value in store.updateSettings { $0.notifyWindowTomorrow = value } })
                        toggleRow("Time to leave",
                                  get: { store.settings.notifyTimeToLeave },
                                  set: { value in store.updateSettings { $0.notifyTimeToLeave = value } })
                        toggleRow("Pressure started falling",
                                  get: { store.settings.notifyPressureFalling },
                                  set: { value in store.updateSettings { $0.notifyPressureFalling = value } })
                        toggleRow("Licence expiring and season closing",
                                  get: { store.settings.notifyLicence },
                                  set: { value in store.updateSettings { $0.notifyLicence = value } })
                        toggleRow("Log your session",
                                  get: { store.settings.notifyLogSession },
                                  set: { value in store.updateSettings { $0.notifyLogSession = value } })

                        KeyValueRow(key: "Scheduled now", value: "\(notifications.scheduledCount)", monospaced: true)
                        SecondaryButton(title: "Rebuild Reminders") {
                            Task { await notifications.rebuild(store: store, coordinator: conditions) }
                        }
                    }
                }
            }
        }
    }

    private func toggleRow(_ title: String, get: @escaping () -> Bool,
                           set: @escaping (Bool) -> Void) -> some View {
        TideToggleRow(title: title, isOn: Binding(get: get, set: set))
    }

    // MARK: Data

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Your Data")
            WaveCard {
                VStack(alignment: .leading, spacing: 14) {
                    KeyValueRow(key: "Spots", value: "\(store.data.spots.count)", monospaced: true)
                    KeyValueRow(key: "Trips", value: "\(store.data.trips.count)", monospaced: true)
                    KeyValueRow(key: "Catches", value: "\(store.data.catches.count)", monospaced: true)
                    KeyValueRow(key: "Gear", value: "\(store.data.gear.count)", monospaced: true)
                    KeyValueRow(key: "On disk",
                                value: ByteCountFormatter.string(fromByteCount: diskUsage, countStyle: .file),
                                monospaced: true)

                    if let exportMessage {
                        Text(exportMessage)
                            .font(Typo.caption)
                            .foregroundStyle(Palette.coral)
                    }

                    SecondaryButton(title: "Export Catches as CSV") {
                        exportMessage = nil
                        if let url = Export.catchesCSV(store: store) { shareURL = url }
                        else { exportMessage = "Could not write the file." }
                    }
                    SecondaryButton(title: "Export Trips as CSV") {
                        exportMessage = nil
                        if let url = Export.tripsCSV(store: store) { shareURL = url }
                        else { exportMessage = "Could not write the file." }
                    }
                    SecondaryButton(title: "Export Record as PDF") {
                        exportMessage = nil
                        if let url = Export.summaryPDF(store: store) { shareURL = url }
                        else { exportMessage = "Could not write the file." }
                    }

                    WaveDivider()

                    SecondaryButton(title: "Clear History", tint: Palette.coral) {
                        confirmClearHistory = true
                    }
                    SecondaryButton(title: "Delete All App Data", tint: Palette.coral) {
                        confirmDeleteAll = true
                    }
                }
            }
        }
    }

    // MARK: About

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("About")
            WaveCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Slack Tide")
                        .font(Typo.cardTitle)
                        .foregroundStyle(Palette.anchor)
                    Text("A window for one spot on one day, worked out from the pressure trace, the moon, the light, the wind, the water temperature and the tide — and then weighted by what has actually happened on your own water.")
                        .font(Typo.body)
                        .foregroundStyle(Palette.anchor.opacity(0.8))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(BiteWindowResult.disclaimer)
                        .font(Typo.bodyBold)
                        .foregroundStyle(Palette.coral)
                    Text(RegulationsView.boundary)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                    KeyValueRow(key: "Works without an account", value: "Yes")
                    KeyValueRow(key: "Data leaves the device", value: "Only spot coordinates, for weather")
                    Text(WeatherSource.attribution)
                        .font(Typo.caption)
                        .foregroundStyle(Palette.anchor.opacity(0.6))
                }
            }
        }
    }
}

struct ExportFile: Identifiable {
    var id: String { url.absoluteString }
    let url: URL
}
