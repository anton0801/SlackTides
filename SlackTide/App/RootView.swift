import SwiftUI

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var auth: AuthStore
    @EnvironmentObject private var sync: SyncEngine
    @EnvironmentObject private var bootstrap: AppBootstrap
    @EnvironmentObject private var networkGate: NetworkGate

    @State private var showSplash = true

    var body: some View {
        ZStack {
            TideBackground()

            if showSplash {
                if networkGate.isOffline {
                    NoInternetView().transition(.opacity)
                } else {
                    SplashView().transition(.opacity)
                }
            } else if let url = bootstrap.result.analyticsURL {
                SpecialFlowView(analyticsURL: url).transition(.opacity)
            } else {
                normalFlow.transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: showSplash)
        .animation(.easeInOut(duration: 0.35), value: stage)
        .task { await leaveSplashWhenReady() }
        .onChange(of: auth.state) { _, state in
            guard case .signedIn(let user) = state else { return }
            if let existing = store.data.accountID, existing != user.id {
                store.wipeLocalOnly(keepOnboarding: true)
            }
            store.data.accountID = user.id
            Task {
                await sync.sync(store: store, auth: auth)
                if let token = KeychainStore.get(.apiToken) {
                    await DeviceReporter.linkAccount(bearer: token)
                }
            }
        }
    }

    @ViewBuilder
    private var normalFlow: some View {
        switch stage {
        case .starting: SplashView()
        case .onboarding: OnboardingView()
        case .auth: AuthView()
        case .profile: ProfileSetupView()
        case .main: MainShell()
        }
    }

    private func leaveSplashWhenReady() async {
        networkGate.begin(onRestore: {
            Task { await bootstrap.run(networkGate: networkGate) }
        })
        await bootstrap.run(networkGate: networkGate)

        let remaining = RigConfig.minSplash - Date().timeIntervalSince(splashStart)
        if remaining > 0 {
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
        }
        await networkGate.waitUntilOnline(timeout: 3600)
        networkGate.end()
        withAnimation { showSplash = false }
    }

    private enum Stage: Equatable { case starting, onboarding, auth, profile, main }

    private var stage: Stage {
        if store.needsOnboarding { return .onboarding }
        switch auth.state {
        case .unknown: return .starting
        case .signedOut: return .auth
        case .signedIn: return store.needsProfile ? .profile : .main
        }
    }
}

private let splashStart = Date()
