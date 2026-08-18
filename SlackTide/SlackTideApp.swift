import SwiftUI

@main
struct SlackTideApp: App {
    
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = AppStore()
    @StateObject private var conditions = ConditionsCoordinator()
    @StateObject private var auth = AuthStore()
    @StateObject private var sync = SyncEngine()
    @StateObject private var bootstrap = AppBootstrap()
    @StateObject private var networkGate = NetworkGate()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(conditions)
                .environmentObject(auth)
                .environmentObject(sync)
                .environmentObject(bootstrap)
                .environmentObject(networkGate)
                .preferredColorScheme(.light)
                .tint(Palette.teal)
                .task {
                    await auth.restore()
                    await sync.syncIfNeeded(store: store, auth: auth)
                }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                Task {
                    await sync.syncIfNeeded(store: store, auth: auth)
                    await DeviceReporter.reportPushTokenIfNeeded()
                }
            default:
                store.saveNow()
                Task { await sync.syncIfNeeded(store: store, auth: auth) }
            }
        }
    }
}
