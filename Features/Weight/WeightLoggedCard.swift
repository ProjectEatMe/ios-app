import SwiftUI

struct WeightLoggedCard: View {
    let weightEntry: WeightEntry
    let goalWeight: Int?

    @Environment(\.colorScheme) private var colorScheme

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

        return goalDelta > 0 ? "arrow.down.circle.fill" : "arrow.up.circle.fill"
    }

    private var statusColor: Color {
        guard let goalDelta else {
            return HomeDashboardStyle.Palette.primaryDeep
        }

        if goalDelta == 0 {
            return HomeDashboardStyle.Palette.primaryDeep
        }

        return goalDelta > 0 ? HomeDashboardStyle.Palette.orange : HomeDashboardStyle.Palette.blue
    }

    var body: some View {
        HStack(spacing: 14) {
            HomeDashboardIconBadge(
                systemName: "scalemass.fill",
                color: statusColor,
                size: 46,
                symbolSize: 18
            )

            VStack(alignment: .leading, spacing: 7) {
                Text("Weight logged")
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .foregroundStyle(.primary)

                HomeDashboardStatusPill(
                    text: statusText,
                    systemImage: statusIcon,
                    color: statusColor
                )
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
