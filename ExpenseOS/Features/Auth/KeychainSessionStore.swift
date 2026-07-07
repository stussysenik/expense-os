import Foundation
import Security

/// Minimal Keychain-backed store for the opaque session token (design.md D5 —
/// tokens live in the Keychain, not the leaky app-group `SharedSnapshotStore`).
/// The token is the only secret kept on-device; everything else is re-fetched.
struct KeychainSessionStore {
    private let service: String
    private let account: String

    init(service: String = "com.s3nik.expenseos.session", account: String = "appwrite.session.token") {
        self.service = service
        self.account = account
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    func save(_ token: String) {
        let data = Data(token.utf8)
        SecItemDelete(baseQuery as CFDictionary)

        var attributes = baseQuery
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(attributes as CFDictionary, nil)
    }

    func read() -> String? {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let token = String(data: data, encoding: .utf8)
        else {
            return nil
        }
        return token
    }

    func clear() {
        SecItemDelete(baseQuery as CFDictionary)
    }
}
