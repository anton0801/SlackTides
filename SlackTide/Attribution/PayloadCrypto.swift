import Foundation
import CryptoKit

enum PayloadCrypto {
    static var isConfigured: Bool { key() != nil }

    static func wrap(_ fields: [String: Any]) -> [String: Any] {
        guard let key = key(),
              let json = try? JSONSerialization.data(withJSONObject: sanitize(fields)),
              let sealed = try? AES.GCM.seal(json, using: key),
              let combined = sealed.combined else {
            return sanitize(fields)
        }
        return ["cipher": combined.base64EncodedString()]
    }

    private static func key() -> SymmetricKey? {
        let hex = RigConfig.payloadKeyHex
        guard hex.count == 64, let data = Data(hex: hex) else { return nil }
        return SymmetricKey(data: data)
    }

    static func sanitize(_ value: [String: Any]) -> [String: Any] {
        var out: [String: Any] = [:]
        for (k, v) in value {
            switch v {
            case let s as String: out[k] = s
            case let n as NSNumber: out[k] = n
            case let b as Bool: out[k] = b
            case let d as [String: Any]: out[k] = sanitize(d)
            case let a as [Any]: out[k] = a.compactMap { $0 as? String ?? ($0 as? NSNumber).map { "\($0)" } }
            default: out[k] = String(describing: v)
            }
        }
        return out
    }
}

extension Data {
    init?(hex: String) {
        let chars = Array(hex)
        guard chars.count % 2 == 0 else { return nil }
        var bytes = [UInt8]()
        bytes.reserveCapacity(chars.count / 2)
        var i = 0
        while i < chars.count {
            guard let b = UInt8(String(chars[i...i+1]), radix: 16) else { return nil }
            bytes.append(b)
            i += 2
        }
        self.init(bytes)
    }
}
