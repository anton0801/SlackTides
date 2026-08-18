import Foundation

enum NotificationOffer {
    private static var defaults: UserDefaults { .standard }

    static var shouldShow: Bool {
        if defaults.bool(forKey: RigKeys.offerDone) { return false }
        guard let firstSkip = defaults.object(forKey: RigKeys.offerFirstSkip) as? Date else {
            return true
        }
        return Date().timeIntervalSince(firstSkip) >= 3 * 86400
    }

    static func recordAccepted() {
        defaults.set(true, forKey: RigKeys.offerDone)
    }

    static func recordSkip() {
        if defaults.object(forKey: RigKeys.offerFirstSkip) as? Date == nil {
            defaults.set(Date(), forKey: RigKeys.offerFirstSkip)
        } else {
            defaults.set(true, forKey: RigKeys.offerDone)
        }
    }
}
