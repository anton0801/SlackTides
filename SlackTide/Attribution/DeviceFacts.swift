import Foundation
import UIKit

enum DeviceFacts {
    static var osVersion: String {
        "iOS " + UIDevice.current.systemVersion
    }

    static var bundleID: String {
        Bundle.main.bundleIdentifier ?? ""
    }

    static var locale: String {
        Locale.current.identifier
    }

    static var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v).\(b)"
    }
}
