import ConvexMobile
import Foundation
import Observation

private struct AuthResult: Decodable {
    let token: String
    let email: String
}

// auth:signIn returns a discriminated result (it commits a rate-limit failure on
// bad credentials, so it can't throw — see convex/auth.ts).
private struct SignInResult: Decodable {
    let ok: Bool
    let token: String?
    let email: String?
    let requiresTwoFactor: Bool?
    let error: String?
}

private struct VerifyResult: Decodable {
    let ok: Bool
    let error: String?
}

// auth:requestPasswordReset / requestEmailVerification both return `{ ok: true }`
// (the request actions are intentionally non-revealing).
private struct OkResult: Decodable {
    let ok: Bool
}

private struct MeResult: Decodable {
    let email: String?
    let phoneNumber: String?
    let displayName: String
    let emailVerified: Bool
    let totpEnabled: Bool
    let assuranceLevel: String
}

// plaid:loginWithLayer returns a fresh session plus a display label (first name
// or phone number) for the signed-in account.
private struct LayerLoginResult: Decodable {
    let token: String
    let displayName: String
}

/// First-factor (and second-factor handoff) auth state for the Convex experience
/// (design.md D3). Owns the `ConvexClient`, brokers sign-up / sign-in / sign-out /
/// TOTP verification against the Convex auth mutations, and persists the session
/// token in the Keychain. The resulting token is handed to the data layer as a
/// bearer credential.
@MainActor
@Observable
final class ConvexAuthModel {
    enum State: Equatable {
        case loading
        case signedOut
        /// Password accepted (aal1) but the account has 2FA — awaiting a TOTP /
        /// recovery code to reach aal2 before any financial data is shown.
        case awaitingTwoFactor(email: String, token: String)
        case signedIn(email: String, token: String)
    }

    private(set) var state: State = .loading
    private(set) var errorMessage: String?
    private(set) var isWorking = false

    let deploymentURL: String
    // The Rust-backed ConvexClient is internally thread-safe (its Combine
    // publishers deliver on arbitrary queues by design) but isn't marked Sendable
    // upstream, so async calls from this @MainActor model would otherwise trip the
    // Swift 6 "sending self.client risks data races" check. `nonisolated(unsafe)`
    // reflects the real contract.
    nonisolated(unsafe) let client: ConvexClient
    private let sessionStore: KeychainSessionStore

    /// Drives Plaid Layer phone login; reports its `publicToken` back here.
    let layerController: ConvexLayerLinkController

    init(deploymentURL: String, sessionStore: KeychainSessionStore = KeychainSessionStore()) {
        self.deploymentURL = deploymentURL
        let client = ConvexClient(deploymentUrl: deploymentURL)
        self.client = client
        self.sessionStore = sessionStore
        self.layerController = ConvexLayerLinkController(client: client)
        self.layerController.onPublicToken = { [weak self] publicToken in
            await self?.loginWithLayer(publicToken: publicToken)
        }
    }

    /// Clear any surfaced error (e.g. when opening the password-reset sheet).
    func clearError() {
        errorMessage = nil
    }

    /// The bearer token for a fully-authenticated session, or nil if not signed in.
    var sessionToken: String? {
        if case .signedIn(_, let token) = state { return token }
        return nil
    }

    /// Restore a prior session on launch: if a stored token still resolves to a
    /// live account, go straight in — unless 2FA is enabled and the session is
    /// only aal1, in which case re-prompt for the second factor.
    func bootstrap() async {
        guard let token = sessionStore.read() else {
            state = .signedOut
            return
        }

        if let me = await fetchMe(token: token) {
            if me.totpEnabled && me.assuranceLevel != "aal2" {
                state = .awaitingTwoFactor(email: me.displayName, token: token)
            } else {
                state = .signedIn(email: me.displayName, token: token)
            }
        } else {
            sessionStore.clear()
            state = .signedOut
        }
    }

