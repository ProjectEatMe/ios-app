import SwiftUI
import PostHog

struct HealthKitOnboardingStep: View {
    @Binding var isHealthKitEnabled: Bool
    var onAlreadyConnected: (() -> Void)? = nil
    @Environment(\.colorScheme) private var colorScheme

    @State private var isRequesting = false
    @State private var hasCheckedAuthorization = false

    var body: some View {
        AuthFlowStepContainer(
            systemImage: "heart.fill",
            title: "Connect Apple Health",
            subtitle: "Get personalized calorie adjustments based on your actual daily activity",
            accent: HomeDashboardStyle.Palette.berry
        ) {
            VStack(alignment: .leading, spacing: 16) {
                benefitRow(icon: "flame.fill", color: HomeDashboardStyle.Palette.orange, text: "Track real calories burned")
                benefitRow(icon: "figure.walk", color: HomeDashboardStyle.Palette.mint, text: "Sync your daily steps")
                benefitRow(icon: "target", color: HomeDashboardStyle.Palette.blue, text: "More accurate calorie goals")
            }

            if HealthKitService.shared.isHealthKitAvailable {
                Button {
                    connectHealthKit()
                } label: {
                    HStack(spacing: 8) {
                        if isRequesting {
                            ProgressView()
                                .tint(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                        } else if isHealthKitEnabled {
                            Image(systemName: "checkmark.circle.fill")
                            Text("Connected")
                        } else {
                            Image(systemName: "heart.fill")
                            Text("Connect Health")
                        }
                    }
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(
                        RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.control, style: .continuous)
                            .fill(isHealthKitEnabled ? HomeDashboardStyle.Palette.mint : HomeDashboardStyle.Palette.berry)
                    )
                    .foregroundStyle(.white)
                    .overlay(
                        RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.control, style: .continuous)
                            .stroke(.white.opacity(0.28), lineWidth: 1)
                    )
                    .shadow(
                        color: (isHealthKitEnabled ? HomeDashboardStyle.Palette.mint : HomeDashboardStyle.Palette.berry).opacity(0.22),
                        radius: 14,
                        x: 0,
                        y: 8
                    )
                }
                .buttonStyle(HomeDashboardPressButtonStyle())
                .disabled(isRequesting || isHealthKitEnabled)
            } else {
                HomeDashboardStatusPill(
                    text: "Apple Health is not available on this device",
                    systemImage: "iphone.slash",
                    color: HomeDashboardStyle.Palette.orange
                )
            }
        }
        .onAppear {
            // Check if already authorized and skip this step
            guard !hasCheckedAuthorization else { return }
            hasCheckedAuthorization = true

            if HealthKitService.shared.isAuthorized {
                isHealthKitEnabled = true
                onAlreadyConnected?()
            }
        }
    }

    private func benefitRow(icon: String, color: Color, text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(color.opacity(0.14))
                )

            Text(text)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(.primary)
                .lineLimit(2)

            Spacer()
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .homeDashboardField(cornerRadius: HomeDashboardStyle.Radius.control)
    }

    private func connectHealthKit() {
        isRequesting = true

        Task {
            let granted = await HealthKitService.shared.requestAuthorization()
            isHealthKitEnabled = granted

            PostHogSDK.shared.capture("healthkit_authorization_requested", properties: [
                "granted": granted,
                "source": "onboarding"
            ])

            isRequesting = false
        }
    }
}

#Preview {
    HealthKitOnboardingStep(isHealthKitEnabled: .constant(false))
}
