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
    var fiberGrams: Double
    var updatedAt: Date?

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case calories
        case proteinGrams = "protein_grams"
        case carbGrams = "carb_grams"
        case fatGrams = "fat_grams"
        case fiberGrams = "fiber_grams"
        case updatedAt = "updated_at"
    }

    init(
        userId: UUID,
        calories: Int,
        proteinGrams: Double,
        carbGrams: Double,
        fatGrams: Double,
        fiberGrams: Double? = nil,
        updatedAt: Date?
    ) {
        self.userId = userId
        self.calories = calories
        self.proteinGrams = proteinGrams
        self.carbGrams = carbGrams
        self.fatGrams = fatGrams
        self.fiberGrams = fiberGrams ?? Double(NutritionCalculator.recommendedFiberGrams(forCalories: calories))
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        userId = try container.decode(UUID.self, forKey: .userId)
        calories = try container.decode(Int.self, forKey: .calories)
        proteinGrams = try container.decode(Double.self, forKey: .proteinGrams)
        carbGrams = try container.decode(Double.self, forKey: .carbGrams)
        fatGrams = try container.decode(Double.self, forKey: .fatGrams)
        fiberGrams = try container.decodeIfPresent(Double.self, forKey: .fiberGrams)
            ?? Double(NutritionCalculator.recommendedFiberGrams(forCalories: calories))
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt)
    }
}

struct DBNutritionGoalsWithoutFiber: Encodable {
    let userId: UUID
    let calories: Int
    let proteinGrams: Double
    let carbGrams: Double
    let fatGrams: Double
    let updatedAt: Date?

    init(_ goals: DBNutritionGoals) {
        userId = goals.userId
        calories = goals.calories
        proteinGrams = goals.proteinGrams
        carbGrams = goals.carbGrams
        fatGrams = goals.fatGrams
        updatedAt = goals.updatedAt
    }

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
    var fiberGrams: Double
    var detectedItems: [String]
    var thumbnailUrl: String?
    var date: String  // DATE type returns "YYYY-MM-DD"
    var localLoggedHour: Int?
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
        case fiberGrams = "fiber_grams"
        case detectedItems = "detected_items"
        case thumbnailUrl = "thumbnail_url"
        case date
        case localLoggedHour = "local_logged_hour"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    init(
        id: UUID,
        userId: UUID,
        title: String,
        summary: String?,
        calories: Int,
        proteinGrams: Double,
        carbGrams: Double,
        fatGrams: Double,
        fiberGrams: Double = 0,
        detectedItems: [String],
        thumbnailUrl: String?,
        date: String,
        localLoggedHour: Int? = nil,
        createdAt: Date?,
        updatedAt: Date?
    ) {
        self.id = id
        self.userId = userId
        self.title = title
        self.summary = summary
        self.calories = calories
        self.proteinGrams = proteinGrams
        self.carbGrams = carbGrams
        self.fatGrams = fatGrams
        self.fiberGrams = fiberGrams
        self.detectedItems = detectedItems
        self.thumbnailUrl = thumbnailUrl
        self.date = date
        self.localLoggedHour = localLoggedHour
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        userId = try container.decode(UUID.self, forKey: .userId)
        title = try container.decode(String.self, forKey: .title)
        summary = try container.decodeIfPresent(String.self, forKey: .summary)
        calories = try container.decode(Int.self, forKey: .calories)
        proteinGrams = try container.decode(Double.self, forKey: .proteinGrams)
        carbGrams = try container.decode(Double.self, forKey: .carbGrams)
        fatGrams = try container.decode(Double.self, forKey: .fatGrams)
        fiberGrams = try container.decodeIfPresent(Double.self, forKey: .fiberGrams) ?? 0
        detectedItems = try container.decodeIfPresent([String].self, forKey: .detectedItems) ?? []
        thumbnailUrl = try container.decodeIfPresent(String.self, forKey: .thumbnailUrl)
        date = try container.decode(String.self, forKey: .date)
        localLoggedHour = try container.decodeIfPresent(Int.self, forKey: .localLoggedHour)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt)
        updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt)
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
    var fiberGrams: Double
    var detectedItems: [String]
    var thumbnailUrl: String?
    var date: String  // DATE type expects "YYYY-MM-DD"
    var localLoggedHour: Int?

    enum CodingKeys: String, CodingKey {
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
        case localLoggedHour = "local_logged_hour"
    }

    init(userId: UUID, title: String, summary: String?, calories: Int, proteinGrams: Double, carbGrams: Double, fatGrams: Double, fiberGrams: Double = 0, detectedItems: [String], thumbnailUrl: String?, date: Date, localLoggedHour: Int? = nil) {
        self.userId = userId
        self.title = title
        self.summary = summary
        self.calories = calories
        self.proteinGrams = proteinGrams
        self.carbGrams = carbGrams
        self.fatGrams = fatGrams
        self.fiberGrams = fiberGrams
        self.detectedItems = detectedItems
        self.thumbnailUrl = thumbnailUrl
        self.date = DatabaseDateCoding.string(from: date)
        self.localLoggedHour = localLoggedHour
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
    var fiberGrams: Double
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
        case fiberGrams = "fiber_grams"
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
        self.date = DatabaseDateCoding.string(from: date)
    }
}
