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

    public static let appwriteEndpoint = URL(string: "https://cloud.appwrite.io/v1")!

    /// Appwrite Function IDs. Must match the IDs in `appwrite.json` / the deployed
    /// Functions so `AppwriteFunctionClient` can address them.
    public enum Functions {
        public static let computeDashboard = "compute-dashboard"
        public static let plaidCreateLinkToken = "plaid-create-link-token"
        public static let plaidExchangePublicToken = "plaid-exchange-public-token"
    }

    /// Appwrite Cloud project ID. Placeholder default is committed; set the real
    /// project via `EXPENSEOS_APPWRITE_PROJECT_ID`, `-ExpenseOSAppwriteProjectID`,
    /// or the `expenseos.appwrite.project-id` user default so no id is hardcoded.
    public static var appwriteProjectID: String {
        stringValue(
            environmentKey: "EXPENSEOS_APPWRITE_PROJECT_ID",
            argumentKey: "-ExpenseOSAppwriteProjectID",
            defaultsKey: "expenseos.appwrite.project-id",
            environment: ProcessInfo.processInfo.environment,
            arguments: ProcessInfo.processInfo.arguments,
            userDefaults: .standard
        ) ?? "expenseos"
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
