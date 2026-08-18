import Foundation

enum InstallState {
    static var fallbackUnit: String {
        let d = UserDefaults.standard
        if let existing = d.string(forKey: RigKeys.unit), !existing.isEmpty {
            return existing
        }
        let fresh = "ST-" + UUID().uuidString
        d.set(fresh, forKey: RigKeys.unit)
        return fresh
    }

    static var pushToken: String? {
        UserDefaults.standard.string(forKey: RigKeys.relay)
    }

    static func setPushToken(_ token: String) {
        UserDefaults.standard.set(token, forKey: RigKeys.relay)
    }

    static var forwardedPushToken: String? {
        UserDefaults.standard.string(forKey: RigKeys.relayAck)
    }

    static func markForwarded(_ token: String) {
        UserDefaults.standard.set(token, forKey: RigKeys.relayAck)
    }

    static var attState: String {
        get { UserDefaults.standard.string(forKey: RigKeys.att) ?? "notDetermined" }
        set { UserDefaults.standard.set(newValue, forKey: RigKeys.att) }
    }
}
