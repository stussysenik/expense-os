import Foundation

public struct SharedSnapshotStore {
    private let userDefaults: UserDefaults
    private let storageKey: String

    public init(
        userDefaults: UserDefaults? = UserDefaults(suiteName: AppConfig.appGroupID),
        storageKey: String = "expenseos.debt-snapshot"
    ) {
        self.userDefaults = userDefaults ?? .standard
        self.storageKey = storageKey
    }

    public func load() -> DebtSnapshot? {
        guard let data = userDefaults.data(forKey: storageKey) else {
            return nil
        }

        return try? JSONDecoder().decode(DebtSnapshot.self, from: data)
    }

    public func save(_ snapshot: DebtSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else {
            return
        }

        userDefaults.set(data, forKey: storageKey)
    }
}
