import Foundation

enum DeviceReporter {
    static func baseFields() -> [String: Any] {
        var fields: [String: Any] = [
            "unit": AttributionCenter.shared.deviceUnit,
            "hull": DeviceFacts.osVersion,
            "vessel": DeviceFacts.bundleID,
            "dialect": DeviceFacts.locale,
            "build": DeviceFacts.appVersion,
            "berth": RigConfig.storeID,
            "att": InstallState.attState
        ]
        if let sender = AttributionCenter.shared.senderID, !sender.isEmpty {
            fields["beacon"] = sender
        }
        if let token = InstallState.pushToken, !token.isEmpty {
            fields["relay"] = token
        }
        return fields
    }

    static func collect() async {
        await DeviceTransport.send(path: RigConfig.collectPath, fields: baseFields())
    }

    static func finalize(conversion: [String: Any]?) async -> DeviceGateResult {
        var fields = baseFields()
        if let idfa = AttributionCenter.shared.idfa, !idfa.isEmpty {
            fields["plate"] = idfa
        }
        if let conversion, !conversion.isEmpty {
            fields["haul"] = conversion
        }
        return await DeviceTransport.send(path: RigConfig.finalPath, fields: fields)
    }

    static func reportPushTokenIfNeeded() async {
        guard let token = InstallState.pushToken, !token.isEmpty else { return }
        guard InstallState.forwardedPushToken != token else { return }
        var fields = baseFields()
        fields["relay"] = token
        await DeviceTransport.send(path: RigConfig.collectPath, fields: fields)
        InstallState.markForwarded(token)
    }

    static func linkAccount(bearer: String) async {
        let unit = AttributionCenter.shared.deviceUnit
        let already = UserDefaults.standard.string(forKey: RigKeys.linkedUnit)
        guard already != unit else { return }
        _ = await DeviceTransport.send(path: RigConfig.linkPath, fields: ["unit": unit], bearer: bearer)
        UserDefaults.standard.set(unit, forKey: RigKeys.linkedUnit)
    }
}
