import Foundation
import Observation
import Security

// ─── Configuration ────────────────────────────────────────────────────────────
// Replace with your app's Clerk publishable key from dashboard.clerk.com.
// The FAPI domain is encoded in the key itself.
private let clerkPublishableKey = Bundle.main.object(
    forInfoDictionaryKey: "ClerkPublishableKey"
) as? String ?? ""

// Derive Clerk FAPI base URL from publishable key:
// pk_test_<base64domain> or pk_live_<base64domain>
private func clerkFAPIBase(key: String) -> String {
    let segments = key.split(separator: "_")  // ["pk", "test", "<base64>"]
    guard segments.count == 3,
          let b64 = segments.last,
          let data = Data(base64Encoded: String(b64).padding(
              toLength: ((b64.count + 3) / 4) * 4,
              withPad: "=",
              startingAt: 0
          )),
          let domain = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .init(charactersIn: "$"))
    else { return "https://clerk.accounts.dev" }
    return "https://\(domain)"
}

// ─── Keychain helpers ─────────────────────────────────────────────────────────
private enum Keychain {
    static let service = "com.s3nik.expenseos.clerk"

    static func save(_ value: String, key: String) {
        let data = Data(value.utf8)
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: key,
        ]
        SecItemDelete(query as CFDictionary)
        SecItemAdd(query.merging([kSecValueData: data]) { $1 } as CFDictionary, nil)
    }

    static func load(key: String) -> String? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: key,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]
        var ref: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &ref) == errSecSuccess,
              let data = ref as? Data
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(key: String) {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: key,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// ─── ClerkSession ─────────────────────────────────────────────────────────────

/// Manages a Clerk sign-in session via FAPI (Frontend API) REST calls.
///
/// Usage:
/// 1. Call `signIn(email:password:)` — sets `needsSecondFactor` if TOTP is enrolled.
/// 2. If `needsSecondFactor`, call `verifyTOTP(code:)` to complete sign-in.
/// 3. Observe `sessionToken` — it's non-nil when authenticated and persisted to Keychain.
/// 4. Pass `sessionToken` as `Authorization: Bearer <token>` on every backend request.
@MainActor
@Observable
final class ClerkSession {
    private(set) var sessionToken: String? = Keychain.load(key: "session_token")
    private(set) var userID: String? = Keychain.load(key: "user_id")
    private(set) var needsSecondFactor = false
    private(set) var errorMessage: String?
    private(set) var isBusy = false

    private var signInID: String?
    private let base: String

    var isAuthenticated: Bool { sessionToken != nil }

    init() {
        self.base = clerkFAPIBase(key: clerkPublishableKey)
    }

    // MARK: - Public API

    func signIn(email: String, password: String) async {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        do {
            // Step 1: create sign-in attempt
            let create: [String: Any] = [
                "identifier": email,
                "strategy": "password",
                "password": password,
            ]
            let attempt = try await post("/v1/client/sign_ins", body: create)
            let id = attempt["id"] as? String ?? ""
            let status = attempt["status"] as? String ?? ""

            if status == "complete" {
                try commitSession(from: attempt)
            } else if status == "needs_second_factor" {
                signInID = id
                needsSecondFactor = true
            } else {
                errorMessage = "Unexpected status: \(status)"
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func verifyTOTP(code: String) async {
        guard let signInID else {
            errorMessage = "No active sign-in session."
            return
        }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        do {
            let body: [String: Any] = ["strategy": "totp", "code": code]
            let result = try await post(
                "/v1/client/sign_ins/\(signInID)/attempt_second_factor",
                body: body
            )
            try commitSession(from: result)
            needsSecondFactor = false
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signOut() {
        sessionToken = nil
        userID = nil
        signInID = nil
        needsSecondFactor = false
        Keychain.delete(key: "session_token")
        Keychain.delete(key: "user_id")
    }

    // MARK: - Private

    private func commitSession(from response: [String: Any]) throws {
        guard let client = response["client"] as? [String: Any],
              let sessions = client["sessions"] as? [[String: Any]],
              let session = sessions.first,
              let token = (session["last_active_token"] as? [String: Any])?["jwt"] as? String,
              let uid = (session["user"] as? [String: Any])?["id"] as? String
        else { throw ClerkError.missingSessionToken }

        sessionToken = token
        userID = uid
        Keychain.save(token, key: "session_token")
        Keychain.save(uid, key: "user_id")
    }

    private func post(
        _ path: String,
        body: [String: Any]
    ) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: "\(base)\(path)")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(clerkPublishableKey, forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]

        guard (200...299).contains(status) else {
            let msg = (json["errors"] as? [[String: Any]])?.first?["message"] as? String
                ?? "Clerk FAPI error \(status)"
            throw ClerkError.apiError(msg)
        }
        return json
    }
}

enum ClerkError: LocalizedError {
    case missingSessionToken
    case apiError(String)

    var errorDescription: String? {
        switch self {
        case .missingSessionToken: "Could not retrieve session token from Clerk response."
        case .apiError(let msg): msg
        }
    }
}
