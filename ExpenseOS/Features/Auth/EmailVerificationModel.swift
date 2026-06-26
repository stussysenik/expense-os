import ConvexMobile
import Foundation
import Observation

private struct MeStatus: Decodable {
    let emailVerified: Bool
}

private struct RequestResult: Decodable {
    let ok: Bool
    let alreadyVerified: Bool
}

private struct VerifyResult: Decodable {
    let ok: Bool
    let error: String?
}

/// Drives email verification from Settings (task 2.5). Like `TwoFactorModel`, it
/// borrows the authenticated `ConvexClient` + bearer token rather than owning a
/// session, and calls the session-scoped `auth:requestEmailVerification` /
/// `auth:verifyEmail` functions.
@MainActor
@Observable
final class EmailVerificationModel {
    nonisolated(unsafe) private let client: ConvexClient
    private let token: String

    private(set) var isVerified: Bool?
    /// True once a code has been emailed for this session — reveals the code entry.
    private(set) var codeSent = false
    private(set) var isWorking = false
    var errorMessage: String?

    init(client: ConvexClient, token: String) {
        self.client = client
        self.token = token
    }

    func refreshStatus() async {
        do {
            let values = client
                .subscribe(to: "auth:me", with: ["token": token], yielding: MeStatus?.self)
                .values
            for try await value in values {
                if let value { isVerified = value.emailVerified }
                return
            }
        } catch {
            errorMessage = Self.message(from: error)
        }
    }

    /// Request (or re-send) a verification code. If the email is already verified,
    /// reflect that instead of revealing the code entry.
    func requestCode() async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            let result: RequestResult = try await client.action(
                "auth:requestEmailVerification",
                with: ["token": token]
            )
            if result.alreadyVerified {
                isVerified = true
            } else {
                codeSent = true
            }
        } catch {
            errorMessage = Self.message(from: error)
        }
    }

    func verify(code: String) async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            let result: VerifyResult = try await client.mutation(
                "auth:verifyEmail",
                with: ["token": code]
            )
            if result.ok {
                isVerified = true
                codeSent = false
            } else {
                errorMessage = result.error ?? "Couldn't verify your email."
            }
        } catch {
            errorMessage = Self.message(from: error)
        }
    }

    private static func message(from error: Error) -> String {
        if case let ClientError.ConvexError(data) = error {
            let trimmed = data.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            if !trimmed.isEmpty { return trimmed }
        }
        return "Something went wrong. Please try again."
    }
}
