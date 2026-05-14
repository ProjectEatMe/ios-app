import SwiftUI
import PostHog

enum PostHogEnv: String {
    case projectToken = "POSTHOG_PROJECT_TOKEN"
    case host = "POSTHOG_HOST"

    var value: String {
        guard let value = ProcessInfo.processInfo.environment[rawValue] else {
            fatalError("Set \(rawValue) in the Xcode scheme environment variables.")
        }
        return value
    }
}

@main
struct EatMeApp: App {
    @ObservedObject private var authManager = AuthManager.shared

    init() {
        let config = PostHogConfig(apiKey: PostHogEnv.projectToken.value, host: PostHogEnv.host.value)
        config.captureApplicationLifecycleEvents = true
        config.sessionReplay = true
        config.sessionReplayConfig.maskAllTextInputs = true  // Privacy: mask text inputs
        config.sessionReplayConfig.maskAllImages = false
        PostHogSDK.shared.setup(config)

        // Start HealthKit observation if authorized
        if HealthKitService.shared.isAuthorized {
            HealthKitService.shared.startObservingChanges()
        }
    }

    var body: some Scene {
        WindowGroup {
            RootContentView()
                .environmentObject(authManager)
                .task {
                    await NotificationService.shared.setupRemindersIfAuthorized()
                }
        }
    }
}

struct RootContentView: View {
    @EnvironmentObject var authManager: AuthManager

    var body: some View {
        Group {
            if authManager.isLoading {
                loadingView
            } else if authManager.isAuthenticated {
                if authManager.needsOnboarding {
                    OnboardingGoalsView(authManager: authManager)
                } else {
                    AppRootView()
                }
            } else {
                AuthenticationView(authManager: authManager)
            }
        }
    }

    private var loadingView: some View {
        AppLoadingView()
    }
}

private struct AppLoadingView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var isBreathing = false

    var body: some View {
        ZStack {
            HomeDashboardStyle.Palette.screenGradient(for: colorScheme)
                .ignoresSafeArea()

            LinearGradient(
                colors: [
                    .white.opacity(colorScheme == .dark ? 0.20 : 0.28),
                    .white.opacity(0.05),
                    .clear
                ],
                startPoint: .topLeading,
                endPoint: .center
            )
            .ignoresSafeArea()

            VStack(spacing: 26) {
                Image("AppBrandIcon")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 132, height: 132)
                    .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 32, style: .continuous)
                            .stroke(.white.opacity(colorScheme == .dark ? 0.32 : 0.46), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.22), radius: 24, x: 0, y: 18)
                    .shadow(
                        color: HomeDashboardStyle.Palette.blue.opacity(isBreathing ? 0.44 : 0.22),
                        radius: isBreathing ? 34 : 18,
                        x: 0,
                        y: isBreathing ? 16 : 10
                    )
                    .scaleEffect(isBreathing ? 1.025 : 0.985)

                AppLoadingIndicator()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading Eat Me")
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.7).repeatForever(autoreverses: true)) {
                isBreathing = true
            }
        }
    }
}

private struct AppLoadingIndicator: View {
    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<3, id: \.self) { index in
                AppLoadingPulse(delay: Double(index) * 0.14)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(
            Capsule(style: .continuous)
                .fill(.white.opacity(0.18))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(.white.opacity(0.34), lineWidth: 1)
        )
    }
}

private struct AppLoadingPulse: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isExpanded = false
    let delay: Double

    var body: some View {
        Capsule(style: .continuous)
            .fill(.white.opacity(isExpanded ? 0.96 : 0.42))
            .frame(width: isExpanded ? 22 : 8, height: 6)
            .animation(
                reduceMotion ? nil : .easeInOut(duration: 0.72).repeatForever(autoreverses: true).delay(delay),
                value: isExpanded
            )
            .onAppear {
                guard !reduceMotion else { return }
                isExpanded = true
            }
    }
}
