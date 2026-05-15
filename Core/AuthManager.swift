import Foundation
import Supabase
import PostHog

@MainActor
final class AuthManager: ObservableObject {
    @Published private(set) var isAuthenticated = false
    @Published private(set) var currentUserId: UUID?
    @Published private(set) var currentPhone: String?
    @Published private(set) var isLoading = true
    @Published var needsOnboarding = false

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
                isAuthenticated = true
            case .signedOut:
                currentUserId = nil
                isAuthenticated = false
                needsOnboarding = false
            default:
                break
            }
        }
    }

    func sendOTP(phone: String) async throws {
        print("Sending OTP to phone: \(phone)")
        try await supabase.auth.signInWithOTP(phone: phone)
        print("OTP sent successfully")
    }

    func verifyOTP(phone: String, code: String) async throws {
        print("Verifying OTP for phone: \(phone)")
        isSigningIn = true
        defer { isSigningIn = false }
        let session = try await supabase.auth.verifyOTP(phone: phone, token: code, type: .sms)
        print("OTP verified, user id: \(session.user.id)")
        currentUserId = session.user.id
        currentPhone = phone

        // Check if this is a new user (needs onboarding)
        let isNewUser = await checkIfNewUser(userId: session.user.id)

        if isNewUser {
            // Create initial profile and goals
            do {
                try await createInitialUserData(userId: session.user.id, phone: phone)
                print("Initial user data created successfully")
            } catch {
                print("Failed to create initial user data: \(error)")
            }
            needsOnboarding = true
            // PostHog: Identify and track new user sign-up with first_seen_date
            PostHogSDK.shared.identify(session.user.id.uuidString, userProperties: [
                "$set_once": ["first_seen_date": ISO8601DateFormatter().string(from: Date())]
            ])
            PostHogSDK.shared.capture("user_signed_up")
        } else {
            // PostHog: Identify and track returning user sign-in
            PostHogSDK.shared.identify(session.user.id.uuidString)
            PostHogSDK.shared.capture("user_signed_in")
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

    private func createInitialUserData(userId: UUID, phone: String) async throws {
        // Create profile with phone number
        let profile = DBProfile(
            id: userId,
            email: nil,
            phone: phone,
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
