import ConvexMobile
import SwiftUI

/// Focal "next payment" surface embedded in the dashboard (one-big-number ethos).
/// Owns the live `payments:plan` subscription and links to the full plan list.
struct NextPaymentCard: View {
    @State private var model: PaymentPlanModel

    init(client: ConvexClient, token: String) {
        _model = State(wrappedValue: PaymentPlanModel(client: client, token: token))
    }

    var body: some View {
        Group {
            if let plan = model.plan, let next = plan.next {
                NavigationLink {
                    PaymentPlanView(plan: plan)
                } label: {
                    focal(next, currencyCode: plan.currencyCode)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("payments.next-link")
            } else if model.plan != nil {
                emptyFocal
            }
        }
        .task { await model.observe() }
    }

    private func focal(_ obligation: ConvexObligation, currencyCode: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("NEXT PAYMENT")
                    .font(.caption2.weight(.bold))
                    .tracking(0.5)
                    .foregroundStyle(.secondary)
                Spacer()
                PaymentStatusPill(status: obligation.status)
            }

            Text(obligation.amountDue, format: .currency(code: currencyCode))
                .font(.system(size: 30, weight: .semibold))
                .monospacedDigit()
                .accessibilityIdentifier("payments.next-amount")

            HStack(spacing: 6) {
                Text(obligation.cardName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("·")
                    .foregroundStyle(.tertiary)
                Text(PaymentPlanFormat.lead(obligation.leadDays))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Spacer()
                Text("View plan")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tint)
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(.tint)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppTheme.cardPadding)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius, style: .continuous)
                .stroke(AppTheme.subtleLineColor, lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("payments.next")
    }

    private var emptyFocal: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle")
                .foregroundStyle(.green)
            Text("Nothing due right now")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(AppTheme.cardPadding)
        .background(
            RoundedRectangle(cornerRadius: AppTheme.compactCornerRadius, style: .continuous)
                .stroke(AppTheme.subtleLineColor, lineWidth: 1)
        )
        .accessibilityIdentifier("payments.next.empty")
    }
}

/// Full, calm, forward-ordered payment plan. Pure projection of the passed plan value.
struct PaymentPlanView: View {
    let plan: ConvexPaymentPlan

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.sectionSpacing) {
                if plan.obligations.isEmpty {
                    ContentUnavailableView(
                        "All caught up",
                        systemImage: "checkmark.circle",
                        description: Text("No upcoming card payments are due.")
                    )
                    .padding(.top, 40)
                } else {
                    ForEach(plan.obligations) { obligation in
                        row(obligation)
                        if obligation.id != plan.obligations.last?.id {
                            Divider()
                        }
                    }
                }
            }
            .padding(.horizontal, AppTheme.outerPadding)
            .padding(.vertical, 20)
        }
        .background(AppTheme.dashboardBackground.ignoresSafeArea())
        .navigationTitle("Payment plan")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ obligation: ConvexObligation) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(obligation.cardName)
                    .font(.body.weight(.medium))
                Text(PaymentPlanFormat.lead(obligation.leadDays))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 12)

            VStack(alignment: .trailing, spacing: 4) {
                Text(obligation.amountDue, format: .currency(code: plan.currencyCode))
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
                PaymentStatusPill(status: obligation.status)
            }
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("payments.row.\(obligation.cardId)")
    }
}

private struct PaymentStatusPill: View {
    let status: String

    var body: some View {
        Text(PaymentPlanFormat.statusLabel(status))
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule().fill(PaymentPlanFormat.statusColor(status).opacity(0.15))
            )
            .foregroundStyle(PaymentPlanFormat.statusColor(status))
    }
}

enum PaymentPlanFormat {
    static func statusLabel(_ status: String) -> String {
        switch status {
        case "overdue": "Overdue"
        case "due_soon": "Due soon"
        default: "Upcoming"
        }
    }

    static func statusColor(_ status: String) -> Color {
        switch status {
        case "overdue": .red
        case "due_soon": .orange
        default: .secondary
        }
    }

    /// Human lead time, e.g. "due today", "in 5 days", "overdue by 3 days".
    static func lead(_ leadDays: Double) -> String {
        let days = Int(leadDays.rounded())
        if days == 0 { return "due today" }
        if days < 0 {
            let n = -days
            return "overdue by \(n) day\(n == 1 ? "" : "s")"
        }
        return "in \(days) day\(days == 1 ? "" : "s")"
    }
}
