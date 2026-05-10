import SwiftUI
import PostHog

struct WeightEntryView: View {
    let onDismiss: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager

    @State private var weightInput = ""
    @FocusState private var isTextFieldFocused: Bool

    private let accentColor = Color(red: 0.55, green: 0.35, blue: 0.85)

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.08, green: 0.08, blue: 0.09)
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 24) {
                        headerCard
                        weightInputCard
                        logButton
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Log Weight")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }

                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.5))
                            .padding(8)
                            .background(
                                Circle()
                                    .fill(.white.opacity(0.1))
                            )
                    }
                }
            }
            .toolbarBackground(Color(red: 0.08, green: 0.08, blue: 0.09), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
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
        VStack(spacing: 12) {
            Image(systemName: "scalemass.fill")
                .font(.system(size: 40, weight: .medium))
                .foregroundStyle(accentColor)

            Text("Log your weight")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("Track your progress over time")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.5))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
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
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(.white.opacity(0.06))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(.white.opacity(isTextFieldFocused ? 0.2 : 0.08), lineWidth: 1)
                            )
                    )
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
                    .font(.system(size: 16, weight: .semibold))

                Text("Log Weight")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .foregroundStyle(canLog ? .white : .white.opacity(0.4))
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(canLog ? accentColor : accentColor.opacity(0.3))
            )
        }
        .buttonStyle(.plain)
        .disabled(!canLog)
    }

    // MARK: - Helpers

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color.white.opacity(0.05))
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
