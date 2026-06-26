import ConvexMobile
import SwiftUI

/// Live debt dashboard: subscribes to the user-scoped `dashboard:snapshot` query
/// and renders the projected snapshot in the app's visual language. Read-only.
/// Reached only after authentication; a toolbar entry opens account settings.
struct ConvexSpikeView: View {
    @State private var model: ConvexSpikeModel
    @State private var linkController: ConvexPlaidLinkController
    private let client: ConvexClient
    private let token: String
    var onOpenSettings: () -> Void = {}

    init(client: ConvexClient, token: String, onOpenSettings: @escaping () -> Void = {}) {
        self.client = client
        self.token = token
        _model = State(wrappedValue: ConvexSpikeModel(client: client, token: token))
        _linkController = State(wrappedValue: ConvexPlaidLinkController(client: client, token: token))
        self.onOpenSettings = onOpenSettings
    }

    var body: some View {
        NavigationStack {
            Group {
                switch model.state {
                case .connecting:
                    DashboardSkeleton()
                case .failed(let message, let attempt):
                    failed(message: message, attempt: attempt)
                case .loaded(let snapshot):
                    if snapshot.cards.isEmpty {
                        emptyState
                    } else {
                        loaded(snapshot)
                    }
                }
            }
            .background(AppTheme.dashboardBackground.ignoresSafeArea())
            .navigationTitle("Overview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(linkController.isLinking ? "Connecting…" : "Connect", systemImage: "plus") {
                        // Exchange refreshes accounts server-side; the snapshot
                        // subscription updates reactively, so there's nothing to do here.
                        Task { await linkController.startLink() }
                    }
                    .disabled(linkController.isLinking)
                    .accessibilityIdentifier("spike.connect-button")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") {
                        onOpenSettings()
                    }
                    .accessibilityIdentifier("spike.settings-button")
                }
            }
        }
        .alert(
            "Connection failed",
            isPresented: Binding(
                get: { linkController.errorMessage != nil },
                set: { if !$0 { linkController.clearError() } }
            )
        ) {
            Button("OK", role: .cancel) { linkController.clearError() }
        } message: {
            Text(linkController.errorMessage ?? "")
        }
        .task {
            await model.observe()
        }
    }

    private func loaded(_ snapshot: ConvexSnapshot) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                liveBadge

                hero(snapshot)

                NextPaymentCard(client: client, token: token)

                scoreCard(snapshot.score)

                spendSection(snapshot)

                VStack(alignment: .leading, spacing: 12) {
                    Text("Cards · by balance")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("spike.cards.heading")

                    VStack(spacing: 0) {
                        ForEach(snapshot.cards) { card in
                            cardRow(card, currencyCode: snapshot.currencyCode)

                            if card.id != snapshot.cards.last?.id {
                                Divider()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, AppTheme.outerPadding)
            .padding(.vertical, 20)
        }
    }

    private var liveBadge: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(.green)
                .frame(width: 7, height: 7)
            Text("Live")
                .font(.caption2.weight(.semibold))
            Spacer()
            Text("auto-synced")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .foregroundStyle(.secondary)
        .accessibilityIdentifier("spike.live-badge")
    }

    /// First-run state: authenticated but no accounts linked yet. The whole screen
    /// is the call to action rather than an empty $0 dashboard.
    private var emptyState: some View {
        VStack(spacing: 20) {
            Image(systemName: "creditcard")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.secondary)
            VStack(spacing: 6) {
                Text("No cards connected yet")
                    .font(.title3.weight(.semibold))
                Text("Link a card to see what you owe, your spend, and what's due next — all in one number.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button {
                Task { await linkController.startLink() }
            } label: {
                HStack(spacing: 8) {
                    if linkController.isLinking {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "plus")
                    }
                    Text(linkController.isLinking ? "Connecting…" : "Connect a card")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            }
            .buttonStyle(.borderedProminent)
            .disabled(linkController.isLinking)
            .accessibilityIdentifier("spike.empty.connect-button")
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityIdentifier("spike.empty")
    }

    /// Terminal failure after the durable retry budget is spent. The data layer has
    /// already retried with backoff; this is the manual escape hatch.
    private func failed(message: String, attempt: Int) -> some View {
        ContentUnavailableView {
            Label("Can't reach your data", systemImage: "wifi.exclamationmark")
        } description: {
            VStack(spacing: 6) {
                Text(message)
                    .font(.footnote)
                Text("Retried \(attempt) times.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        } actions: {
            Button("Try again") {
                Task { await model.retry() }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("spike.failed.retry-button")
        }
        .accessibilityIdentifier("spike.failed")
    }

    private func hero(_ snapshot: ConvexSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Total owed now")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Text(snapshot.totalOwed, format: .currency(code: snapshot.currencyCode))
                .font(.system(size: 42, weight: .semibold))
                .monospacedDigit()
                .minimumScaleFactor(0.75)
                .accessibilityIdentifier("spike.total")

            Divider()

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), alignment: .leading),
                    GridItem(.flexible(), alignment: .leading)
                ],
                alignment: .leading,
                spacing: 16
            ) {
                metric(
                    "Due in 7d",
                    snapshot.dueWithin7.formatted(.currency(code: snapshot.currencyCode)),
                    "minimums"
                )
                metric(
                    "Due in 30d",
                    snapshot.dueWithin30.formatted(.currency(code: snapshot.currencyCode)),
                    "minimums"
                )
                metric("Next due", formattedDate(snapshot.nextDueDate), "soonest")
                metric("Coverage", "\(Int(snapshot.accountCount)) cards", "synced")
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("spike.hero")
    }

    private func metric(_ title: String, _ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            if !caption.isEmpty {
                Text(caption)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppTheme.cardPadding)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius, style: .continuous)
                .stroke(AppTheme.subtleLineColor, lineWidth: 1)
        )
    }

    private func scoreCard(_ score: ConvexScore) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(score.label.uppercased())
                    .font(.caption2.weight(.bold))
                    .tracking(0.5)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(score.source)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(Int(score.value.rounded()))")
                    .font(.system(size: 34, weight: .semibold))
                    .monospacedDigit()
                    .accessibilityIdentifier("spike.score.value")
                Text("/ \(Int(score.scaleMax))")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            Text(score.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppTheme.cardPadding)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius, style: .continuous)
                .stroke(AppTheme.subtleLineColor, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("spike.score")
    }

    private func spendSection(_ snapshot: ConvexSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Spend · purchases only")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("spike.spend.heading")

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), alignment: .leading),
                    GridItem(.flexible(), alignment: .leading)
                ],
                alignment: .leading,
                spacing: 16
            ) {
                metric(
                    "This month",
                    snapshot.spend.monthToDate.formatted(.currency(code: snapshot.currencyCode)),
                    "excl. payments"
                )
                metric(
                    "This statement",
                    snapshot.spend.statementToDate.formatted(.currency(code: snapshot.currencyCode)),
                    "excl. payments"
                )
            }
        }
        .accessibilityIdentifier("spike.spend")
    }

    private func cardRow(_ card: ConvexCard, currencyCode: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(card.name)
                    .font(.body.weight(.medium))
                Text(kindTitle(card.kind))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let utilization = card.utilization {
                    Text("\(Int((utilization * 100).rounded()))% utilization")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                if card.spendMonthToDate > 0 {
                    Text("\(card.spendMonthToDate.formatted(.currency(code: currencyCode))) this month")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
                if card.overdue {
                    Text("Overdue")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.red)
                }
            }

            Spacer(minLength: 12)

            VStack(alignment: .trailing, spacing: 4) {
                Text(card.currentBalance, format: .currency(code: currencyCode))
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                if let dueDate = card.dueDate {
                    Text("Due \(formattedDate(dueDate))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let minimumDue = card.minimumDue {
                    Text("Min \(minimumDue.formatted(.currency(code: currencyCode)))")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
            }
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("spike.card.\(card.id)")
    }

    private func kindTitle(_ raw: String) -> String {
        switch raw {
        case "chargeCard", "charge_card": "Charge card"
        case "creditCard", "credit_card": "Credit card"
        case "lineOfCredit", "line_of_credit": "Line of credit"
        case "loan": "Loan"
        default: raw
        }
    }

    private func formattedDate(_ raw: String?) -> String {
        guard let raw else { return "—" }
        guard let date = Self.inputFormatter.date(from: raw) else { return raw }
        return Self.displayFormatter.string(from: date)
    }

    private static let inputFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let displayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter
    }()
}
