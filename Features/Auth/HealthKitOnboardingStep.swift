import SwiftUI
import PostHog

struct HealthKitOnboardingStep: View {
    @Binding var isHealthKitEnabled: Bool
    var onAlreadyConnected: (() -> Void)? = nil

    @State private var isRequesting = false
    @State private var hasCheckedAuthorization = false

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            Image(systemName: "heart.fill")
                .font(.system(size: 64))
                .foregroundStyle(.red)

            VStack(spacing: 8) {
                Text("Connect Apple Health")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("Get personalized calorie adjustments based on your actual daily activity")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            VStack(alignment: .leading, spacing: 16) {
                benefitRow(icon: "flame.fill", color: .orange, text: "Track real calories burned")
                benefitRow(icon: "figure.walk", color: .green, text: "Sync your daily steps")
                benefitRow(icon: "target", color: .blue, text: "More accurate calorie goals")
            }
            .padding(.horizontal, 48)

            if HealthKitService.shared.isHealthKitAvailable {
                Button {
                    connectHealthKit()
                } label: {
                    HStack(spacing: 8) {
                        if isRequesting {
                            ProgressView()
                                .tint(.white)
                        } else if isHealthKitEnabled {
                            Image(systemName: "checkmark.circle.fill")
                            Text("Connected")
                        } else {
                            Image(systemName: "heart.fill")
                            Text("Connect Health")
                        }
                    }
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(isHealthKitEnabled ? Color.green : Color.red)
                    .foregroundStyle(.white)
                    .cornerRadius(12)
                }
                .disabled(isRequesting || isHealthKitEnabled)
                .padding(.horizontal, 48)
            } else {
                Text("Apple Health is not available on this device")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()
            Spacer()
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
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 24)

            Text(text)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.primary)

            Spacer()
        }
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
