import Foundation

// MARK: - Account

/// The account as the server sees it. The app's own `Profile` is built from this.
struct RemoteUser: Codable, Equatable {
    var id: String
    var email: String
    var displayName: String
    var waterType: String
    var styles: [String]
    var targetSpecies: [String]
    var units: String
    var homeName: String
    var homeLatitude: Double?
    var homeLongitude: Double?
    var settings: RemoteSettings?
    var createdAt: Date?
    var updatedAt: Date?

    func toProfile() -> Profile {
        var profile = Profile()
        profile.displayName = displayName
        profile.waterType = WaterType(rawValue: waterType) ?? .fresh
        profile.styles = Set(styles.compactMap { FishingStyle(rawValue: $0) })
        if profile.styles.isEmpty { profile.styles = [.shore] }
        profile.targetSpecies = targetSpecies
        profile.units = UnitSystem(rawValue: units) ?? .metric
        profile.homeName = homeName
        profile.homeLatitude = homeLatitude
        profile.homeLongitude = homeLongitude
        profile.createdAt = createdAt ?? Date()
        return profile
    }
}

/// Model factor weights and notification switches, carried verbatim.
struct RemoteSettings: Codable, Equatable {
    var factors: [String: FactorSetting]?
    var allowNetwork: Bool?
    var notifyWindowTomorrow: Bool?
    var notifyTimeToLeave: Bool?
    var notifyPressureFalling: Bool?
    var notifyLicence: Bool?
    var notifyLogSession: Bool?

    init(from settings: AppSettings) {
        factors = settings.factors
        allowNetwork = settings.allowNetwork
        notifyWindowTomorrow = settings.notifyWindowTomorrow
        notifyTimeToLeave = settings.notifyTimeToLeave
        notifyPressureFalling = settings.notifyPressureFalling
        notifyLicence = settings.notifyLicence
        notifyLogSession = settings.notifyLogSession
    }

    func applied(to settings: AppSettings) -> AppSettings {
        var copy = settings
        if let factors { copy.factors = factors }
        if let allowNetwork { copy.allowNetwork = allowNetwork }
        if let notifyWindowTomorrow { copy.notifyWindowTomorrow = notifyWindowTomorrow }
        if let notifyTimeToLeave { copy.notifyTimeToLeave = notifyTimeToLeave }
        if let notifyPressureFalling { copy.notifyPressureFalling = notifyPressureFalling }
        if let notifyLicence { copy.notifyLicence = notifyLicence }
        if let notifyLogSession { copy.notifyLogSession = notifyLogSession }
        return copy
    }
}

// MARK: - Auth payloads

struct RegisterRequest: Encodable {
    var email: String
    var password: String
    var displayName: String?
    var waterType: String?
    var units: String?
    var deviceName: String
}

struct LoginRequest: Encodable {
    var email: String
    var password: String
    var deviceName: String
}

struct AuthResponse: Decodable {
    var token: String
    var expiresAt: Date
    var user: RemoteUser
}

struct UserResponse: Decodable {
    var user: RemoteUser
}

struct RefreshResponse: Decodable {
    var expiresAt: Date
    var user: RemoteUser
}

struct ChangePasswordRequest: Encodable {
    var currentPassword: String
    var newPassword: String
}

struct ChangePasswordResponse: Decodable {
    var changed: Bool
    var sessionsSignedOut: Int
}

struct DeleteAccountRequest: Encodable {
    var password: String
    var confirm: String = "DELETE"
}

struct ProfileUpdateRequest: Encodable {
    var displayName: String
    var waterType: String
    var styles: [String]
    var targetSpecies: [String]
    var units: String
    var homeName: String
    var homeLatitude: Double?
    var homeLongitude: Double?
    var settings: RemoteSettings
}

struct RemoteSession: Decodable, Identifiable {
    var id: String
    var deviceName: String
    var createdAt: Date?
    var lastUsedAt: Date?
    var expiresAt: Date?
    var current: Bool
}

struct SessionsResponse: Decodable {
    var sessions: [RemoteSession]
}

struct SimpleResult: Decodable {
    var revoked: Int?
    var deleted: Bool?
}

// MARK: - Sync payloads

/// The collections are sent and received as the app's own model types, so there
/// is no second set of structs to keep in step. The server speaks the same shape.
struct SyncCollections: Codable {
    var spots: [Spot]?
    var trips: [Trip]?
    var catches: [CatchRecord]?
    var gear: [GearItem]?
    var kits: [Kit]?
    var companions: [Companion]?
    var regulations: [Regulation]?
    var sessions: [FishingSession]?
    var waterTemps: [ManualWaterTemp]?

    enum CodingKeys: String, CodingKey {
        case spots, trips, catches, gear, kits, companions, regulations, sessions
        case waterTemps = "water-temps"
    }

    var isEmpty: Bool { count == 0 }

    var count: Int {
        var total = 0
        total += spots?.count ?? 0
        total += trips?.count ?? 0
        total += catches?.count ?? 0
        total += gear?.count ?? 0
        total += kits?.count ?? 0
        total += companions?.count ?? 0
        total += regulations?.count ?? 0
        total += sessions?.count ?? 0
        total += waterTemps?.count ?? 0
        return total
    }
}

struct SyncPullRequest: Encodable {
    var since: Date?
}

struct SyncPullResponse: Decodable {
    var serverTime: Date
    var user: RemoteUser
    var collections: SyncCollections
}

struct SyncDeletion: Codable, Hashable {
    var collection: String
    var id: UUID
}

struct SyncPushRequest: Encodable {
    var collections: SyncCollections
    var deletions: [SyncDeletion]
}

struct SyncRejection: Decodable {
    var collection: String?
    var id: String?
    var reason: String?
}

struct SyncPushResponse: Decodable {
    var serverTime: Date
    var rejected: [SyncRejection]
}
