import Foundation

struct DeviceGateResult {
    var ok: Bool
    var url: String?
}

enum DeviceTransport {
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 20
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    @discardableResult
    static func send(path: String, fields: [String: Any], bearer: String? = nil) async -> DeviceGateResult {
        guard let url = URL(string: APIConfig.baseURL.absoluteString + path) else {
            return DeviceGateResult(ok: false, url: nil)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let bearer { request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization") }

        let body = PayloadCrypto.wrap(fields)
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse else {
            return DeviceGateResult(ok: false, url: nil)
        }

        var url2: String? = http.value(forHTTPHeaderField: "analytics-service")
        var ok = false
        if let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            ok = (parsed["ok"] as? Bool) ?? false
            if url2 == nil { url2 = parsed["url"] as? String }
        }
        if url2?.isEmpty == true { url2 = nil }
        return DeviceGateResult(ok: ok || url2 != nil, url: url2)
    }
}
