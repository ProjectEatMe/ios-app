import SwiftUI
import PostHog

struct WeightEntryView: View {
    let onDismiss: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager

    @State private var weightInput = ""
    @FocusState private var isTextFieldFocused: Bool

    private let accentColor = HomeDashboardStyle.Palette.mint

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    headerCard
                    weightInputCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 100)
            }
            .scrollDismissesKeyboard(.interactively)
            .homeDashboardScreenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Log Weight")
                        .font(.system(size: 17, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                }

                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(HomeDashboardStyle.Palette.chrome(for: colorScheme)))
                    }
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom) {
                stickyLogBar
            }
            .onAppear {
                // Pre-fill with current weight if available
                if nutritionStore.weightLbs > 0 {
                    weightInput = String(nutritionStore.weightLbs)
                }
                isTextFieldFocused = true
            }
        }
    }

    // MARK: - Header Card

    private var headerCard: some View {
        HStack(spacing: 12) {
            HomeDashboardIconBadge(
                systemName: "scalemass.fill",
                color: accentColor,
                size: 46,
                symbolSize: 18
            )

            VStack(alignment: .leading, spacing: 3) {
                Text("Log your weight")
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Text("Track progress")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(cardBackground)
    }

    // MARK: - Weight Input Card

    private var weightInputCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Image(systemName: "figure.stand")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accentColor)

                Text("Current weight")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
            }

            HStack(spacing: 12) {
                TextField("", text: $weightInput)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .keyboardType(.numberPad)
                    .focused($isTextFieldFocused)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                    .homeDashboardField(cornerRadius: 16, isActive: isTextFieldFocused)
                    .tint(accentColor)

                Text("lbs")
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
            }

            if nutritionStore.goalWeightLbs > 0, let currentWeight = Int(weightInput), currentWeight > 0 {
                let diff = currentWeight - nutritionStore.goalWeightLbs
                HStack(spacing: 6) {
                    Image(systemName: diff == 0 ? "checkmark.circle.fill" : (diff > 0 ? "arrow.down.circle.fill" : "arrow.up.circle.fill"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(diff == 0 ? accentColor : .white.opacity(0.5))

                    Text(diff == 0 ? "At goal weight" : "\(abs(diff)) lbs \(diff > 0 ? "to lose" : "to gain") to reach goal")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
        }
        .padding(18)
        .background(cardBackground)
    }

    // MARK: - Log Button

    private var logButton: some View {
        Button {
            logWeight()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 16, weight: .heavy))

                Text("Log Weight")
                    .font(.system(size: 18, weight: .black, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .foregroundStyle(canLog ? .white : .white.opacity(0.55))
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(canLog ? accentColor : HomeDashboardStyle.Palette.chrome(for: colorScheme))
            )
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
        .disabled(!canLog)
    }

    // MARK: - Helpers

    private var stickyLogBar: some View {
        VStack(spacing: 0) {
            logButton
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 10)
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(HomeDashboardStyle.Palette.raisedPanel(for: colorScheme))
            .shadow(color: HomeDashboardStyle.Shadow.panel(for: colorScheme), radius: 18, x: 0, y: 10)
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
            )
    }

    private var canLog: Bool {
        guard let weight = Int(weightInput.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return false
        }
        return weight > 0 && weight < 1000
    }

    private func logWeight() {
        guard let weight = Int(weightInput.trimmingCharacters(in: .whitespacesAndNewlines)),
              weight > 0 else { return }

        // PostHog: Track weight logging
        let goalDiff = nutritionStore.goalWeightLbs > 0 ? weight - nutritionStore.goalWeightLbs : 0
        PostHogSDK.shared.capture("weight_logged", properties: [
            "weight_lbs": weight,
            "lbs_from_goal": goalDiff,
        ])

        // Dismiss immediately
        dismiss()
        onDismiss()

        // Log weight in background
        Task {
            await nutritionStore.logWeight(weight, userId: authManager.currentUserId)
        }
    }
}
