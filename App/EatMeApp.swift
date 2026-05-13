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
        ZStack {
            Color(.systemGroupedBackground)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                Image(systemName: "fork.knife.circle.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(Color.accentColor)

                ProgressView()
            }
        }
    }
}
