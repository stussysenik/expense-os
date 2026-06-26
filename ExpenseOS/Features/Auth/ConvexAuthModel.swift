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
    let email: String
    let emailVerified: Bool
    let totpEnabled: Bool
    let assuranceLevel: String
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

    init(deploymentURL: String, sessionStore: KeychainSessionStore = KeychainSessionStore()) {
        self.deploymentURL = deploymentURL
        self.client = ConvexClient(deploymentUrl: deploymentURL)
        self.sessionStore = sessionStore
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
                state = .awaitingTwoFactor(email: me.email, token: token)
            } else {
                state = .signedIn(email: me.email, token: token)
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
