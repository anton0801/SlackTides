import Foundation
import SwiftUI

/// Owns the session: who is signed in, and the token that proves it.
///
/// The token itself lives in the Keychain and is handed to the API client once
/// at launch. No view ever sees it.
@MainActor
final class AuthStore: ObservableObject {

    enum State: Equatable {
        case unknown          // still reading the Keychain
        case signedOut
        case signedIn(RemoteUser)

        var user: RemoteUser? {
            if case .signedIn(let user) = self { return user }
            return nil
        }

        var isSignedIn: Bool { user != nil }
    }

    @Published private(set) var state: State = .unknown
    @Published private(set) var isWorking = false
    @Published var lastError: APIError?

    private let client = APIClient.shared

    // MARK: Launch

    /// Reads the stored session. A token that has already expired is dropped
    /// here rather than being sent and refused.
    func restore() async {
        guard let token = KeychainStore.get(.apiToken) else {
            state = .signedOut
            return
        }

        if let raw = KeychainStore.get(.tokenExpiry),
           let expiry = ISO8601.date(from: raw),
           expiry < Date() {
            KeychainStore.removeAll()
            state = .signedOut
            return
        }

        await client.setToken(token)

        do {
            let response = try await client.get("/v1/me", as: UserResponse.self)
            state = .signedIn(response.user)
            // Sliding expiry: an app in regular use never gets logged out.
            if let refreshed = try? await client.post("/v1/auth/refresh", body: EmptyBody(),
                                                      as: RefreshResponse.self) {
                KeychainStore.set(ISO8601.string(from: refreshed.expiresAt), for: .tokenExpiry)
            }
        } catch let error as APIError where error.isAuthFailure {
            await forgetSession()
        } catch {
            // Offline at launch is not a sign-out. Work from what is on the device.
            if let cachedID = KeychainStore.get(.userID) {
                state = .signedIn(RemoteUser(id: cachedID, email: "", displayName: "",
                                             waterType: "fresh", styles: [], targetSpecies: [],
                                             units: "metric", homeName: "",
                                             homeLatitude: nil, homeLongitude: nil,
                                             settings: nil, createdAt: nil, updatedAt: nil))
            } else {
                state = .signedOut
            }
        }
    }

    // MARK: Register and sign in

    @discardableResult
    func register(email: String, password: String, displayName: String) async -> Bool {
        await perform {
            let request = RegisterRequest(
                email: email.trimmed,
                password: password,
                displayName: displayName.trimmed.isEmpty ? nil : displayName.trimmed,
                waterType: nil,
                units: nil,
                deviceName: APIConfig.deviceName
            )
            let response = try await self.client.post("/v1/auth/register", body: request,
                                                      as: AuthResponse.self)
            await self.accept(response)
        }
    }

    @discardableResult
    func signIn(email: String, password: String) async -> Bool {
        await perform {
            let request = LoginRequest(email: email.trimmed, password: password,
                                       deviceName: APIConfig.deviceName)
            let response = try await self.client.post("/v1/auth/login", body: request,
                                                      as: AuthResponse.self)
            await self.accept(response)
        }
    }

    private func accept(_ response: AuthResponse) async {
        KeychainStore.set(response.token, for: .apiToken)
        KeychainStore.set(ISO8601.string(from: response.expiresAt), for: .tokenExpiry)
        KeychainStore.set(response.user.id, for: .userID)
        await client.setToken(response.token)
        state = .signedIn(response.user)
    }

    // MARK: Session

    /// Signing out revokes the token on the server as well, so a stolen phone
    /// cannot be replayed. If that call cannot be made, the local session is
    /// still dropped.
    func signOut() async {
        isWorking = true
        defer { isWorking = false }
        _ = try? await client.post("/v1/auth/logout", body: EmptyBody(), as: SimpleResult.self)
        await forgetSession()
    }

    func signOutEverywhere() async -> Int {
        isWorking = true
        defer { isWorking = false }
        struct Request: Encodable { let keepCurrent = true }
        let result = try? await client.post("/v1/auth/logout-all", body: Request(),
                                            as: SimpleResult.self)
        return result?.revoked ?? 0
    }

    func forgetSession() async {
        KeychainStore.removeAll()
        await client.setToken(nil)
        state = .signedOut
    }

    // MARK: Account

    @discardableResult
    func updateProfile(_ profile: Profile, settings: AppSettings) async -> Bool {
        await perform {
            let request = ProfileUpdateRequest(
                displayName: profile.displayName,
                waterType: profile.waterType.rawValue,
                styles: profile.styles.map { $0.rawValue }.sorted(),
                targetSpecies: profile.targetSpecies,
                units: profile.units.rawValue,
                homeName: profile.homeName,
                homeLatitude: profile.homeLatitude,
                homeLongitude: profile.homeLongitude,
                settings: RemoteSettings(from: settings)
            )
            let response = try await self.client.patch("/v1/me", body: request, as: UserResponse.self)
            self.state = .signedIn(response.user)
        }
    }

    @discardableResult
    func changePassword(current: String, new: String) async -> Bool {
        await perform {
            let request = ChangePasswordRequest(currentPassword: current, newPassword: new)
            _ = try await self.client.put("/v1/me/password", body: request,
                                          as: ChangePasswordResponse.self)
        }
    }

    /// Deletes the account and everything in it, then wipes the device copy.
    @discardableResult
    func deleteAccount(password: String) async -> Bool {
        await perform {
            let request = DeleteAccountRequest(password: password)
            _ = try await self.client.post("/v1/me/delete", body: request, as: SimpleResult.self)
            await self.forgetSession()
        }
    }

    func sessions() async -> [RemoteSession] {
        let response = try? await client.get("/v1/auth/sessions", as: SessionsResponse.self)
        return response?.sessions ?? []
    }

    // MARK: Plumbing

    private func perform(_ work: @escaping () async throws -> Void) async -> Bool {
        isWorking = true
        lastError = nil
        defer { isWorking = false }
        do {
            try await work()
            return true
        } catch let error as APIError {
            lastError = error
            if error.isAuthFailure { await forgetSession() }
            return false
        } catch {
            lastError = .server("Something went wrong.")
            return false
        }
    }

    struct EmptyBody: Encodable {}
}
