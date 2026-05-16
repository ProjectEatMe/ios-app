import Foundation
import Supabase
import PostHog
import AuthenticationServices

enum AuthError: LocalizedError {
    case noIdentityToken
    case invalidCredential
    case userCancelled
    case unknown(Error)

    var errorDescription: String? {
        switch self {
        case .noIdentityToken:
            return "Unable to get identity token from Apple"
        case .invalidCredential:
            return "Invalid Apple credential"
        case .userCancelled:
            return "Sign in was cancelled"
        case .unknown(let error):
            return error.localizedDescription
        }
    }
}

@MainActor
final class AuthManager: ObservableObject {
    @Published private(set) var isAuthenticated = false
    @Published private(set) var currentUserId: UUID?
    @Published private(set) var currentEmail: String?
    @Published private(set) var isLoading = true
    @Published var needsOnboarding = false

    /// Stores the given name from Apple Sign-In for pre-populating onboarding
    @Published private(set) var appleProvidedGivenName: String?

    private var isSigningIn = false

    static let shared = AuthManager()

    private init() {
        Task {
            await checkSession()
            await listenToAuthChanges()
        }
    }

    func checkSession() async {
        isLoading = true
        do {
            let session = try await supabase.auth.session
            currentUserId = session.user.id
            currentEmail = session.user.email

            // Check if user has completed onboarding
            needsOnboarding = await checkIfNeedsOnboarding(userId: session.user.id)

            isAuthenticated = true
        } catch {
            currentUserId = nil
            isAuthenticated = false
        }
        isLoading = false
    }

    private func checkIfNeedsOnboarding(userId: UUID) async -> Bool {
        do {
            let profile: DBProfile? = try await supabase
                .from("profiles")
                .select()
                .eq("id", value: userId)
                .single()
                .execute()
                .value

            // User needs onboarding if profile doesn't exist or displayName is not set
            guard let profile = profile else { return true }
            return profile.displayName == nil || profile.displayName?.isEmpty == true
        } catch {
            // If we can't fetch the profile, assume onboarding is needed
            return true
        }
    }

    private func listenToAuthChanges() async {
        for await (event, session) in supabase.auth.authStateChanges {
            switch event {
            case .signedIn:
                guard !isSigningIn else { continue }
                currentUserId = session?.user.id
                currentEmail = session?.user.email
                isAuthenticated = true
            case .signedOut:
                currentUserId = nil
                currentEmail = nil
                isAuthenticated = false
                needsOnboarding = false
            default:
                break
            }
        }
    }

    func signInWithApple(credential: ASAuthorizationAppleIDCredential) async throws {
        guard let identityTokenData = credential.identityToken,
              let identityToken = String(data: identityTokenData, encoding: .utf8) else {
            throw AuthError.noIdentityToken
        }

        print("Signing in with Apple, user identifier: \(credential.user)")
        isSigningIn = true
        defer { isSigningIn = false }

        // Extract name from credential (only available on first sign-in)
        if let givenName = credential.fullName?.givenName {
            appleProvidedGivenName = givenName
        }

        let session = try await supabase.auth.signInWithIdToken(
            credentials: .init(
                provider: .apple,
                idToken: identityToken
            )
        )

        print("Apple Sign-In successful, user id: \(session.user.id)")
        currentUserId = session.user.id
        currentEmail = session.user.email ?? credential.email

        // Check if this is a new user (needs onboarding)
        let isNewUser = await checkIfNewUser(userId: session.user.id)

        if isNewUser {
            // Create initial profile and goals
            do {
                try await createInitialUserData(userId: session.user.id, email: currentEmail)
                print("Initial user data created successfully")
            } catch {
                print("Failed to create initial user data: \(error)")
            }
            needsOnboarding = true
            // PostHog: Identify and track new user sign-up with first_seen_date
            PostHogSDK.shared.identify(session.user.id.uuidString, userProperties: [
                "$set_once": ["first_seen_date": ISO8601DateFormatter().string(from: Date())]
            ])
            PostHogSDK.shared.capture("user_signed_up", properties: [
                "auth_method": "apple"
            ])
        } else {
            // PostHog: Identify and track returning user sign-in
            PostHogSDK.shared.identify(session.user.id.uuidString)
            PostHogSDK.shared.capture("user_signed_in", properties: [
                "auth_method": "apple"
            ])
        }

        isAuthenticated = true
        print("Auth completed, needsOnboarding=\(needsOnboarding), isAuthenticated=\(isAuthenticated)")
    }

    private func checkIfNewUser(userId: UUID) async -> Bool {
        do {
            let _: DBProfile? = try await supabase
                .from("profiles")
                .select()
                .eq("id", value: userId)
                .single()
                .execute()
                .value
            return false // Profile exists, not a new user
        } catch {
            return true // No profile found, new user
        }
    }

    func signOut() async throws {
        // PostHog: Capture sign-out before reset
        PostHogSDK.shared.capture("user_signed_out")
        PostHogSDK.shared.reset()
        try await supabase.auth.signOut()
        currentUserId = nil
        currentEmail = nil
        appleProvidedGivenName = nil
        isAuthenticated = false
        needsOnboarding = false
    }

    func deleteAccount() async throws {
        guard let userId = currentUserId else {
            throw NSError(domain: "AuthManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "No user logged in"])
        }

        // PostHog: Capture account deletion before data is wiped
        PostHogSDK.shared.capture("account_deleted")

        // Delete all user data from database and storage
        try await DatabaseService.shared.deleteAllUserData(userId: userId)

        // Sign out the user
        try await signOut()
    }

    func completeOnboarding() {
        needsOnboarding = false
    }

    private func createInitialUserData(userId: UUID, email: String?) async throws {
        // Create profile with email
        let profile = DBProfile(
            id: userId,
            email: email,
            phone: nil,
            displayName: nil,
            gender: nil,
            activityLevel: nil,
            age: nil,
            weightLbs: nil,
            goalWeightLbs: nil,
            weeklyWeightChangeRate: nil,
            heightFeet: nil,
            heightInches: nil,
            unitsPreference: nil,
            healthKitEnabled: nil,
            createdAt: nil,
            updatedAt: nil
        )
        try await DatabaseService.shared.insertProfile(profile)

        // Create default goals
        let goals = DBNutritionGoals(
            userId: userId,
            calories: 2000,
            proteinGrams: 150,
            carbGrams: 200,
            fatGrams: 65,
            fiberGrams: Double(NutritionCalculator.recommendedFiberGrams(forCalories: 2000)),
            updatedAt: nil
        )
        try await DatabaseService.shared.upsertGoals(goals)
    }
}
