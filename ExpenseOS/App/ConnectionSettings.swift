import Foundation
import ExpenseOSCore

enum ConnectionMode: String, CaseIterable, Identifiable {
    case mock
    case live

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .mock:
            return "Mock"
        case .live:
            return "Live"
        }
    }
}

struct ConnectionSettings: Equatable {
    static let backendModeKey = "expenseos.backend.mode"
    static let apiBaseURLKey = "expenseos.api-base-url"
    static let backendUserIDKey = "expenseos.backend.user-id"
    static let backendPollIntervalKey = "expenseos.backend.poll-interval-seconds"

    var mode: ConnectionMode
    var apiBaseURL: String
    var userID: String
    var pollIntervalSeconds: String

    init(
        mode: ConnectionMode = .mock,
        apiBaseURL: String = AppConfig.apiBaseURL.absoluteString,
        userID: String = "demo-user",
        pollIntervalSeconds: String = "60"
    ) {
        self.mode = mode
        self.apiBaseURL = apiBaseURL
        self.userID = userID
        self.pollIntervalSeconds = pollIntervalSeconds
    }

    static func load(userDefaults: UserDefaults = .standard) -> Self {
        if let configuration = AppConfig.backendConfiguration(userDefaults: userDefaults) {
            return ConnectionSettings(
                mode: .live,
                apiBaseURL: configuration.baseURL.absoluteString,
                userID: configuration.userID,
                pollIntervalSeconds: String(Int(configuration.pollInterval))
            )
        }

        let mode = ConnectionMode(rawValue: userDefaults.string(forKey: backendModeKey) ?? "") ?? .mock
        let apiBaseURL = userDefaults.string(forKey: apiBaseURLKey) ?? AppConfig.apiBaseURL.absoluteString
        let userID = userDefaults.string(forKey: backendUserIDKey) ?? "demo-user"
        let pollIntervalSeconds = userDefaults.string(forKey: backendPollIntervalKey) ?? "60"

        return ConnectionSettings(
            mode: mode,
            apiBaseURL: apiBaseURL,
            userID: userID,
            pollIntervalSeconds: pollIntervalSeconds
        )
    }

    func save(userDefaults: UserDefaults = .standard) {
        userDefaults.set(mode.rawValue, forKey: Self.backendModeKey)
        userDefaults.set(apiBaseURL, forKey: Self.apiBaseURLKey)
        userDefaults.set(userID, forKey: Self.backendUserIDKey)
        userDefaults.set(pollIntervalSeconds, forKey: Self.backendPollIntervalKey)
    }

    func runtimeConfiguration() -> BackendRuntimeConfiguration? {
        guard mode == .live else {
            return nil
        }

        let trimmedBaseURL = apiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedUserID = userID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let baseURL = URL(string: trimmedBaseURL), !trimmedUserID.isEmpty else {
            return nil
        }

        let interval = TimeInterval(pollIntervalSeconds.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 60
        return BackendRuntimeConfiguration(
            baseURL: baseURL,
            userID: trimmedUserID,
            pollInterval: max(15, interval)
        )
    }

    var validationMessage: String? {
        guard mode == .live else {
            return nil
        }

        let trimmedBaseURL = apiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmedBaseURL), url.scheme != nil, url.host != nil else {
            return "Enter a valid API base URL."
        }

        let trimmedUserID = userID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedUserID.isEmpty else {
            return "Enter a user ID."
        }

        guard let interval = TimeInterval(pollIntervalSeconds.trimmingCharacters(in: .whitespacesAndNewlines)), interval > 0 else {
            return "Enter a valid poll interval."
        }

        if interval < 15 {
            return "Poll interval must be at least 15 seconds."
        }

        return nil
    }
}
