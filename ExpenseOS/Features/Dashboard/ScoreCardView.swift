import SwiftUI
import ExpenseOSCore

struct ScoreCardView: View {
    let score: FinancialScore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(score.label)
                        .font(.body.weight(.semibold))
                    Text(score.source)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text(scoreDisplayValue)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(score.value == nil ? .secondary : .primary)
                    .monospacedDigit()
            }

            Text(score.summary)
                .font(.caption)
                .foregroundStyle(.secondary)

            if !score.components.isEmpty {
                Divider()

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(score.components) { component in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(component.label)
                                .font(.caption.weight(.semibold))

                            Spacer()

                            Text(component.value, format: .number.precision(.fractionLength(0)))
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                        }
                    }
                }
            }

            if !score.differences.isEmpty {
                Text(score.differences[0])
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 14)
        .accessibilityIdentifier("score.\(score.id.rawValue)")
    }

    private var scoreDisplayValue: String {
        if let value = score.value {
            return value.formatted(.number.precision(.fractionLength(0)))
        }

        return score.status.displayTitle
    }
}
