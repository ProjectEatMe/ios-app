import SwiftUI

struct WeightLoggedCard: View {
    let weightEntry: WeightEntry
    let goalWeight: Int?

    private let accentColor = Color(red: 0.55, green: 0.35, blue: 0.85)

    var body: some View {
        HStack(spacing: 14) {
            Circle()
                .fill(accentColor.opacity(0.15))
                .frame(width: 44, height: 44)
                .overlay(
                    Image(systemName: "scalemass.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(accentColor)
                )

            VStack(alignment: .leading, spacing: 4) {
                Text("Weight Logged")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)

                if let goal = goalWeight, goal > 0, goal != weightEntry.weightLbs {
                    let diff = weightEntry.weightLbs - goal
                    Text("\(abs(diff)) lbs \(diff > 0 ? "above" : "below") goal")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text("\(weightEntry.weightLbs)")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)

                Text("lbs")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(16)
        .background(cardBackground)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color.white.opacity(0.05))
    }
}
