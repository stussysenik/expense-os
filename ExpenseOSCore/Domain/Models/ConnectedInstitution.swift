import Foundation

public struct ConnectedInstitution: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let displayName: String
    public let issuerName: String
    public let provider: ProviderKind
    public let syncState: SyncState
    public let lastSuccessfulRefresh: Date
    public let accounts: [ConnectedAccount]
    public let currencyCode: String

    public init(
        id: String,
        displayName: String,
        issuerName: String,
        provider: ProviderKind,
        syncState: SyncState,
        lastSuccessfulRefresh: Date,
        accounts: [ConnectedAccount],
        currencyCode: String = "USD"
    ) {
        self.id = id
        self.displayName = displayName
        self.issuerName = issuerName
        self.provider = provider
        self.syncState = syncState
        self.lastSuccessfulRefresh = lastSuccessfulRefresh
        self.accounts = accounts
        self.currencyCode = currencyCode
    }

    public var totalOwed: Decimal {
        accounts.reduce(0) { partialResult, account in
            partialResult + account.currentBalance
        }
    }

    public var nextDueDate: Date? {
        accounts.compactMap(\.dueDate).min()
    }
}
