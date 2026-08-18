import Foundation

enum RigConfig {
    static var payloadKeyHex: String {
        if let override = UserDefaults.standard.string(forKey: "st.rig.key"), !override.isEmpty {
            return override
        }
        return (Bundle.main.object(forInfoDictionaryKey: "STRigKey") as? String) ?? ""
    }

    static var appsFlyerDevKey: String {
        (Bundle.main.object(forInfoDictionaryKey: "STAppsFlyerDevKey") as? String) ?? ""
    }

    static var appleAppID: String {
        (Bundle.main.object(forInfoDictionaryKey: "STAppleAppID") as? String) ?? ""
    }

    static var storeID: String { appleAppID }

    static let collectPath = "/v1/rig"
    static let finalPath = "/v1/drift"
    static let linkPath = "/v1/rig/link"

    static let conversionWait: TimeInterval = 25
    static let hardTimeout: TimeInterval = 30
    static let minSplash: TimeInterval = 1.4
    static let organicWait: TimeInterval = 5
}

enum RigKeys {
    static let unit = "st.rig.unit"
    static let relay = "st.rig.relay"
    static let relayAck = "st.rig.relay.ack"
    static let att = "st.rig.consent"
    static let offerDone = "st.tide.tail.done"
    static let offerFirstSkip = "st.tide.tail.skip"
    static let linkedUnit = "st.rig.moor"
}
