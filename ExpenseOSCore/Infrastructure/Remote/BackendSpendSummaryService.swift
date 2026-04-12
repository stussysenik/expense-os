import Foundation

public struct BackendSpendSummaryService: SpendSummaryServicing {
    private let configuration: BackendRuntimeConfiguration

    public init(configuration: BackendRuntimeConfiguration) {
        self.configuration = configuration
    }

    public func streamSummary() -> AsyncThrowingStream<SpendSnapshot, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    while !Task.isCancelled {
                        let snapshot = try await refreshSummary(forceRealtime: true)
                        continuation.yield(snapshot)

                        let interval = UInt64(configuration.pollInterval * 1_000_000_000)
                        try await Task.sleep(nanoseconds: interval)
                    }

                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    public func refreshSummary(forceRealtime _: Bool) async throws -> SpendSnapshot {
        let snapshotURL = configuration.baseURL
            .appendingPathComponent("v1")
            .appendingPathComponent("users")
            .appendingPathComponent(configuration.userID)
            .appendingPathComponent("spend-snapshot")

        let (data, response) = try await URLSession.shared.data(from: snapshotURL)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }

        return try BackendSpendSnapshotMapper.decodeSnapshot(from: data)
    }
}

enum BackendSpendSnapshotMapper {
    static func decodeSnapshot(from data: Data) throws -> SpendSnapshot {
        try makeDecoder().decode(BackendSpendSnapshotDTO.self, from: data).domainSnapshot
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()

            if let string = try? container.decode(String.self) {
                if let date = ISO8601SpendDateParser.parse(string) {
                    return date
                }

                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Invalid ISO 8601 date string: \(string)"
                )
            }

            if let seconds = try? container.decode(Double.self) {
                return Date(timeIntervalSince1970: seconds)
            }

            if let seconds = try? container.decode(Int.self) {
                return Date(timeIntervalSince1970: TimeInterval(seconds))
            }

            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unsupported date encoding"
            )
        }
        return decoder
    }
}

private struct BackendSpendSnapshotDTO: Decodable {
    let generatedAt: Date
    let rollup: BackendSpendRollupDTO
    let freshness: BackendSpendFreshnessDTO
    let institutions: [BackendSpendInstitutionDTO]
    let categories: [BackendCategoryBreakdownDTO]

    var domainSnapshot: SpendSnapshot {
        SpendSnapshot(
            generatedAt: generatedAt,
            rollup: rollup.domainRollup,
            freshness: freshness.domainFreshness,
            institutions: institutions.map(\.domainInstitution),
            categories: categories.map(\.domainCategory)
        )
    }
}

private struct BackendSpendRollupDTO: Decodable {
    let currencyCode: String
    let totalSpent: Double
    let periodStart: Date
    let periodEnd: Date
    let dailyAverage: Double
    let velocityTrend: String
    let institutionCount: Int
    let accountCount: Int
    let transactionCount: Int

    var domainRollup: SpendRollup {
        SpendRollup(
            currencyCode: currencyCode,
            totalSpent: spendDecimal(totalSpent),
            periodStart: periodStart,
            periodEnd: periodEnd,
            dailyAverage: spendDecimal(dailyAverage),
            velocityTrend: VelocityTrend(backendValue: velocityTrend) ?? .stable,
            institutionCount: institutionCount,
            accountCount: accountCount,
            transactionCount: transactionCount
        )
    }
}

private struct BackendSpendFreshnessDTO: Decodable {
    let status: String
    let oldestInstitutionSync: Date?
    let newestInstitutionSync: Date?
    let institutionsNeedingAttention: Int

    var domainFreshness: DataFreshness {
        DataFreshness(
            status: FreshnessStatus(spendBackendValue: status) ?? .stale,
            oldestInstitutionSync: oldestInstitutionSync,
            newestInstitutionSync: newestInstitutionSync,
            institutionsNeedingAttention: institutionsNeedingAttention
        )
    }
}

