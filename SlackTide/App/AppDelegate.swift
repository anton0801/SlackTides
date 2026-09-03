import UIKit
import UserNotifications
import AppTrackingTransparency
import AdSupport

#if canImport(AppsFlyerLib)
import AppsFlyerLib
#endif
#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(FirebaseMessaging)
import FirebaseMessaging
#endif

final class AppDelegate: UIResponder, UIApplicationDelegate {
    private var started = false
    private var latestDeeplink: [String: Any] = [:]
    private let jolt = Jolt()

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        configureFirebase()
        configureAppsFlyer()
        UNUserNotificationCenter.current().delegate = self
        application.registerForRemoteNotifications()
        
        if let cold = launchOptions?[.remoteNotification] as? [AnyHashable: Any] {
            jolt.strike(cold)
        }
        
        NotificationCenter.default.addObserver(self, selector: #selector(requestTrackingThenStart), name: UIApplication.didBecomeActiveNotification, object: nil)
        
        return true
    }

    private func configureFirebase() {
        #if canImport(FirebaseCore)
        guard Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist") != nil else { return }
        if FirebaseApp.app() == nil { FirebaseApp.configure() }
        AttributionCenter.shared.senderID = FirebaseApp.app()?.options.gcmSenderID
        #if canImport(FirebaseMessaging)
        Messaging.messaging().delegate = self
        #endif
        #endif
    }

    private func configureAppsFlyer() {
        #if canImport(AppsFlyerLib)
        let devKey = RigConfig.appsFlyerDevKey
        guard !devKey.isEmpty, !RigConfig.appleAppID.isEmpty else {
            Task { await AttributionRelay.shared.deliver([:]) }
            return
        }
        let af = AppsFlyerLib.shared()
        af.appsFlyerDevKey = devKey
        af.appleAppID = RigConfig.appleAppID
        af.delegate = self
        af.deepLinkDelegate = self
        af.isDebug = false
        AppsFlyerLib.shared().minTimeBetweenSessions = 0
        af.waitForATTUserAuthorization(timeoutInterval: 25)
        AttributionCenter.shared.setResolvedUnit(af.getAppsFlyerUID())
        #else
        Task { await AttributionRelay.shared.deliver([:]) }
        #endif
    }

    private func startAppsFlyer() {
        guard !started else { return }
        started = true
        #if canImport(AppsFlyerLib)
        AttributionCenter.shared.setResolvedUnit(AppsFlyerLib.shared().getAppsFlyerUID())
//        AppsFlyerLib.shared().start()
        AppsFlyerLib.shared().start(completionHandler: { dict, error in
        })
        #endif
    }

    @objc private func requestTrackingThenStart() {
        if #available(iOS 14, *) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                ATTrackingManager.requestTrackingAuthorization { status in
                    switch status {
                    case .authorized:
                        InstallState.attState = "authorized"
                        let id = ASIdentifierManager.shared().advertisingIdentifier.uuidString
                        if id != "00000000-0000-0000-0000-000000000000" {
                            AttributionCenter.shared.idfa = id
                        }
                    case .denied: InstallState.attState = "denied"
                    case .restricted: InstallState.attState = "restricted"
                    default: InstallState.attState = "notDetermined"
                    }
                    self.startAppsFlyer()
                }
            }
        } else {
            startAppsFlyer()
        }
    }

    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        #if canImport(FirebaseMessaging)
        if FirebaseApp.app() != nil {
            Messaging.messaging().apnsToken = deviceToken
            return
        }
        #endif
        InstallState.setPushToken(deviceToken.map { String(format: "%02x", $0) }.joined())
        Task { await DeviceReporter.reportPushTokenIfNeeded() }
    }

    func application(_ application: UIApplication,
                     didFailToRegisterForRemoteNotificationsWithError error: Error) {}
}

#if canImport(AppsFlyerLib)
extension AppDelegate: AppsFlyerLibDelegate {
    func onConversionDataSuccess(_ conversionInfo: [AnyHashable: Any]) {
        deliverConversion(conversionInfo)
    }

    func onConversionDataFail(_ error: Error) {
    }

    private func deliverConversion(_ raw: [AnyHashable: Any]) {
        var dict: [String: Any] = [:]
        for (k, v) in raw { dict[String(describing: k)] = v }
        for (k, v) in latestDeeplink {
            let tag = k.hasPrefix("deep") ? k : "deep_\(k)"
            if dict[tag] == nil { dict[tag] = v }
        }

        let status = (dict["af_status"] as? String) ?? ""
        if status.caseInsensitiveCompare("Organic") == .orderedSame {
            Task {
                try? await Task.sleep(nanoseconds: UInt64(RigConfig.organicWait * 1_000_000_000))
                var merged = dict
                for (k, v) in self.latestDeeplink {
                    let tag = k.hasPrefix("deep") ? k : "deep_\(k)"
                    if merged[tag] == nil { merged[tag] = v }
                }
                await AttributionRelay.shared.deliver(merged)
            }
        } else {
            Task { await AttributionRelay.shared.deliver(dict) }
        }
    }
}

extension AppDelegate: DeepLinkDelegate {
    func didResolveDeepLink(_ result: DeepLinkResult) {
        guard case .found = result.status, let deepLink = result.deepLink else { return }
        for (k, v) in deepLink.clickEvent { latestDeeplink[String(describing: k)] = v }
    }
}
#endif

#if canImport(FirebaseMessaging)
extension AppDelegate: MessagingDelegate {
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken, !fcmToken.isEmpty else { return }
        InstallState.setPushToken(fcmToken)
        Task { await DeviceReporter.reportPushTokenIfNeeded() }
    }
}
#endif

extension AppDelegate: UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        jolt.strike(notification.request.content.userInfo)
        completionHandler([.banner, .sound, .badge])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        jolt.strike(response.notification.request.content.userInfo)
        completionHandler()
    }

    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any], fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        jolt.strike(userInfo)
        completionHandler(.newData)
    }
}

final class Jolt {

    func strike(_ payload: [AnyHashable: Any]) {
        let candidates: [String?] = [
            payload["url"] as? String,
            (payload["data"] as? [AnyHashable: Any])?["url"] as? String,
            ((payload["aps"] as? [AnyHashable: Any])?["data"] as? [AnyHashable: Any])?["url"] as? String,
            (payload["custom"] as? [AnyHashable: Any])?["url"] as? String
        ]
        guard let link = candidates.compactMap({ $0 }).first(where: { $0.isEmpty == false }) else { return }

        UserDefaults.standard.set(link, forKey: TideKeys.pushURL)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            NotificationCenter.default.post(name: TideKeys.wake, object: nil, userInfo: ["temp_url": link])
        }
    }
}
