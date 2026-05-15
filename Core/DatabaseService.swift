import Foundation
import Supabase

actor DatabaseService {
    static let shared = DatabaseService()

    private init() {}

    func currentSessionUserId() async -> UUID? {
        do {
            let session = try await supabase.auth.session
            return session.user.id
        } catch {
            return nil
        }
    }

    // MARK: - Profile

    func fetchProfile(userId: UUID) async throws -> DBProfile? {
        try await retryingTransientNetworkErrors {
            try await supabase
                .from("profiles")
                .select()
                .eq("id", value: userId)
                .single()
                .execute()
                .value
        }
    }

    func updateProfile(_ profile: DBProfile) async throws {
        try await retryingTransientNetworkErrors {
            try await supabase
                .from("profiles")
                .update(profile)
                .eq("id", value: profile.id)
                .execute()
        }
    }

    func insertProfile(_ profile: DBProfile) async throws {
        try await retryingTransientNetworkErrors {
            try await supabase
                .from("profiles")
                .insert(profile)
                .execute()
        }
    }

    func upsertProfile(_ profile: DBProfile) async throws {
        try await retryingTransientNetworkErrors {
            try await supabase
                .from("profiles")
                .upsert(profile)
                .execute()
        }
    }

    // MARK: - Nutrition Goals

    func fetchGoals(userId: UUID) async throws -> DBNutritionGoals? {
        let goals: [DBNutritionGoals] = try await retryingTransientNetworkErrors {
            try await supabase
                .from("nutrition_goals")
                .select()
                .eq("user_id", value: userId)
                .limit(1)
                .execute()
                .value
        }

        return goals.first
    }

    func updateGoals(_ goals: DBNutritionGoals) async throws {
        try await upsertGoals(goals)
    }

    func upsertGoals(_ goals: DBNutritionGoals) async throws {
        do {
            try await retryingTransientNetworkErrors {
                try await supabase
                    .from("nutrition_goals")
                    .upsert(goals)
                    .execute()
            }
        } catch {
            guard isMissingFiberColumnError(error) else {
                throw error
            }

            print("[DatabaseService] nutrition_goals.fiber_grams missing from schema cache; saving goals without fiber")
            try await retryingTransientNetworkErrors {
                try await supabase
                    .from("nutrition_goals")
                    .upsert(DBNutritionGoalsWithoutFiber(goals))
                    .execute()
            }
        }
    }

    // MARK: - Meals

    func fetchMeals(userId: UUID, date: Date? = nil) async throws -> [DBMeal] {
        if let date = date {
            let dateString = DatabaseDateCoding.string(from: date)
            return try await retryingTransientNetworkErrors {
                try await supabase
                    .from("meals")
                    .select()
                    .eq("user_id", value: userId)
                    .eq("date", value: dateString)
                    .order("created_at", ascending: false)
                    .execute()
                    .value
            }
        } else {
            return try await retryingTransientNetworkErrors {
                try await supabase
                    .from("meals")
                    .select()
                    .eq("user_id", value: userId)
                    .order("created_at", ascending: false)
                    .execute()
                    .value
            }
        }
    }

    func fetchTodaysMeals(userId: UUID) async throws -> [DBMeal] {
        try await fetchMeals(userId: userId, date: Date())
    }

    func fetchMeals(userId: UUID, startDate: Date, endDate: Date) async throws -> [DBMeal] {
        let startDateString = DatabaseDateCoding.string(from: startDate)
        let endDateString = DatabaseDateCoding.string(from: endDate)

        return try await retryingTransientNetworkErrors {
            try await supabase
                .from("meals")
                .select()
                .eq("user_id", value: userId)
                .gte("date", value: startDateString)
                .lte("date", value: endDateString)
                .order("created_at", ascending: false)
                .execute()
                .value
        }
    }

    func insertMeal(_ meal: DBMealInsert) async throws -> DBMeal {
        try await supabase
            .from("meals")
            .insert(meal)
            .select()
            .single()
            .execute()
            .value
    }

    func updateMeal(id: UUID, update: DBMealUpdate) async throws {
        try await supabase
            .from("meals")
            .update(update)
            .eq("id", value: id)
            .execute()
    }

    func deleteMeal(id: UUID) async throws {
        try await supabase
            .from("meals")
            .delete()
            .eq("id", value: id)
            .execute()
    }

    // MARK: - Meal Chats

    func fetchMealChats(mealId: UUID) async throws -> [DBMealChat] {
        try await retryingTransientNetworkErrors {
            try await supabase
                .from("meal_chats")
                .select()
                .eq("meal_id", value: mealId)
                .order("created_at", ascending: true)
                .execute()
                .value
        }
    }

    func insertMealChat(_ chat: DBMealChatInsert) async throws -> DBMealChat {
        try await supabase
            .from("meal_chats")
            .insert(chat)
            .select()
            .single()
            .execute()
            .value
    }

    func insertMealChats(_ chats: [DBMealChatInsert]) async throws -> [DBMealChat] {
        guard !chats.isEmpty else { return [] }
        return try await supabase
            .from("meal_chats")
            .insert(chats)
            .select()
            .execute()
            .value
    }

    func upsertMealChats(_ chats: [DBMealChatInsert]) async throws -> [DBMealChat] {
        guard !chats.isEmpty else { return [] }
        return try await supabase
            .from("meal_chats")
            .upsert(chats, onConflict: "id")
            .select()
            .execute()
            .value
    }

    func deleteMealChats(mealId: UUID) async throws {
        try await supabase
            .from("meal_chats")
            .delete()
            .eq("meal_id", value: mealId)
            .execute()
    }

    // MARK: - Meal with specific ID

    func insertMealWithId(id: UUID, meal: DBMealInsert) async throws -> DBMeal {
        struct DBMealInsertWithId: Codable {
            let id: UUID
            let userId: UUID
            var title: String
            var summary: String?
            var calories: Int
            var proteinGrams: Double
            var carbGrams: Double
            var fatGrams: Double
            var fiberGrams: Double
            var detectedItems: [String]
            var thumbnailUrl: String?
            var date: String

            enum CodingKeys: String, CodingKey {
                case id
                case userId = "user_id"
                case title
                case summary
                case calories
                case proteinGrams = "protein_grams"
                case carbGrams = "carb_grams"
                case fatGrams = "fat_grams"
                case fiberGrams = "fiber_grams"
                case detectedItems = "detected_items"
                case thumbnailUrl = "thumbnail_url"
                case date
            }
        }

        let mealWithId = DBMealInsertWithId(
            id: id,
            userId: meal.userId,
            title: meal.title,
            summary: meal.summary,
            calories: meal.calories,
            proteinGrams: meal.proteinGrams,
            carbGrams: meal.carbGrams,
            fatGrams: meal.fatGrams,
            fiberGrams: meal.fiberGrams,
            detectedItems: meal.detectedItems,
            thumbnailUrl: meal.thumbnailUrl,
            date: meal.date
        )

        return try await supabase
            .from("meals")
            .upsert(mealWithId, onConflict: "id")
            .select()
            .single()
            .execute()
            .value
    }

    // MARK: - Storage

    func uploadMealThumbnail(mealId: UUID, userId: UUID, date: Date, imageData: Data) async throws -> String {
        // Debug: Check if we have a valid session
        do {
            let session = try await supabase.auth.session
            print("[Storage] Uploading with user: \(session.user.id)")
        } catch {
            print("[Storage] WARNING: No valid auth session: \(error)")
        }

        // Format date for folder structure
        let dateString = DatabaseDateCoding.string(from: date)

        // Store in user-scoped path with date subfolder: {user_id}/{date}/{meal_id}.jpg
        let path = "\(userId.uuidString.lowercased())/\(dateString)/\(mealId.uuidString.lowercased()).jpg"
        print("[Storage] Uploading to path: \(path)")

        _ = try await supabase.storage
            .from("meal_photos")
            .upload(
                path: path,
                file: imageData,
                options: .init(contentType: "image/jpeg", upsert: true)
            )

        // Generate a signed URL valid for 1 year (effectively permanent for cached images)
        let signedURL = try await supabase.storage
            .from("meal_photos")
            .createSignedURL(path: path, expiresIn: 31536000)

        return signedURL.absoluteString
    }

    func deleteMealThumbnail(mealId: UUID, userId: UUID, date: Date) async throws {
        let dateString = DatabaseDateCoding.string(from: date)

        let path = "\(userId.uuidString.lowercased())/\(dateString)/\(mealId.uuidString.lowercased()).jpg"
        _ = try await supabase.storage
            .from("meal_photos")
            .remove(paths: [path])
    }

    // MARK: - Weight Entries

    func fetchWeightEntries(userId: UUID, startDate: Date? = nil, endDate: Date? = nil) async throws -> [DBWeightEntry] {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"

        var query = supabase
            .from("weight_entries")
            .select()
            .eq("user_id", value: userId)

        if let startDate = startDate {
            query = query.gte("date", value: formatter.string(from: startDate))
        }

        if let endDate = endDate {
            query = query.lte("date", value: formatter.string(from: endDate))
        }

        do {
            return try await retryingTransientNetworkErrors {
                try await query
                    .order("date", ascending: false)
                    .execute()
                    .value
            }
        } catch {
            if isMissingTableError(error, tableName: "weight_entries") {
                return []
            }
            throw error
        }
    }

    func fetchWeightEntry(userId: UUID, date: Date) async throws -> DBWeightEntry? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let dateString = formatter.string(from: date)

        let results: [DBWeightEntry] = try await retryingTransientNetworkErrors {
            try await supabase
                .from("weight_entries")
                .select()
                .eq("user_id", value: userId)
                .eq("date", value: dateString)
                .execute()
                .value
        }

        return results.first
    }

    func upsertWeightEntry(_ entry: DBWeightEntryInsert) async throws -> DBWeightEntry {
        try await retryingTransientNetworkErrors {
            try await supabase
                .from("weight_entries")
                .upsert(entry, onConflict: "user_id,date")
                .select()
                .single()
                .execute()
                .value
        }
    }

    func deleteWeightEntry(id: UUID) async throws {
        try await supabase
            .from("weight_entries")
            .delete()
            .eq("id", value: id)
            .execute()
    }

    // MARK: - Account Deletion

    func deleteAllUserData(userId: UUID) async throws {
        print("[DeleteAccount] Starting deletion for user: \(userId)")

        // 1. Fetch all meals to get IDs and dates for photo deletion
        let meals = try await fetchMeals(userId: userId)
        print("[DeleteAccount] Found \(meals.count) meals to delete")

        // 2. Delete all photos from storage bucket
        for meal in meals {
            do {
                try await deleteMealThumbnail(mealId: meal.id, userId: userId, date: meal.dateAsDate)
                print("[DeleteAccount] Deleted thumbnail for meal \(meal.id)")
            } catch {
                print("[DeleteAccount] Could not delete thumbnail for meal \(meal.id): \(error)")
            }
        }

        // 3. Delete all meal chats
        for meal in meals {
            do {
                try await deleteMealChats(mealId: meal.id)
                print("[DeleteAccount] Deleted chats for meal \(meal.id)")
            } catch {
                print("[DeleteAccount] Could not delete chats for meal \(meal.id): \(error)")
            }
        }

        // 4. Delete all meals
        print("[DeleteAccount] Deleting all meals...")
        try await supabase
            .from("meals")
            .delete()
            .eq("user_id", value: userId)
            .execute()
        print("[DeleteAccount] Meals deleted")

        // 5. Delete nutrition goals
        print("[DeleteAccount] Deleting nutrition goals...")
        try await supabase
            .from("nutrition_goals")
            .delete()
            .eq("user_id", value: userId)
            .execute()
        print("[DeleteAccount] Nutrition goals deleted")

        // 5.5. Delete weight entries
        print("[DeleteAccount] Deleting weight entries...")
        do {
            try await supabase
                .from("weight_entries")
                .delete()
                .eq("user_id", value: userId)
                .execute()
            print("[DeleteAccount] Weight entries deleted")
        } catch {
            if isMissingTableError(error, tableName: "weight_entries") {
                print("[DeleteAccount] Weight entries table not found; skipping")
            } else {
                throw error
            }
        }

        // 6. Delete profile
        print("[DeleteAccount] Deleting profile...")
        try await supabase
            .from("profiles")
            .delete()
            .eq("id", value: userId)
            .execute()
        print("[DeleteAccount] Profile deleted")

        print("[DeleteAccount] All user data deleted successfully")
    }

    private func isMissingTableError(_ error: Error, tableName: String) -> Bool {
        guard let error = error as? PostgrestError else {
            return false
        }

        return error.code == "PGRST205" && error.message.contains(tableName)
    }

    private func isMissingFiberColumnError(_ error: Error) -> Bool {
        guard let error = error as? PostgrestError else {
            return false
        }

        return error.code == "PGRST204"
            && error.message.contains("fiber_grams")
            && error.message.contains("nutrition_goals")
    }

    private func retryingTransientNetworkErrors<T>(
        attempts: Int = 3,
        operation: () async throws -> T
    ) async throws -> T {
        var lastError: Error?

        for attempt in 1...attempts {
            do {
                return try await operation()
            } catch {
                lastError = error

                guard attempt < attempts, isTransientNetworkError(error) else {
                    throw error
                }

                let delayNanoseconds = UInt64(attempt) * 350_000_000
                try? await Task.sleep(nanoseconds: delayNanoseconds)
            }
        }

        throw lastError ?? URLError(.unknown)
    }

    private func isTransientNetworkError(_ error: Error) -> Bool {
        let nsError = error as NSError
        guard nsError.domain == NSURLErrorDomain else {
            return false
        }

        return [
            NSURLErrorTimedOut,
            NSURLErrorCannotFindHost,
            NSURLErrorCannotConnectToHost,
            NSURLErrorNetworkConnectionLost,
            NSURLErrorDNSLookupFailed,
            NSURLErrorNotConnectedToInternet
        ].contains(nsError.code)
    }
}
