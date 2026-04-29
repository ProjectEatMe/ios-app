import Foundation

// MARK: - Profile

enum UnitsPreference: String, Codable {
    case imperial
    case metric
}

struct DBProfile: Codable {
    let id: UUID
    var email: String?
    var phone: String?
    var displayName: String?
    var age: Int?
    var weightLbs: Int?
    var heightFeet: Int?
    var heightInches: Int?
    var unitsPreference: UnitsPreference?
    let createdAt: Date?
    var updatedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case email
        case phone
        case displayName = "display_name"
        case age
        case weightLbs = "weight_lbs"
        case heightFeet = "height_feet"
        case heightInches = "height_inches"
        case unitsPreference = "units_preference"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

// MARK: - Nutrition Goals

struct DBNutritionGoals: Codable {
    let userId: UUID
    var calories: Int
    var proteinGrams: Double
    var carbGrams: Double
    var fatGrams: Double
    var updatedAt: Date?

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case calories
        case proteinGrams = "protein_grams"
        case carbGrams = "carb_grams"
        case fatGrams = "fat_grams"
        case updatedAt = "updated_at"
    }
}

// MARK: - Meal

struct DBMeal: Codable, Identifiable {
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
    var date: String  // DATE type returns "YYYY-MM-DD"
    let createdAt: Date?
    var updatedAt: Date?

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
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    var dateAsDate: Date {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: date) ?? Date()
    }
}

// For inserting new meals (without id, created_at)
struct DBMealInsert: Codable {
    let userId: UUID
    var title: String
    var summary: String?
    var calories: Int
    var proteinGrams: Double
    var carbGrams: Double
    var fatGrams: Double
    var detectedItems: [String]
    var thumbnailUrl: String?
    var date: String  // DATE type expects "YYYY-MM-DD"

    enum CodingKeys: String, CodingKey {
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

    init(userId: UUID, title: String, summary: String?, calories: Int, proteinGrams: Double, carbGrams: Double, fatGrams: Double, detectedItems: [String], thumbnailUrl: String?, date: Date) {
        self.userId = userId
        self.title = title
        self.summary = summary
        self.calories = calories
        self.proteinGrams = proteinGrams
        self.carbGrams = carbGrams
        self.fatGrams = fatGrams
        self.detectedItems = detectedItems
        self.thumbnailUrl = thumbnailUrl

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        self.date = formatter.string(from: date)
    }
}

// MARK: - Meal Chat

struct DBMealChat: Codable, Identifiable {
    let id: UUID
    let mealId: UUID
    var role: String
    var content: String
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case mealId = "meal_id"
        case role
        case content
        case createdAt = "created_at"
    }
}

struct DBMealChatInsert: Codable {
    let mealId: UUID
    var role: String
    var content: String

    enum CodingKeys: String, CodingKey {
        case mealId = "meal_id"
        case role
        case content
    }
}
