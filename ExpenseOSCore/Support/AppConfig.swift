import Foundation

public struct BackendRuntimeConfiguration: Sendable, Equatable {
    public let baseURL: URL
    public let userID: String
    public let pollInterval: TimeInterval

    public init(baseURL: URL, userID: String, pollInterval: TimeInterval) {
        self.baseURL = baseURL
        self.userID = userID
        self.pollInterval = pollInterval
    }
}

public enum AppConfig {
    public static let appGroupID = "group.com.s3nik.expenseos.shared"
    public static let apiBaseURL = URL(string: "https://api.expenseos.app")!
    // Cloud Convex deployment (team: senik, project: expense-os). HTTPS works the
    // same from simulator and physical device — no local-network IP, no ATS exception.
    // Override per-run with -ExpenseOSConvexURL / EXPENSEOS_CONVEX_URL when pointing
    // at a local `npx convex dev` backend.
    public static let defaultConvexDeploymentURL = "https://adventurous-chickadee-130.convex.cloud"
    private static let convexURLArgument = "-ExpenseOSConvexURL"
    private static let convexURLDefaultsKey = "expenseos.convex.url"
    private static let backendModeArgument = "-ExpenseOSBackendMode"
    private static let apiBaseURLArgument = "-ExpenseOSAPIBaseURL"
    private static let backendUserIDArgument = "-ExpenseOSBackendUserID"
    private static let backendPollIntervalArgument = "-ExpenseOSBackendPollIntervalSeconds"
    private static let backendModeDefaultsKey = "expenseos.backend.mode"
    private static let apiBaseURLDefaultsKey = "expenseos.api-base-url"
    private static let backendUserIDDefaultsKey = "expenseos.backend.user-id"
    private static let backendPollIntervalDefaultsKey = "expenseos.backend.poll-interval-seconds"

    public static func backendConfiguration(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        arguments: [String] = ProcessInfo.processInfo.arguments,
        userDefaults: UserDefaults = .standard
    ) -> BackendRuntimeConfiguration? {
        let backendMode = stringValue(
            environmentKey: "EXPENSEOS_BACKEND_MODE",
            argumentKey: backendModeArgument,
            defaultsKey: backendModeDefaultsKey,
            environment: environment,
            arguments: arguments,
            userDefaults: userDefaults
        )

        guard backendMode?.lowercased() == "live" else {
            return nil
        }

        let baseURLString = stringValue(
            environmentKey: "EXPENSEOS_API_BASE_URL",
            argumentKey: apiBaseURLArgument,
            defaultsKey: apiBaseURLDefaultsKey,
            environment: environment,
            arguments: arguments,
            userDefaults: userDefaults
        ) ?? apiBaseURL.absoluteString

        guard let baseURL = URL(string: baseURLString) else {
            return nil
        }

        let trimmedUserID = stringValue(
            environmentKey: "EXPENSEOS_BACKEND_USER_ID",
            argumentKey: backendUserIDArgument,
            defaultsKey: backendUserIDDefaultsKey,
            environment: environment,
            arguments: arguments,
            userDefaults: userDefaults
        )?.trimmingCharacters(in: .whitespacesAndNewlines)

        let userID = if let trimmedUserID, !trimmedUserID.isEmpty {
            trimmedUserID
        } else {
            "demo-user"
        }

        let pollIntervalString = stringValue(
            environmentKey: "EXPENSEOS_BACKEND_POLL_INTERVAL_SECONDS",
            argumentKey: backendPollIntervalArgument,
            defaultsKey: backendPollIntervalDefaultsKey,
            environment: environment,
            arguments: arguments,
            userDefaults: userDefaults
        )
        let pollInterval = TimeInterval(pollIntervalString.flatMap(Double.init) ?? 60)

        return BackendRuntimeConfiguration(
            baseURL: baseURL,
            userID: userID,
            pollInterval: max(15, pollInterval)
        )
    }



    /// Convex deployment URL the spike connects to; defaults to the local dev backend.
    public static func convexDeploymentURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        arguments: [String] = ProcessInfo.processInfo.arguments,
        userDefaults: UserDefaults = .standard
    ) -> String {
        stringValue(
            environmentKey: "EXPENSEOS_CONVEX_URL",
            argumentKey: convexURLArgument,
            defaultsKey: convexURLDefaultsKey,
            environment: environment,
            arguments: arguments,
            userDefaults: userDefaults
        ) ?? defaultConvexDeploymentURL
    }

    private static func stringValue(
        environmentKey: String,
        argumentKey: String,
        defaultsKey: String,
        environment: [String: String],
        arguments: [String],
        userDefaults: UserDefaults
    ) -> String? {
        if let value = environment[environmentKey], !value.isEmpty {
            return value
        }

        if let value = argumentValue(for: argumentKey, arguments: arguments), !value.isEmpty {
            return value
        }

        if let value = userDefaults.string(forKey: defaultsKey), !value.isEmpty {
            return value
        }

        return nil
    }

    private static func argumentValue(for key: String, arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: key) else {
            return nil
        }

        let valueIndex = arguments.index(after: index)
        guard valueIndex < arguments.endIndex else {
            return nil
        }

        return arguments[valueIndex]
    }
}
