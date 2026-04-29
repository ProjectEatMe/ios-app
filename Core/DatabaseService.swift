import Foundation
import Supabase

actor DatabaseService {
    static let shared = DatabaseService()

    private init() {}

    // MARK: - Profile

    func fetchProfile(userId: UUID) async throws -> DBProfile? {
        try await supabase
            .from("profiles")
            .select()
            .eq("id", value: userId)
            .single()
            .execute()
            .value
    }

    func updateProfile(_ profile: DBProfile) async throws {
        try await supabase
            .from("profiles")
            .update(profile)
            .eq("id", value: profile.id)
            .execute()
    }

    // MARK: - Nutrition Goals

    func fetchGoals(userId: UUID) async throws -> DBNutritionGoals? {
        try await supabase
            .from("nutrition_goals")
            .select()
            .eq("user_id", value: userId)
            .single()
            .execute()
            .value
    }

    func updateGoals(_ goals: DBNutritionGoals) async throws {
        try await supabase
            .from("nutrition_goals")
            .upsert(goals)
            .execute()
    }

    // MARK: - Meals

    func fetchMeals(userId: UUID, date: Date? = nil) async throws -> [DBMeal] {
        if let date = date {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withFullDate]
            let dateString = formatter.string(from: date)
            return try await supabase
                .from("meals")
                .select()
                .eq("user_id", value: userId)
                .eq("date", value: dateString)
                .order("created_at", ascending: false)
                .execute()
                .value
        } else {
            return try await supabase
                .from("meals")
                .select()
                .eq("user_id", value: userId)
                .order("created_at", ascending: false)
                .execute()
                .value
        }
    }

    func fetchTodaysMeals(userId: UUID) async throws -> [DBMeal] {
        try await fetchMeals(userId: userId, date: Date())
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

    func updateMeal(_ meal: DBMeal) async throws {
        try await supabase
            .from("meals")
            .update(meal)
            .eq("id", value: meal.id)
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
        try await supabase
            .from("meal_chats")
            .select()
            .eq("meal_id", value: mealId)
            .order("created_at", ascending: true)
            .execute()
            .value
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
            detectedItems: meal.detectedItems,
            thumbnailUrl: meal.thumbnailUrl,
            date: meal.date
        )

        return try await supabase
            .from("meals")
            .insert(mealWithId)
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
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let dateString = dateFormatter.string(from: date)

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
        let dateFormatter = DateFormatter()
        dateFormatter.dateFormat = "yyyy-MM-dd"
        let dateString = dateFormatter.string(from: date)

        let path = "\(userId.uuidString.lowercased())/\(dateString)/\(mealId.uuidString.lowercased()).jpg"
        _ = try await supabase.storage
            .from("meal_photos")
            .remove(paths: [path])
    }
}
