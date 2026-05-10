import SwiftUI
import PostHog

struct AuthenticationView: View {
    @ObservedObject var authManager: AuthManager

    @State private var phoneNumber = ""
    @State private var otpCode = ""
    @State private var isAwaitingOTP = false
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 32) {
                    headerSection

                    formSection

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    actionButton

                    if isAwaitingOTP {
                        resendButton
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 40)
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarHidden(true)
        }
    }

    private var headerSection: some View {
        VStack(spacing: 12) {
            Image(systemName: "fork.knife.circle.fill")
                .font(.system(size: 72))
                .foregroundStyle(accentColor)

            Text("EatMe")
                .font(.largeTitle)
                .fontWeight(.bold)

            Text(isAwaitingOTP ? "Enter verification code" : "Enter your phone number")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.top, 20)
    }

    private var formSection: some View {
        VStack(spacing: 16) {
            if !isAwaitingOTP {
                HStack(spacing: 12) {
                    Text("+1")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.primary)
                        .padding()
                        .background(Color(.systemBackground))
                        .cornerRadius(12)

                    TextField("Phone Number", text: $phoneNumber)
                        .textContentType(.telephoneNumber)
                        .keyboardType(.phonePad)
                        .padding()
                        .background(Color(.systemBackground))
                        .cornerRadius(12)
                        .onChange(of: phoneNumber) { _, newValue in
                            phoneNumber = formatPhoneNumber(newValue)
                        }
                }
            } else {
                VStack(spacing: 8) {
                    Text("Code sent to +1 \(phoneNumber)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    TextField("6-digit code", text: $otpCode)
                        .textContentType(.oneTimeCode)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.center)
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                        .padding()
                        .background(Color(.systemBackground))
                        .cornerRadius(12)
                        .onChange(of: otpCode) { _, newValue in
                            otpCode = formatOTPCode(newValue)
                        }
                }
            }
        }
    }

    private var actionButton: some View {
        Button {
            Task {
                if isAwaitingOTP {
                    await verifyOTP()
                } else {
                    await sendOTP()
                }
            }
        } label: {
            Group {
                if isLoading {
                    ProgressView()
                        .tint(.white)
                } else {
                    Text(isAwaitingOTP ? "Verify" : "Continue")
                        .fontWeight(.semibold)
                }
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(isFormValid ? accentColor : Color.gray.opacity(0.5))
            .foregroundStyle(.white)
            .cornerRadius(12)
        }
        .disabled(!isFormValid || isLoading)
    }

    private var resendButton: some View {
        Button {
            withAnimation {
                isAwaitingOTP = false
                otpCode = ""
                errorMessage = nil
            }
        } label: {
            Text("Use a different number")
                .font(.footnote)
                .foregroundStyle(accentColor)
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

    private var accentColor: Color {
        Color(red: 0.35, green: 0.78, blue: 0.48)
    }
}

#Preview {
    AuthenticationView(authManager: AuthManager.shared)
}