private struct BackendSpendInstitutionDTO: Decodable {
    let id: String
    let displayName: String
    let issuerName: String
    let provider: String
    let syncState: String
    let lastSuccessfulRefresh: Date
    let currencyCode: String
    let accounts: [BackendSpendAccountDTO]

    var domainInstitution: ConnectedInstitution {
        ConnectedInstitution(
            id: id,
            displayName: displayName,
            issuerName: issuerName,
            provider: ProviderKind(spendBackendValue: provider) ?? .manual,
            syncState: SyncState(spendBackendValue: syncState) ?? .stale,
            lastSuccessfulRefresh: lastSuccessfulRefresh,
            accounts: accounts.map(\.domainAccount),
            currencyCode: currencyCode
        )
    }
}

private struct BackendSpendAccountDTO: Decodable {
    let id: String
    let displayName: String
    let kind: String
    let currentBalance: Double
    let statementBalance: Double?
    let minimumDue: Double?
    let dueDate: Date?
    let creditLimit: Double?
    let updatedAt: Date
    let currencyCode: String
    let overdue: Bool

    var domainAccount: ConnectedAccount {
        ConnectedAccount(
            id: id,
            displayName: displayName,
            kind: AccountKind(spendBackendValue: kind) ?? .checkingAccount,
            currentBalance: spendDecimal(currentBalance),
            statementBalance: statementBalance.map(spendDecimal),
            minimumDue: minimumDue.map(spendDecimal),
            dueDate: dueDate,
            creditLimit: creditLimit.map(spendDecimal),
            updatedAt: updatedAt,
            currencyCode: currencyCode,
            isOverdue: overdue
        )
    }
}

private struct BackendCategoryBreakdownDTO: Decodable {
    let id: String
    let label: String
    let total: Double
    let transactionCount: Int
    let percentage: Double

    var domainCategory: CategoryBreakdown {
        CategoryBreakdown(
            id: id,
            label: label,
            total: spendDecimal(total),
            transactionCount: transactionCount,
            percentage: percentage
        )
    }
}

private extension VelocityTrend {
    init?(backendValue: String) {
        switch backendValue {
        case "increasing":
            self = .increasing
        case "stable":
            self = .stable
        case "decreasing":
            self = .decreasing
        default:
            return nil
        }
    }
}

private extension ProviderKind {
    init?(spendBackendValue: String) {
        switch spendBackendValue {
        case "plaid":
            self = .plaid
        case "mx":
            self = .mx
        case "manual":
            self = .manual
        case "direct":
            self = .direct
        case "psd2":
            self = .psd2
        default:
            return nil
        }
    }
}

private extension AccountKind {
    init?(spendBackendValue: String) {
        switch spendBackendValue {
        case "charge_card":
            self = .chargeCard
        case "credit_card":
            self = .creditCard
        case "line_of_credit":
            self = .lineOfCredit
        case "loan":
            self = .loan
        case "debit_card":
            self = .debitCard
        case "checking_account":
            self = .checkingAccount
        default:
            return nil
        }
    }
}

private extension SyncState {
    init?(spendBackendValue: String) {
        switch spendBackendValue {
        case "live":
            self = .live
        case "background":
            self = .background
        case "stale":
            self = .stale
        case "reauth_required":
            self = .reauthRequired
        default:
            return nil
        }
    }
}

private extension FreshnessStatus {
    init?(spendBackendValue: String) {
        switch spendBackendValue {
        case "live":
            self = .live
        case "recent":
            self = .recent
        case "delayed":
            self = .delayed
        case "stale":
            self = .stale
        default:
            return nil
        }
    }
}

private enum ISO8601SpendDateParser {
    static func parse(_ string: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        if let date = fractional.date(from: string) {
            return date
        }

        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: string)
    }
}

private func spendDecimal(_ value: Double) -> Decimal {
    Decimal(string: String(value)) ?? Decimal(value)
}

private func spendDecimal(_ value: Double?) -> Decimal? {
    value.map(spendDecimal)
}
