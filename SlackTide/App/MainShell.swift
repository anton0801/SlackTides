import SwiftUI

enum AppTab: Int, CaseIterable, Identifiable {
    case home, spots, trips, gear, insights
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .home: return "Home"
        case .spots: return "Spots"
        case .trips: return "Trips"
        case .gear: return "Gear"
        case .insights: return "Insights"
        }
    }

    var icon: String {
        switch self {
        case .home: return "sun.horizon"
        case .spots: return "mappin.and.ellipse"
        case .trips: return "calendar"
        case .gear: return "bag"
        case .insights: return "chart.bar"
        }
    }
}

struct MainShell: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var conditions: ConditionsCoordinator
    @EnvironmentObject private var auth: AuthStore
    @EnvironmentObject private var sync: SyncEngine

    @State private var tab: AppTab = .home
    @State private var showOnWater = false

    private var tabArtwork: String {
        switch tab {
        case .home: return "slot-fish"
        case .spots: return "slot-compass"
        case .trips: return "slot-chest"
        case .gear: return "slot-lure"
        case .insights: return "slot-trident"
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            TideBackground()

            SlotAccent(asset: tabArtwork, size: 170, opacity: 0.11)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, -20)
                .padding(.bottom, 78)

            Group {
                switch tab {
                case .home: HomeView(switchTab: { tab = $0 })
                case .spots: SpotsView()
                case .trips: TripsView()
                case .gear: GearView()
                case .insights: InsightsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 0) {
                if let session = store.activeSession, !showOnWater {
                    ResumeSessionBanner(session: session) {
                        showOnWater = true
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
                WaveTabBar(selection: $tab)
            }
        }
        .fullScreenCover(isPresented: $showOnWater) {
            if let session = store.activeSession {
                OnWaterView(sessionID: session.id)
                    .environmentObject(store)
                    .environmentObject(conditions)
            } else {
                // The session was closed from somewhere else — nothing to show.
                Color.clear.onAppear { showOnWater = false }
            }
        }
        // Starting a session anywhere in the app opens the dark screen here.
        .onChange(of: store.activeSession?.id) { previous, current in
            if current != nil, previous == nil { showOnWater = true }
        }
        .onAppear {
            for spot in store.activeSpots.prefix(8) {
                conditions.loadCached(spotID: spot.id)
            }
        }
        // Settle up as soon as the main screen is reached — this is the moment
        // after sign-in and after the profile is set.
        .task { await sync.syncIfNeeded(store: store, auth: auth) }
    }
}

struct ResumeSessionBanner: View {
    let session: FishingSession
    let resume: () -> Void

    @EnvironmentObject private var store: AppStore

    var body: some View {
        Button(action: resume) {
            HStack(spacing: 12) {
                Circle()
                    .fill(Palette.catchMark)
                    .frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text("SESSION IN PROGRESS")
                        .font(Typo.small)
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.7))
                    Text(store.spot(session.spotID)?.name ?? "On the water")
                        .font(Typo.bodyBold)
                        .foregroundStyle(.white)
                }
                Spacer()
                Text("RESUME")
                    .font(Typo.small)
                    .tracking(1.2)
                    .foregroundStyle(Palette.teal)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 16).fill(Palette.nightTop))
        }
        .buttonStyle(PressableCardStyle())
    }
}

// MARK: - The tab bar

struct WaveTabBar: View {
    @Binding var selection: AppTab

    private let height: CGFloat = 88
    private let waveAmplitude: CGFloat = 10

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                TabCell(tab: tab, isActive: selection == tab) {
                    guard selection != tab else { return }
                    Haptics.select()
                    withAnimation(.easeOut(duration: 0.3)) { selection = tab }
                }
            }
        }
        .frame(height: height)
        .background(
            WavyTopShape(amplitude: waveAmplitude, period: 110)
                .fill(Palette.card)
                .ignoresSafeArea(edges: .bottom)
        )
        .overlay(
            WavyTopShape(amplitude: waveAmplitude, period: 110)
                .strokeBorder(Palette.anchor, lineWidth: 2.5)
                .ignoresSafeArea(edges: .bottom)
        )
    }
}

private struct TabCell: View {
    let tab: AppTab
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottom) {
                // Water rising in the cell — sixty per cent of its height when active.
                RisingWaveFill(progress: isActive ? 0.6 : 0, amplitude: 5, period: 48)
                    .fill(Palette.teal)

                VStack(spacing: 4) {
                    Image(systemName: tab.icon)
                        .font(.system(size: 19, weight: .semibold))
                    Text(tab.title.uppercased())
                        .font(Typo.tabLabel)
                        .tracking(0.8)
                }
                .foregroundStyle(isActive ? .white : Palette.anchor.opacity(0.5))
                .padding(.bottom, 14)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .clipShape(Rectangle())
    }
}

// MARK: - Detail screens

/// Pushed screens keep the outline title and get their own back control, because the
/// system navigation bar has no place in this design.
struct DetailScaffold<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    var titleSize: CGFloat = 32
    var trailing: AnyView? = nil
    var onBack: (() -> Void)? = nil
    @ViewBuilder var content: () -> Content

    @Environment(\.dismiss) private var dismiss
    @Environment(\.tideTheme) private var theme

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Button {
                        if let onBack { onBack() } else { dismiss() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 13, weight: .black))
                            Text("BACK")
                                .font(Typo.small)
                                .tracking(1.2)
                        }
                        .foregroundStyle(theme.muted)
                        .padding(.vertical, 6)
                        .padding(.trailing, 10)
                        .contentShape(Rectangle())
                    }
                    Spacer()
                    if let trailing { trailing }
                }
                .padding(.top, 4)

                OutlineTitle(text: title, size: titleSize)

                if let subtitle {
                    Text(subtitle)
                        .font(Typo.caption)
                        .foregroundStyle(theme.muted)
                }

                content()
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 140)
        }
    }
}
