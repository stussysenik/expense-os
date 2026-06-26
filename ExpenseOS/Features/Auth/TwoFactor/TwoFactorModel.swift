import ConvexMobile
import Foundation
import Observation

private struct StatusResult: Decodable {
    let enabled: Bool
    let enrolling: Bool
    let assuranceLevel: String
    let recoveryCodesRemaining: Int
}

private struct EnrollResult: Decodable {
    let secret: String
    let otpauthUri: String
}

private struct ConfirmResult: Decodable {
    let recoveryCodes: [String]
}

/// Drives TOTP enrollment / disable from Settings (two-factor-auth spec, task 3.7).
/// Owns no session of its own — it borrows the authenticated `ConvexClient` and
/// bearer token from `ConvexAuthModel` and calls the `twoFactor:*` functions.
@MainActor
@Observable
final class TwoFactorModel {
    struct Status: Equatable {
        let enabled: Bool
        let recoveryCodesRemaining: Int
    }

    /// A started-but-unconfirmed enrollment: the secret to show as a QR + manual key.
    struct Enrollment: Equatable {
        let secret: String
        let otpauthUri: String
    }

    nonisolated(unsafe) private let client: ConvexClient
    private let token: String

    private(set) var status: Status?
    private(set) var enrollment: Enrollment?
    /// The freshly-minted recovery codes, shown exactly once after confirmation.
    private(set) var recoveryCodes: [String]?
    private(set) var isWorking = false
    var errorMessage: String?

    init(client: ConvexClient, token: String) {
        self.client = client
        self.token = token
    }

    func refreshStatus() async {
        do {
            let values = client
                .subscribe(to: "twoFactor:twoFactorStatus", with: ["token": token], yielding: StatusResult?.self)
                .values
            for try await value in values {
                if let value {
                    status = Status(enabled: value.enabled, recoveryCodesRemaining: value.recoveryCodesRemaining)
                }
                return
            }
        } catch {
            errorMessage = Self.message(from: error)
        }
    }

    /// Generate a secret and present the QR/manual key for the authenticator app.
    func beginEnrollment() async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            let result: EnrollResult = try await client.mutation("twoFactor:enrollTotp", with: ["token": token])
            enrollment = Enrollment(secret: result.secret, otpauthUri: result.otpauthUri)
        } catch {
            errorMessage = Self.message(from: error)
        }
    }

    /// Confirm enrollment with the first code; on success, surface recovery codes.
    func confirm(code: String) async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            let result: ConfirmResult = try await client.mutation(
                "twoFactor:confirmTotp",
                with: ["token": token, "code": code]
            )
            recoveryCodes = result.recoveryCodes
            enrollment = nil
            await refreshStatus()
        } catch {
            errorMessage = Self.message(from: error)
        }
    }

    func cancelEnrollment() {
        enrollment = nil
        errorMessage = nil
    }

    func acknowledgeRecoveryCodes() {
        recoveryCodes = nil
    }

    func disable() async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }
        do {
            _ = try await client.mutation("twoFactor:disableTotp", with: ["token": token]) as ConvexEmptyResult
            await refreshStatus()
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

/// `{ ok: true }`-shaped responses we don't otherwise need to read.
private struct ConvexEmptyResult: Decodable {}
