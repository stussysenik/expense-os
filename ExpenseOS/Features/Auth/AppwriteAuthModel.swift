import Appwrite
import ExpenseOSCore
import Foundation
import Observation

@MainActor
@Observable
final class AppwriteAuthModel {
    enum State: Equatable {
        case loading
        case signedOut
        case awaitingTwoFactor(email: String, userId: String)
        case signedIn(email: String, userId: String)
    }

    private(set) var state: State = .loading
    private(set) var errorMessage: String?
    private(set) var isWorking = false

    let client: Client
    private let account: Account
    private let sessionStore: KeychainSessionStore

    init(sessionStore: KeychainSessionStore = KeychainSessionStore()) {
        self.client = Client()
            .setEndpoint(AppConfig.appwriteEndpoint.absoluteString)
            .setProject(AppConfig.appwriteProjectID)
        self.account = Account(client)
        self.sessionStore = sessionStore
    }

    func clearError() {
        errorMessage = nil
    }

    func bootstrap() async {
        guard let sessionSecret = sessionStore.read() else {
            state = .signedOut
            return
        }
        _ = client.setSession(sessionSecret)
        do {
            let user = try await account.get()
            if user.mfa ?? false {
                state = .awaitingTwoFactor(email: user.email, userId: user.id)
            } else {
                state = .signedIn(email: user.email, userId: user.id)
            }
        } catch {
            sessionStore.clear()
            state = .signedOut
        }
    }

    func signIn(email: String, password: String) async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }

        do {
            let session = try await account.createEmailPasswordSession(email: email, password: password)
            sessionStore.save(session.secret)

            let user = try await account.get()
            if user.mfa ?? false {
                state = .awaitingTwoFactor(email: user.email, userId: user.id)
            } else {
                state = .signedIn(email: user.email, userId: user.id)
            }
        } catch {
            sessionStore.clear()
            errorMessage = Self.message(from: error)
        }
    }

    func signUp(email: String, password: String) async {
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }

        do {
            _ = try await account.create(userId: ID.unique(), email: email, password: password)
            let session = try await account.createEmailPasswordSession(email: email, password: password)
            sessionStore.save(session.secret)
            state = .signedIn(email: email, userId: session.userId)
        } catch {
            errorMessage = Self.message(from: error)
        }
    }

    func signOut() async {
        _ = try? await account.deleteSessions()
        sessionStore.clear()
        errorMessage = nil
        state = .signedOut
    }

    func requestPasswordReset(email: String) async -> String? {
        do {
            _ = try await account.createRecovery(email: email, url: "expenseos://reset-password")
            return nil
        } catch {
            return Self.message(from: error)
        }
    }

    func verifyTwoFactor(code: String) async {
        guard case .awaitingTwoFactor(let email, let userId) = state else { return }
        isWorking = true
        errorMessage = nil
        defer { isWorking = false }

        do {
            let challenge = try await account.createMfaChallenge(factor: .totp)
            try await account.updateMfaChallenge(challengeId: challenge.id, otp: code)
            state = .signedIn(email: email, userId: userId)
        } catch {
            errorMessage = Self.message(from: error)
        }
    }

    func confirmPasswordReset(userId: String, code: String, newPassword: String) async -> String? {
        do {
            try await account.updateRecovery(userId: userId, secret: code, password: newPassword)
            return nil
        } catch {
            return Self.message(from: error)
        }
    }

    private static func message(from error: Error) -> String {
        if let appwriteError = error as? AppwriteError {
            return appwriteError.message
        }
        return "Something went wrong. Please try again."
    }
}
