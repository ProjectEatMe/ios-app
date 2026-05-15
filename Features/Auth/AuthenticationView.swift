import SwiftUI
import PostHog

struct AuthenticationView: View {
    @ObservedObject var authManager: AuthManager
    @Environment(\.colorScheme) private var colorScheme

    @State private var phoneNumber = ""
    @State private var otpCode = ""
    @State private var isAwaitingOTP = false
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    headerSection

                    formSection

                    if let errorMessage {
                        AuthFlowErrorPanel(message: errorMessage)
                    }

                    actionButton

                    if isAwaitingOTP {
                        resendButton
                    }
                }
                .frame(maxWidth: 460)
                .padding(.horizontal, 20)
                .padding(.top, 58)
                .padding(.bottom, 44)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture().onEnded {
                dismissKeyboard()
            })
            .homeDashboardScreenBackground()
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
                        .stroke(.white.opacity(colorScheme == .dark ? 0.32 : 0.48), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.18), radius: 20, x: 0, y: 14)

            VStack(spacing: 5) {
                Text("EatMe")
                    .font(.system(size: 42, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Text(isAwaitingOTP ? "Enter the code we sent you" : "Start with your phone number")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
                    .multilineTextAlignment(.center)
            }
        }
    }

    private var formSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !isAwaitingOTP {
                Text("Phone number")
                    .font(.system(size: 13, weight: .black, design: .rounded))
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    AuthFlowPrefixField(text: "+1")

                    TextField(
                        "",
                        text: $phoneNumber,
                        prompt: Text("555 123 4567").foregroundStyle(.white.opacity(0.54))
                    )
                    .textContentType(.telephoneNumber)
                    .keyboardType(.phonePad)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 15)
                    .frame(height: 56)
                    .homeDashboardField(cornerRadius: HomeDashboardStyle.Radius.control)
                    .onChange(of: phoneNumber) { _, newValue in
                        phoneNumber = formatPhoneNumber(newValue)
                    }
                }
            } else {
                HStack {
                    Text("Verification code")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundStyle(.secondary)

                    Spacer()

                    Text("+1 \(phoneNumber)")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.tertiary)
                }

                TextField(
                    "",
                    text: $otpCode,
                    prompt: Text("000 000").foregroundStyle(.white.opacity(0.54))
                )
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .font(.system(size: 28, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .tracking(2)
                .padding(.horizontal, 15)
                .frame(height: 64)
                .homeDashboardField(cornerRadius: HomeDashboardStyle.Radius.control)
                .onChange(of: otpCode) { _, newValue in
                    otpCode = formatOTPCode(newValue)
                }
            }
        }
        .padding(18)
        .homeDashboardPanel(fill: HomeDashboardStyle.Palette.raisedPanel(for: colorScheme))
    }

    private var actionButton: some View {
        AuthFlowPrimaryButton(
            title: isAwaitingOTP ? "Verify" : "Continue",
            systemImage: isAwaitingOTP ? "checkmark" : "arrow.right",
            isLoading: isLoading,
            isEnabled: isFormValid
        ) {
            Task {
                if isAwaitingOTP {
                    await verifyOTP()
                } else {
                    await sendOTP()
                }
            }
        }
    }

    private var resendButton: some View {
        AuthFlowSecondaryButton(title: "Use a different number", systemImage: "arrow.counterclockwise") {
            withAnimation {
                isAwaitingOTP = false
                otpCode = ""
                errorMessage = nil
            }
        }
    }

    private var isFormValid: Bool {
        if isAwaitingOTP {
            let digits = otpCode.filter { $0.isNumber }
            return digits.count == 6
        }
        // Phone validation - exactly 10 digits
        let digits = phoneNumber.filter { $0.isNumber }
        return digits.count == 10
    }

    private func sendOTP() async {
        errorMessage = nil
        isLoading = true

        do {
            let digits = phoneNumber.filter { $0.isNumber }
            try await authManager.sendOTP(phone: "+1\(digits)")
            // PostHog: Track OTP request
            PostHogSDK.shared.capture("otp_requested")
            withAnimation {
                isAwaitingOTP = true
            }
        } catch {
            errorMessage = parseAuthError(error)
        }

        isLoading = false
    }

    private func verifyOTP() async {
        errorMessage = nil
        isLoading = true

        do {
            let phoneDigits = phoneNumber.filter { $0.isNumber }
            let otpDigits = otpCode.filter { $0.isNumber }
            try await authManager.verifyOTP(phone: "+1\(phoneDigits)", code: otpDigits)
        } catch {
            errorMessage = parseAuthError(error)
        }

        isLoading = false
    }

    private func parseAuthError(_ error: Error) -> String {
        let message = "\(error)".lowercased()
        print("Auth error: \(error)")

        if message.contains("rate limit") {
            return "Too many attempts. Please wait a few minutes."
        }
        if message.contains("invalid") && message.contains("otp") {
            return "Invalid code. Please try again."
        }
        if message.contains("expired") {
            return "Code expired. Please request a new one."
        }
        if message.contains("phone") && message.contains("invalid") {
            return "Please enter a valid phone number."
        }
        if message.contains("network") || message.contains("connection") {
            return "Network error. Please check your connection."
        }

        return error.localizedDescription
    }

    private func formatPhoneNumber(_ input: String) -> String {
        let digits = input.filter { $0.isNumber }
        let limited = String(digits.prefix(10))

        var result = ""
        for (index, digit) in limited.enumerated() {
            if index == 3 || index == 6 {
                result += " "
            }
            result += String(digit)
        }
        return result
    }

    private func formatOTPCode(_ input: String) -> String {
        let digits = input.filter { $0.isNumber }
        let limited = String(digits.prefix(6))

        var result = ""
        for (index, digit) in limited.enumerated() {
            if index == 3 {
                result += " "
            }
            result += String(digit)
        }
        return result
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

#Preview {
    AuthenticationView(authManager: AuthManager.shared)
}
