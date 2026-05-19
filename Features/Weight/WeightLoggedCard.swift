import SwiftUI

struct WeightLoggedCard: View {
    let weightEntry: WeightEntry
    let goalWeight: Int?
    var onEdit: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    private let accentColor = HomeDashboardStyle.Palette.excess

    private var goalDelta: Int? {
        guard let goalWeight, goalWeight > 0 else { return nil }
        return weightEntry.weightLbs - goalWeight
    }

    private var statusText: String {
        guard let goalDelta else {
            return "Logged today"
        }

        if goalDelta == 0 {
            return "At goal"
        }

        return "\(abs(goalDelta)) lbs \(goalDelta > 0 ? "above" : "below") goal"
    }

    private var statusIcon: String {
        guard let goalDelta else {
            return "checkmark.circle.fill"
        }

        if goalDelta == 0 {
            return "checkmark.circle.fill"
        }

        return goalDelta > 0 ? "arrow.up.circle.fill" : "arrow.down.circle.fill"
    }

    private var statusColor: Color {
        accentColor
    }

    var body: some View {
        Group {
            if let onEdit {
                Button(action: onEdit) {
                    cardContent
                }
                .buttonStyle(HomeDashboardPressButtonStyle())
                .accessibilityLabel("Weight logged, \(weightEntry.weightLbs) pounds")
                .accessibilityHint("Edit today's weight")
            } else {
                cardContent
            }
        }
    }

    private var cardContent: some View {
        HStack(spacing: 14) {
            Circle()
                .fill(statusColor)
                .frame(width: 46, height: 46)
                .overlay(
                    Image(systemName: "scalemass.fill")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(.white)
                )

            VStack(alignment: .leading, spacing: 7) {
                Text("Weight logged")
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))

                HStack(spacing: 7) {
                    Image(systemName: statusIcon)
                        .font(.system(size: 12, weight: .heavy))

                    Text(statusText)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                }
                .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Capsule(style: .continuous)
                        .fill(statusColor)
                )
                .foregroundStyle(.white)
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text("\(weightEntry.weightLbs)")
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .foregroundStyle(.primary)

                Text("lbs")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(16)
        .homeDashboardPanel(
            cornerRadius: HomeDashboardStyle.Radius.card,
            fill: HomeDashboardStyle.Palette.raisedPanel(for: colorScheme)
        )
    }
}
