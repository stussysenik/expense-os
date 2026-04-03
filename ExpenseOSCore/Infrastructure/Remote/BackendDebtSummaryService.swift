import Foundation

public struct BackendDebtSummaryService: DebtSummaryServicing {
    private let configuration: BackendRuntimeConfiguration

    public init(configuration: BackendRuntimeConfiguration) {
        self.configuration = configuration
    }

    public func streamSummary() -> AsyncThrowingStream<DebtSnapshot, Error> {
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

    public func refreshSummary(forceRealtime _: Bool) async throws -> DebtSnapshot {
        let snapshotURL = configuration.baseURL
            .appendingPathComponent("v1")
            .appendingPathComponent("users")
            .appendingPathComponent(configuration.userID)
            .appendingPathComponent("snapshot")

        let (data, response) = try await URLSession.shared.data(from: snapshotURL)
        guard let httpResponse = response as? HTTPURLResponse, (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }

        return try BackendSnapshotMapper.decodeSnapshot(from: data)
    }
}

enum BackendSnapshotMapper {
    static func decodeSnapshot(from data: Data) throws -> DebtSnapshot {
        try makeDecoder().decode(BackendDebtSnapshotDTO.self, from: data).domainSnapshot
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()

            if let string = try? container.decode(String.self) {
                if let date = ISO8601DateParser.parse(string) {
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

private struct BackendDebtSnapshotDTO: Decodable {
    let generatedAt: Date
    let rollup: BackendRollupDTO
    let freshness: BackendFreshnessDTO
    let institutions: [BackendInstitutionDTO]
    let scores: [BackendScoreDTO]

    var domainSnapshot: DebtSnapshot {
        DebtSnapshot(
            generatedAt: generatedAt,
            rollup: rollup.domainRollup,
            freshness: freshness.domainFreshness,
            institutions: institutions.map(\.domainInstitution),
            scores: scores.map(\.domainScore)
        )
    }
}

private struct BackendRollupDTO: Decodable {
    let currencyCode: String
    let totalOwedNow: Double
    let dueWithinSevenDays: Double
    let dueWithinThirtyDays: Double
    let nextDueDate: Date?
    let institutionCount: Int
    let accountCount: Int

    var domainRollup: DebtRollup {
        DebtRollup(
            currencyCode: currencyCode,
            totalOwed: decimal(totalOwedNow),
            dueWithinSevenDays: decimal(dueWithinSevenDays),
            dueWithinThirtyDays: decimal(dueWithinThirtyDays),
            nextDueDate: nextDueDate,
            institutionCount: institutionCount,
            accountCount: accountCount
        )
    }
}

private struct BackendFreshnessDTO: Decodable {
    let status: String
    let oldestInstitutionSync: Date?
    let newestInstitutionSync: Date?
    let institutionsNeedingAttention: Int

    var domainFreshness: DataFreshness {
        DataFreshness(
            status: FreshnessStatus(backendValue: status) ?? .stale,
            oldestInstitutionSync: oldestInstitutionSync,
            newestInstitutionSync: newestInstitutionSync,
            institutionsNeedingAttention: institutionsNeedingAttention
        )
    }
}

private struct BackendInstitutionDTO: Decodable {
    let id: String
    let displayName: String
    let issuerName: String
    let provider: String
    let syncState: String
    let lastSuccessfulRefresh: Date
    let currencyCode: String
    let accounts: [BackendAccountDTO]

    var domainInstitution: ConnectedInstitution {
        ConnectedInstitution(
            id: id,
            displayName: displayName,
            issuerName: issuerName,
            provider: ProviderKind(backendValue: provider) ?? .manual,
            syncState: SyncState(backendValue: syncState) ?? .stale,
            lastSuccessfulRefresh: lastSuccessfulRefresh,
            accounts: accounts.map(\.domainAccount),
            currencyCode: currencyCode
        )
    }
}

private struct BackendAccountDTO: Decodable {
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
            kind: AccountKind(backendValue: kind) ?? .creditCard,
            currentBalance: decimal(currentBalance),
            statementBalance: statementBalance.map(decimal),
            minimumDue: minimumDue.map(decimal),
            dueDate: dueDate,
            creditLimit: creditLimit.map(decimal),
            updatedAt: updatedAt,
            currencyCode: currencyCode,
            isOverdue: overdue
        )
    }
}

private struct BackendScoreDTO: Decodable {
    let kind: String
    let label: String
    let source: String
    let value: Double?
    let status: String
    let updatedAt: Date?
    let scaleMin: Double
    let scaleMax: Double
    let direction: String
    let summary: String
    let detail: String
    let differences: [String]
    let components: [BackendScoreComponentDTO]

    var domainScore: FinancialScore {
        FinancialScore(
            id: ScoreKind(backendValue: kind) ?? .debtPressure,
            label: label,
            source: source,
            value: value,
            status: ScoreStatus(backendValue: status) ?? .insufficientData,
            updatedAt: updatedAt,
            scaleMin: scaleMin,
            scaleMax: scaleMax,
            direction: ScoreDirection(backendValue: direction) ?? .higherIsWorse,
            summary: summary,
            detail: detail,
            differences: differences,
            components: components.map(\.domainComponent)
        )
    }
}

private struct BackendScoreComponentDTO: Decodable {
    let key: String
    let label: String
    let weight: Double
    let value: Double
    let impact: String
    let detail: String

    var domainComponent: ScoreComponent {
        ScoreComponent(
            id: key,
            label: label,
            weight: weight,
            value: value,
            impact: ScoreImpact(backendValue: impact) ?? .neutral,
            detail: detail
        )
    }
}

private extension ProviderKind {
    init?(backendValue: String) {
        switch backendValue {
        case "plaid":
            self = .plaid
        case "mx":
            self = .mx
        case "manual":
            self = .manual
        case "direct":
            self = .direct
        default:
            return nil
        }
    }
}

private extension AccountKind {
    init?(backendValue: String) {
        switch backendValue {
        case "charge_card":
            self = .chargeCard
        case "credit_card":
            self = .creditCard
        case "line_of_credit":
            self = .lineOfCredit
        case "loan":
            self = .loan
        default:
            return nil
        }
    }
}

private extension SyncState {
    init?(backendValue: String) {
        switch backendValue {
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
    init?(backendValue: String) {
        switch backendValue {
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

private extension ScoreKind {
    init?(backendValue: String) {
        switch backendValue {
        case "debt_pressure":
            self = .debtPressure
        case "bureau_fico":
            self = .bureauFICO
        case "bureau_vantagescore":
            self = .bureauVantageScore
        case "cashflow_risk":
            self = .cashflowRisk
        default:
            return nil
        }
    }
}

private extension ScoreStatus {
    init?(backendValue: String) {
        switch backendValue {
        case "available":
            self = .available
        case "needs_provider":
            self = .needsProvider
        case "insufficient_data":
            self = .insufficientData
        default:
            return nil
        }
    }
}

private extension ScoreDirection {
    init?(backendValue: String) {
        switch backendValue {
        case "higher_is_better":
            self = .higherIsBetter
        case "higher_is_worse":
            self = .higherIsWorse
        default:
            return nil
        }
    }
}

private extension ScoreImpact {
    init?(backendValue: String) {
        switch backendValue {
        case "positive":
            self = .positive
        case "negative":
            self = .negative
        case "neutral":
            self = .neutral
        default:
            return nil
        }
    }
}

private enum ISO8601DateParser {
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

private func decimal(_ value: Double) -> Decimal {
    Decimal(string: String(value)) ?? Decimal(value)
}

private func decimal(_ value: Double?) -> Decimal? {
    value.map(decimal)
}
