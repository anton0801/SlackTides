import Foundation
import UIKit

// MARK: - Configuration

enum APIConfig {

    static let defaultBaseURL = "https://tide-app.online"

    private static let overrideKey = "slacktide.api.baseURL"

    static var baseURL: URL {
        let stored = UserDefaults.standard.string(forKey: overrideKey)
        let raw = (stored?.isEmpty == false ? stored! : defaultBaseURL)
        return URL(string: raw) ?? URL(string: defaultBaseURL)!
    }

    static func setBaseURL(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            UserDefaults.standard.removeObject(forKey: overrideKey)
        } else {
            UserDefaults.standard.set(trimmed, forKey: overrideKey)
        }
    }

    static var deviceName: String {
        UIDevice.current.name.isEmpty ? UIDevice.current.model : UIDevice.current.model
    }
}

// MARK: - Errors

enum APIError: Error, LocalizedError, Equatable {
    case offline
    case timedOut
    case unauthorized(String)
    case validation(message: String, fields: [String: String])
    case rateLimited(retryAfter: Int, message: String)
    case server(String)
    case notFound
    case decoding
    case insecureURL

    var errorDescription: String? {
        switch self {
        case .offline:
            return "No connection. Your records are safe on the device and will go up when you are back in signal."
        case .timedOut:
            return "The server did not answer in time. Nothing was lost."
        case .unauthorized(let message):
            return message
        case .validation(let message, _):
            return message
        case .rateLimited(_, let message):
            return message
        case .server(let message):
            return message
        case .notFound:
            return "That is not there any more."
        case .decoding:
            return "The server sent something this app could not read."
        case .insecureURL:
            return "The server address must start with https://."
        }
    }

    var isAuthFailure: Bool {
        if case .unauthorized = self { return true }
        return false
    }

    var fieldErrors: [String: String] {
        if case .validation(_, let fields) = self { return fields }
        return [:]
    }
}

private struct APIErrorEnvelope: Decodable {
    struct Body: Decodable {
        let code: String
        let message: String
        let fields: [String: String]?
    }
    let error: Body
}

// MARK: - Client

/// Every call carries the bearer token. There is no endpoint in this app that
/// sends user data without one.
actor APIClient {
    static let shared = APIClient()

    private let session: URLSession
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    /// Set by AuthStore. Held here so no view has to pass it around.
    private var token: String?

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 60
        configuration.waitsForConnectivity = false
        // Nothing from the API belongs in a cache on disk.
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        session = URLSession(configuration: configuration)

        encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(ISO8601.string(from: date))
        }

        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            guard let date = ISO8601.date(from: raw) else {
                throw DecodingError.dataCorruptedError(in: container,
                                                       debugDescription: "Bad timestamp: \(raw)")
            }
            return date
        }
    }

    func setToken(_ value: String?) {
        token = value
    }

    func hasToken() -> Bool { token != nil }

    // MARK: Requests

    func get<Response: Decodable>(_ path: String, query: [String: String] = [:],
                                  as type: Response.Type) async throws -> Response {
        try await send(path: path, method: "GET", query: query, body: Optional<Empty>.none, as: type)
    }

    func post<Body: Encodable, Response: Decodable>(_ path: String, body: Body,
                                                    as type: Response.Type) async throws -> Response {
        try await send(path: path, method: "POST", body: body, as: type)
    }

    func put<Body: Encodable, Response: Decodable>(_ path: String, body: Body,
                                                   as type: Response.Type) async throws -> Response {
        try await send(path: path, method: "PUT", body: body, as: type)
    }

    func patch<Body: Encodable, Response: Decodable>(_ path: String, body: Body,
                                                     as type: Response.Type) async throws -> Response {
        try await send(path: path, method: "PATCH", body: body, as: type)
    }

    func delete<Body: Encodable, Response: Decodable>(_ path: String, body: Body,
                                                      as type: Response.Type) async throws -> Response {
        try await send(path: path, method: "DELETE", body: body, as: type)
    }

    private struct Empty: Codable {}

    private func send<Body: Encodable, Response: Decodable>(
        path: String,
        method: String,
        query: [String: String] = [:],
        body: Body?,
        as type: Response.Type
    ) async throws -> Response {

        var components = URLComponents(
            url: APIConfig.baseURL.appendingPathComponent(path),
            resolvingAgainstBaseURL: false
        )
        if !query.isEmpty {
            components?.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = components?.url else { throw APIError.server("Bad request URL.") }

        // Credentials never travel unencrypted, whatever the configuration says.
        guard url.scheme?.lowercased() == "https" || Self.isLocalDevelopment(url) else {
            throw APIError.insecureURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(Self.clientVersion, forHTTPHeaderField: "X-Client-Version")
        if let token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try encoder.encode(body)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                throw APIError.offline
            case .timedOut:
                throw APIError.timedOut
            default:
                throw APIError.offline
            }
        }

        guard let http = response as? HTTPURLResponse else { throw APIError.decoding }

        if (200...299).contains(http.statusCode) {
            if data.isEmpty, let empty = EmptyResponse() as? Response { return empty }
            do {
                return try decoder.decode(Response.self, from: data)
            } catch {
                throw APIError.decoding
            }
        }

        throw Self.error(from: data, status: http.statusCode, headers: http.allHeaderFields)
    }

    // MARK: Failures

    private static func error(from data: Data, status: Int, headers: [AnyHashable: Any]) -> APIError {
        let envelope = try? JSONDecoder().decode(APIErrorEnvelope.self, from: data)
        let message = envelope?.error.message ?? "Something went wrong."

        switch status {
        case 401:
            return .unauthorized(message)
        case 403:
            return .server(message)
        case 404:
            return .notFound
        case 422:
            return .validation(message: message, fields: envelope?.error.fields ?? [:])
        case 429:
            let retry = Int((headers["Retry-After"] as? String) ?? "60") ?? 60
            return .rateLimited(retryAfter: retry, message: message)
        default:
            return .server(message)
        }
    }

    /// Allows http://localhost while developing against a machine on the desk.
    private static func isLocalDevelopment(_ url: URL) -> Bool {
        #if DEBUG
        let host = url.host?.lowercased() ?? ""
        return host == "localhost" || host == "127.0.0.1" || host.hasSuffix(".local")
        #else
        return false
        #endif
    }

    private static var clientVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "SlackTide-iOS/\(version).\(build)"
    }
}

struct EmptyResponse: Decodable {}

/// One timestamp format on both sides: ISO 8601 with milliseconds, always UTC.
enum ISO8601 {
    private static let formatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        f.timeZone = TimeZone(secondsFromGMT: 0)
        return f
    }()

    private static let fallback: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        f.timeZone = TimeZone(secondsFromGMT: 0)
        return f
    }()

    static func string(from date: Date) -> String {
        formatter.string(from: date)
    }

    static func date(from string: String) -> Date? {
        formatter.date(from: string) ?? fallback.date(from: string)
    }
}
