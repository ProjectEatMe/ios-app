import Foundation

enum DatabaseDateCoding {
    static func string(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    static func date(from string: String) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: string)
    }
}

// MARK: - Profile

enum UnitsPreference: String, Codable {
    case imperial
    case metric
}

enum Gender: String, Codable {
    case male
    case female
    case other
}

enum ActivityLevel: String, Codable, CaseIterable {
    case sedentary
    case light
    case moderate
    case active
    case veryActive = "very_active"
    case extraActive = "extra_active"

    var displayName: String {
        switch self {
        case .sedentary: return "Sedentary"
        case .light: return "Light"
        case .moderate: return "Moderate"
        case .active: return "Active"
        case .veryActive: return "Very Active"
        case .extraActive: return "Extra Active"
        }
    }

    var description: String {
        switch self {
        case .sedentary: return "little or no exercise"
        case .light: return "exercise 1-3 times/week"
        case .moderate: return "exercise 4-5 times/week"
        case .active: return "daily exercise or intense exercise 3-4 times/week"
        case .veryActive: return "intense exercise 6-7 times/week"
        case .extraActive: return "very intense exercise daily, or physical job"
        }
    }
}

struct DBProfile: Codable {
    let id: UUID
    var email: String?
    var phone: String?
    var displayName: String?
    var gender: Gender?
    var activityLevel: ActivityLevel?
    var age: Int?
    var weightLbs: Int?
    var goalWeightLbs: Int?
    var weeklyWeightChangeRate: Double?
    var heightFeet: Int?
    var heightInches: Int?
    var unitsPreference: UnitsPreference?
    var healthKitEnabled: Bool?
    let createdAt: Date?
    var updatedAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case email
        case phone
        case displayName = "display_name"
        case gender
        case activityLevel = "activity_level"
        case age
        case weightLbs = "weight_lbs"
        case goalWeightLbs = "goal_weight_lbs"
        case weeklyWeightChangeRate = "weekly_weight_change_rate"
        case heightFeet = "height_feet"
        case heightInches = "height_inches"
        case unitsPreference = "units_preference"
        case healthKitEnabled = "healthkit_enabled"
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
        DatabaseDateCoding.date(from: date) ?? Date()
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

        self.date = DatabaseDateCoding.string(from: date)
    }
}

// For updating existing meals. Keep this intentionally limited to mutable columns.
struct DBMealUpdate: Codable {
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
    let id: UUID
    let mealId: UUID
    var role: String
    var content: String

    enum CodingKeys: String, CodingKey {
        case id
        case mealId = "meal_id"
        case role
        case content
    }
}

// MARK: - Weight Entry

struct DBWeightEntry: Codable, Identifiable {
    let id: UUID
    let userId: UUID
    var weightLbs: Int
    var date: String  // DATE type returns "YYYY-MM-DD"
    let createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case userId = "user_id"
        case weightLbs = "weight_lbs"
        case date
        case createdAt = "created_at"
    }

    var dateAsDate: Date {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: date) ?? Date()
    }
}

struct DBWeightEntryInsert: Codable {
    let userId: UUID
    var weightLbs: Int
    var date: String

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case weightLbs = "weight_lbs"
        case date
    }

    init(userId: UUID, weightLbs: Int, date: Date) {
        self.userId = userId
        self.weightLbs = weightLbs
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        self.date = formatter.string(from: date)
    }
}