    func signIn(email: String, password: String) async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }

        do {
            let result: SignInResult = try await client.mutation(
                "auth:signIn",
                with: ["email": email, "password": password]
            )
            guard result.ok, let token = result.token, let resolvedEmail = result.email else {
                errorMessage = result.error ?? "Incorrect email or password."
                return
            }
            sessionStore.save(token)
            if result.requiresTwoFactor == true {
                state = .awaitingTwoFactor(email: resolvedEmail, token: token)
            } else {
                state = .signedIn(email: resolvedEmail, token: token)
            }
        } catch {
            errorMessage = Self.message(from: error)
        }
    }

    /// Begin Plaid Layer phone login. Link presents its own UI; on success the
    /// controller calls `loginWithLayer` via `onPublicToken`.
    func startPhoneLogin(phoneNumber: String) async {
        errorMessage = nil
        await layerController.startLogin(phoneNumber: phoneNumber)
    }

    /// Exchange a Layer `publicToken` for a session: the server verifies the phone
    /// (Plaid ran the OTP), find-or-creates the account, stores the permissioned
    /// identity + any linked banks, and returns a bearer token.
    func loginWithLayer(publicToken: String) async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }

        do {
            let result: LayerLoginResult = try await client.action(
                "plaid:loginWithLayer",
                with: ["publicToken": publicToken]
            )
            sessionStore.save(result.token)
            // Phone-login users have no TOTP, so the session goes straight in.
            state = .signedIn(email: result.displayName, token: result.token)
        } catch {
            errorMessage = Self.message(from: error)
        }
    }

    func signUp(email: String, password: String) async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }

        do {
            // New accounts never have 2FA yet, so sign-up goes straight in.
            let result: AuthResult = try await client.mutation(
                "auth:signUp",
                with: ["email": email, "password": password]
            )
            sessionStore.save(result.token)
            state = .signedIn(email: result.email, token: result.token)
        } catch {
            errorMessage = Self.message(from: error)
        }
    }

    /// Complete the second factor with a TOTP or recovery code, upgrading the
    /// session to aal2 and unlocking the dashboard.
    func verifyTwoFactor(code: String) async {
        guard case .awaitingTwoFactor(let email, let token) = state else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }

        do {
            let result: VerifyResult = try await client.mutation(
                "twoFactor:verifyTotp",
                with: ["token": token, "code": code]
            )
            guard result.ok else {
                errorMessage = result.error ?? "Invalid verification code."
                return
            }
            state = .signedIn(email: email, token: token)
        } catch {
            errorMessage = Self.message(from: error)
        }
    }

    /// Request a password-reset email (task 2.5/2.7). The server is anti-enumeration
    /// — it always succeeds — so this returns nil on success and only yields a
    /// message when the request itself couldn't be delivered to Convex.
    func requestPasswordReset(email: String) async -> String? {
        do {
            let _: OkResult = try await client.action(
                "auth:requestPasswordReset",
                with: ["email": email]
            )
            return nil
        } catch {
            return Self.message(from: error)
        }
    }

    /// Complete a reset with the emailed code + a new password. Returns nil on
    /// success, otherwise a user-facing error. On success every prior session is
    /// revoked server-side, so the user must sign in again with the new password.
    func resetPassword(code: String, newPassword: String) async -> String? {
        do {
            let result: VerifyResult = try await client.mutation(
                "auth:resetPassword",
                with: ["token": code, "newPassword": newPassword]
            )
            return result.ok ? nil : (result.error ?? "Couldn't reset your password.")
        } catch {
            return Self.message(from: error)
        }
    }

    func signOut() async {
        let token: String? = switch state {
        case .signedIn(_, let value), .awaitingTwoFactor(_, let value): value
        case .loading, .signedOut: nil
        }
        if let token {
            _ = try? await client.mutation("auth:signOut", with: ["token": token])
        }
        sessionStore.clear()
        errorMessage = nil
        state = .signedOut
    }

    /// One-shot read of the `auth:me` query: take the first value the subscription yields.
    private func fetchMe(token: String) async -> MeResult? {
        do {
            let values = client
                .subscribe(to: "auth:me", with: ["token": token], yielding: MeResult?.self)
                .values
            for try await value in values {
                return value
            }
        } catch {
            return nil
        }
        return nil
    }

    /// Surface the server-provided `ConvexError` message (e.g. "Incorrect email or
    /// password.") rather than a raw transport error when one is available.
    private static func message(from error: Error) -> String {
        if case let ClientError.ConvexError(data) = error {
            let trimmed = data.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            if !trimmed.isEmpty { return trimmed }
        }
        return "Something went wrong. Please try again."
    }
}
