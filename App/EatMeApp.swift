import SwiftUI

@main
struct EatMeApp: App {
    @ObservedObject private var authManager = AuthManager.shared

    var body: some Scene {
        WindowGroup {
            RootContentView()
                .environmentObject(authManager)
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
