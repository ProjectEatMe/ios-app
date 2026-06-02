import SwiftUI
import AuthenticationServices
import PostHog

struct AuthenticationView: View {
    @ObservedObject var authManager: AuthManager
    @Environment(\.colorScheme) private var colorScheme

    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 24) {
                        headerSection

                        signInSection

                        if let errorMessage {
                            AuthFlowErrorPanel(message: errorMessage)
                        }
                    }
                    .frame(maxWidth: 460)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 44)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: proxy.size.height, alignment: .center)
                }
                .homeDashboardScreenBackground()
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var headerSection: some View {
        VStack(spacing: 14) {
            Image("AppBrandIcon")
                .resizable()
                .scaledToFit()
                .frame(width: 92, height: 92)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.18), radius: 20, x: 0, y: 14)

            Text("Track your nutrition effortlessly")
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))
                .multilineTextAlignment(.center)
        }
    }

    private var signInSection: some View {
        VStack(spacing: 16) {
            Text("Get started")
                .font(.system(size: 13, weight: .black, design: .rounded))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)

            if isLoading {
                ProgressView()
                    .tint(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                    .frame(height: 56)
                    .frame(maxWidth: .infinity)
            } else {
                SignInWithAppleButton(.signIn, onRequest: configureAppleSignIn, onCompletion: handleAppleSignIn)
                    .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                    .frame(height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.control, style: .continuous))
            }
        }
        .padding(18)
        .homeDashboardPanel(fill: HomeDashboardStyle.Palette.raisedPanel(for: colorScheme))
    }

    private func configureAppleSignIn(_ request: ASAuthorizationAppleIDRequest) {
        request.requestedScopes = [.fullName, .email]
    }

    private func handleAppleSignIn(_ result: Result<ASAuthorization, Error>) {
        errorMessage = nil

        switch result {
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential else {
                errorMessage = "Invalid Apple credential received"
                PostHogSDK.shared.capture("apple_sign_in_failed", properties: [
                    "error": "invalid_credential"
                ])
                return
            }

            PostHogSDK.shared.capture("apple_sign_in_attempted")
            isLoading = true

            Task {
                do {
                    try await authManager.signInWithApple(credential: credential)
                } catch let error as AuthError {
                    errorMessage = error.localizedDescription
                    PostHogSDK.shared.capture("apple_sign_in_failed", properties: [
                        "error": error.localizedDescription
                    ])
                } catch {
                    errorMessage = parseAuthError(error)
                    PostHogSDK.shared.capture("apple_sign_in_failed", properties: [
                        "error": error.localizedDescription
                    ])
                }
                isLoading = false
            }

        case .failure(let error):
            // Check if user cancelled
            if let authError = error as? ASAuthorizationError,
               authError.code == .canceled {
                // User cancelled, don't show error
                return
            }

            errorMessage = parseAuthError(error)
            PostHogSDK.shared.capture("apple_sign_in_failed", properties: [
                "error": error.localizedDescription
            ])
        }
    }

    private func parseAuthError(_ error: Error) -> String {
        let message = "\(error)".lowercased()
        print("Auth error: \(error)")

        if message.contains("rate limit") {
            return "Too many attempts. Please wait a few minutes."
        }
        if message.contains("network") || message.contains("connection") {
            return "Network error. Please check your connection."
        }
        if message.contains("cancelled") || message.contains("canceled") {
            return "Sign in was cancelled."
        }

        return error.localizedDescription
    }
}

#Preview {
    AuthenticationView(authManager: AuthManager.shared)
}
