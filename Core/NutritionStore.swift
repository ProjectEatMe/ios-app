import Combine
import Foundation
import UIKit

struct NutritionTotals: Sendable {
    var calories: Int
    var proteinGrams: Double
    var carbGrams: Double
    var fatGrams: Double
    var fiberGrams: Double

    init(calories: Int, proteinGrams: Double, carbGrams: Double, fatGrams: Double, fiberGrams: Double = 0) {
        self.calories = calories
        self.proteinGrams = proteinGrams
        self.carbGrams = carbGrams
        self.fatGrams = fatGrams
        self.fiberGrams = fiberGrams
    }

    static let zero = NutritionTotals(calories: 0, proteinGrams: 0, carbGrams: 0, fatGrams: 0, fiberGrams: 0)

    mutating func add(_ other: NutritionTotals) {
        calories += other.calories
        proteinGrams += other.proteinGrams
        carbGrams += other.carbGrams
        fatGrams += other.fatGrams
        fiberGrams += other.fiberGrams
    }

    static func +(lhs: NutritionTotals, rhs: NutritionTotals) -> NutritionTotals {
        NutritionTotals(
            calories: lhs.calories + rhs.calories,
            proteinGrams: lhs.proteinGrams + rhs.proteinGrams,
            carbGrams: lhs.carbGrams + rhs.carbGrams,
            fatGrams: lhs.fatGrams + rhs.fatGrams,
            fiberGrams: lhs.fiberGrams + rhs.fiberGrams
        )
    }
}

struct NutritionGoals: Codable, Equatable, Sendable {
    var calories: Int
    var proteinGrams: Double
    var carbGrams: Double
    var fatGrams: Double
    var fiberGrams: Double

    static let `default` = NutritionGoals(
        calories: 1700,
        proteinGrams: 86,
        carbGrams: 125,
        fatGrams: 85
    )

    init(
        calories: Int,
        proteinGrams: Double,
        carbGrams: Double,
        fatGrams: Double,
        fiberGrams: Double? = nil
    ) {
        self.calories = calories
        self.proteinGrams = proteinGrams
        self.carbGrams = carbGrams
        self.fatGrams = fatGrams
        self.fiberGrams = fiberGrams ?? Double(NutritionCalculator.recommendedFiberGrams(forCalories: calories))
    }

    enum CodingKeys: String, CodingKey {
        case calories
        case proteinGrams
        case carbGrams
        case fatGrams
        case fiberGrams
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        calories = try container.decode(Int.self, forKey: .calories)
        proteinGrams = try container.decode(Double.self, forKey: .proteinGrams)
        carbGrams = try container.decode(Double.self, forKey: .carbGrams)
        fatGrams = try container.decode(Double.self, forKey: .fatGrams)
        fiberGrams = try container.decodeIfPresent(Double.self, forKey: .fiberGrams)
            ?? Double(NutritionCalculator.recommendedFiberGrams(forCalories: calories))
    }
}

enum MealStatus: Sendable {
    case ready
    case analyzing
    case failed(String)
}

enum MealImageSource {
    case data(Data)
    case url(String)
    case none
}

enum MealCategory: String, CaseIterable, Sendable {
    case breakfast, lunch, dinner, unknown

    static func from(localHour: Int?) -> MealCategory {
        guard let hour = localHour else { return .unknown }
        switch hour {
        case 0...2:   return .dinner
        case 3...11:  return .breakfast
        case 12...15: return .lunch
        case 16...23: return .dinner
        default:      return .unknown
        }
    }

    var displayName: String {
        switch self {
        case .breakfast: return "Breakfast"
        case .lunch:     return "Lunch"
        case .dinner:    return "Dinner"
        case .unknown:   return "Other"
        }
    }

    var iconName: String {
        switch self {
        case .breakfast: return "sunrise.fill"
        case .lunch:     return "sun.max.fill"
        case .dinner:    return "moon.stars.fill"
        case .unknown:   return "fork.knife"
        }
    }
}

struct ChatMessage: Identifiable, Codable, Sendable {
    let id: UUID
    let role: ChatRole
    let content: String
    let timestamp: Date

    init(id: UUID = UUID(), role: ChatRole, content: String, timestamp: Date = Date()) {
        self.id = id
        self.role = role
        self.content = content
        self.timestamp = timestamp
    }

    enum ChatRole: String, Codable, Sendable {
        case user
        case assistant
    }
}

struct Meal: Identifiable, Sendable {
    let id: UUID
    var title: String
    var summary: String
    var totals: NutritionTotals
    var detectedItems: [String]
    let createdAt: Date
    var status: MealStatus
    var thumbnailData: Data?
    var thumbnailUrl: String?
    var isPersisted: Bool
    var chatHistory: [ChatMessage]
    var localLoggedHour: Int?

    var category: MealCategory {
        MealCategory.from(localHour: localLoggedHour)
    }

    init(
        id: UUID = UUID(),
        title: String,
        summary: String,
        totals: NutritionTotals,
        detectedItems: [String],
        createdAt: Date,
        status: MealStatus = .ready,
        thumbnailData: Data? = nil,
        thumbnailUrl: String? = nil,
        isPersisted: Bool = false,
        chatHistory: [ChatMessage] = [],
        localLoggedHour: Int? = nil
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.totals = totals
        self.detectedItems = detectedItems
        self.createdAt = createdAt
        self.status = status
        self.thumbnailData = thumbnailData
        self.thumbnailUrl = thumbnailUrl
        self.isPersisted = isPersisted
        self.chatHistory = chatHistory
        self.localLoggedHour = localLoggedHour
    }

    var imageSource: MealImageSource {
        if let data = thumbnailData {
            return .data(data)
        } else if let url = thumbnailUrl {
            return .url(url)
        }
        return .none
    }

    var isAnalyzing: Bool {
        if case .analyzing = status { return true }
        return false
    }

    var isFailed: Bool {
        if case .failed = status { return true }
        return false
    }

    var errorMessage: String? {
        if case .failed(let message) = status { return message }
        return nil
    }
}

struct WeightEntry: Identifiable, Sendable {
    let id: UUID
    let weightLbs: Int
    let date: Date
    var isPersisted: Bool

    init(id: UUID = UUID(), weightLbs: Int, date: Date, isPersisted: Bool = false) {
        self.id = id
        self.weightLbs = weightLbs
        self.date = date
        self.isPersisted = isPersisted
    }

    init(from dbEntry: DBWeightEntry) {
        self.id = dbEntry.id
        self.weightLbs = dbEntry.weightLbs
        self.date = dbEntry.dateAsDate
        self.isPersisted = true
    }
}

@MainActor
final class NutritionStore: ObservableObject {
    private static let goalsStorageKey = "nutritionStore.goals"

    @Published private(set) var totals: NutritionTotals
    @Published var meals: [Meal]
    @Published private(set) var goals: NutritionGoals

    // Cached profile data
    @Published private(set) var displayName: String = ""
    @Published private(set) var memberSince: String = ""
    @Published private(set) var age: Int = 0
    @Published private(set) var weightLbs: Int = 0
    @Published private(set) var goalWeightLbs: Int = 0
    @Published private(set) var heightFeet: Int = 5
    @Published private(set) var heightInches: Int = 0
    @Published private(set) var gender: String = ""
    @Published private(set) var activityLevel: String = ""
    @Published private(set) var weeklyWeightChangeRate: Double = 1.0
    @Published private(set) var isProfileLoaded: Bool = false

    // Weight tracking
    @Published private(set) var weightEntries: [WeightEntry] = []
    @Published private(set) var todayWeightEntry: WeightEntry?

    // Goal contradiction warning (shown when calorie goal conflicts with weight goal)
    @Published var goalContradictionMessage: String?

    // HealthKit integration
    @Published private(set) var healthKitEnabled: Bool = false
    @Published private(set) var todayActivityAdjustment: Int = 0

    init(
        totals: NutritionTotals = .zero,
        meals: [Meal] = [],
        goals: NutritionGoals? = nil
    ) {
        self.totals = totals
        self.meals = meals
        self.goals = goals ?? Self.loadGoals()
    }

    // MARK: - Preload All Data

    /// Loads all user data (meals, profile, goals, weight) in parallel for instant UI
    func loadAllData(userId: UUID) async {
        async let mealsTask: () = loadTodaysMeals(userId: userId)
        async let profileTask: () = loadProfile(userId: userId)
        async let goalsTask: () = loadGoalsFromDB(userId: userId)
        async let weightTask: () = loadWeightEntries(userId: userId)

        _ = await (mealsTask, profileTask, goalsTask, weightTask)
    }

    // MARK: - Profile Loading

    func loadProfile(userId: UUID) async {
        do {
            if let profile = try await DatabaseService.shared.fetchProfile(userId: userId) {
                displayName = profile.displayName ?? ""
                age = profile.age ?? 0
                weightLbs = profile.weightLbs ?? 0
                goalWeightLbs = profile.goalWeightLbs ?? weightLbs
                heightFeet = profile.heightFeet ?? 5
                heightInches = profile.heightInches ?? 0
                gender = profile.gender?.rawValue ?? ""
                activityLevel = profile.activityLevel?.displayName ?? ""
                weeklyWeightChangeRate = profile.weeklyWeightChangeRate ?? 1.0
                healthKitEnabled = profile.healthKitEnabled ?? false

                if let createdAt = profile.createdAt {
                    let formatter = DateFormatter()
                    formatter.dateFormat = "yyyy"
                    memberSince = "Member since \(formatter.string(from: createdAt))"
                }

                isProfileLoaded = true

                // Update activity adjustment if HealthKit is enabled
                if healthKitEnabled {
                    await updateActivityAdjustment()
                }
            }
        } catch {
            print("Failed to load profile: \(error)")
        }
    }

    func updateProfile(age: Int, weightLbs: Int, heightFeet: Int, heightInches: Int) {
        self.age = age
        self.weightLbs = weightLbs
        self.heightFeet = heightFeet
        self.heightInches = heightInches
    }

    // MARK: - Coach Profile Updates

    func updateWeight(_ weight: Int) {
        self.weightLbs = weight
    }

    func updateGoalWeight(_ goalWeight: Int) {
        self.goalWeightLbs = goalWeight
    }

    func updateActivityLevel(_ level: String) {
        self.activityLevel = level
    }

    func updateWeeklyWeightChangeRate(_ rate: Double) {
        self.weeklyWeightChangeRate = rate
    }

    // MARK: - HealthKit Integration

    /// Computed property for remaining calories with activity adjustment
    var adjustedRemainingCalories: Int {
        let baseRemaining = goals.calories - totals.calories
        return baseRemaining + todayActivityAdjustment
    }

    /// Updates the activity adjustment based on HealthKit data
    func updateActivityAdjustment() async {
        guard healthKitEnabled else {
            todayActivityAdjustment = 0
            return
        }

        // Fetch latest HealthKit data
        await HealthKitService.shared.fetchTodayData()

        // Get current activity level enum
        guard let activityLevelEnum = ActivityLevel.allCases.first(where: { $0.displayName == activityLevel }),
              let genderEnum = Gender(rawValue: gender),
              age > 0,
              weightLbs > 0,
              (heightFeet > 0 || heightInches > 0) else {
            todayActivityAdjustment = 0
            return
        }

        // Calculate BMR for activity adjustment
        let bmr = NutritionCalculator.calculateBMRPublic(
            gender: genderEnum,
            age: age,
            weightLbs: weightLbs,
            heightFeet: heightFeet,
            heightInches: heightInches
        )

        // Calculate adjustment based on actual vs expected activity
        todayActivityAdjustment = HealthKitService.shared.calculateActivityAdjustment(
            activityLevel: activityLevelEnum,
            bmr: bmr
        )
    }

    /// Enables or disables HealthKit integration
    func setHealthKitEnabled(_ enabled: Bool) {
        healthKitEnabled = enabled

        if enabled {
            Task {
                await updateActivityAdjustment()
            }
        } else {
            todayActivityAdjustment = 0
        }
    }

    // MARK: - Weight Entries

    func loadWeightEntries(userId: UUID) async {
        do {
            // Load last 30 days of weight entries for graphs
            let calendar = Calendar.current
            let endDate = Date()
            guard let startDate = calendar.date(byAdding: .day, value: -30, to: endDate) else { return }

            let dbEntries = try await DatabaseService.shared.fetchWeightEntries(
                userId: userId,
                startDate: startDate,
                endDate: endDate
            )

            weightEntries = dbEntries.map { WeightEntry(from: $0) }

            todayWeightEntry = weightEntries.first { calendar.isDateInToday($0.date) }
        } catch {
            print("Failed to load weight entries: \(error)")
        }
    }

    func logWeight(_ weight: Int, date: Date = Date(), userId: UUID?) async {
        let calendar = Calendar.current

        // Create local entry immediately
        let entryId = UUID()
        let entry = WeightEntry(id: entryId, weightLbs: weight, date: date, isPersisted: false)

        // Update local state
        if calendar.isDateInToday(date) {
            todayWeightEntry = entry
            // Also update the profile weight
            self.weightLbs = weight
        }

        // Update or insert in local array
        if let existingIndex = weightEntries.firstIndex(where: { calendar.isDate($0.date, inSameDayAs: date) }) {
            weightEntries[existingIndex] = entry
        } else {
            weightEntries.insert(entry, at: 0)
            weightEntries.sort { $0.date > $1.date }
        }

        // Persist to database
        let resolvedUserId: UUID?
        if let userId {
            resolvedUserId = userId
        } else {
            resolvedUserId = await DatabaseService.shared.currentSessionUserId()
        }
        guard let resolvedUserId else {
            print(
                """
                [WeightPersistence] Skipped save
                weight: \(weight)
                date: \(DatabaseDateCoding.string(from: date))
                reason: missing authenticated user id
                """
            )
            return
        }

        do {
            let dbEntry = DBWeightEntryInsert(userId: resolvedUserId, weightLbs: weight, date: date)
            let savedEntry = try await persistWeightEntryWithRetry(dbEntry)

            // Update local entry with persisted data
            let persistedEntry = WeightEntry(from: savedEntry)
            if let index = weightEntries.firstIndex(where: { $0.id == entryId }) {
                weightEntries[index] = persistedEntry
            }
            if calendar.isDateInToday(date) {
                todayWeightEntry = persistedEntry
            }

            print(
                """
                [WeightPersistence] Saved weight entry
                id: \(savedEntry.id)
                userId: \(resolvedUserId)
                weight: \(weight)
                date: \(savedEntry.date)
                """
            )
        } catch {
            print(
                """
                [WeightPersistence] Failed to save weight entry
                weight: \(weight)
                userId: \(resolvedUserId)
                date: \(DatabaseDateCoding.string(from: date))
                error: \(error)
                """
            )
            AnalyticsService.trackError(category: .database, error: error, context: [
                "operation": "upsert_weight_entry",
                "date": DatabaseDateCoding.string(from: date)
            ])
        }

        // Also update profile weight in database if logging today. This should still run
        // if the history table is unavailable, so the user's current weight is not lost.
        if calendar.isDateInToday(date) {
            await saveCurrentWeightToProfile(weight, userId: resolvedUserId)
        }
    }

    private func persistWeightEntryWithRetry(_ entry: DBWeightEntryInsert) async throws -> DBWeightEntry {
        let maxAttempts = 3

        for attempt in 1...maxAttempts {
            do {
                return try await DatabaseService.shared.upsertWeightEntry(entry)
            } catch {
                guard attempt < maxAttempts, isTransientPersistenceError(error) else {
                    throw error
                }

                print(
                    """
                    [WeightPersistence] Retry scheduled
                    attempt: \(attempt + 1)
                    previousError: \(error.localizedDescription)
                    """
                )
                try await Task.sleep(nanoseconds: UInt64(attempt) * 1_500_000_000)
            }
        }

        throw CancellationError()
    }

    private func saveCurrentWeightToProfile(_ weight: Int, userId: UUID) async {
        let profile = DBProfile(
            id: userId,
            email: nil, phone: nil, displayName: nil, gender: nil, activityLevel: nil,
            age: nil, weightLbs: weight, goalWeightLbs: nil, weeklyWeightChangeRate: nil,
            heightFeet: nil, heightInches: nil, unitsPreference: nil,
            createdAt: nil, updatedAt: Date()
        )

        do {
            try await DatabaseService.shared.updateProfile(profile)
        } catch {
            print(
                """
                [WeightPersistence] Failed to update profile weight
                userId: \(userId)
                weight: \(weight)
                error: \(error)
                """
            )
            AnalyticsService.trackError(category: .database, error: error, context: [
                "operation": "update_profile_weight"
            ])
        }
    }

    func weightEntry(for date: Date) -> WeightEntry? {
        weightEntries.first { Calendar.current.isDate($0.date, inSameDayAs: date) }
    }

    // MARK: - Goals Recalculation

    /// Recalculates nutrition goals based on current profile data.
    /// Returns true if recalculation was successful, false if required data is missing.
    func recalculateGoals() -> Bool {
        // Validate required data
        guard let genderEnum = Gender(rawValue: gender),
              age > 0,
              weightLbs > 0,
              heightFeet > 0 || heightInches > 0,
              let activityLevelEnum = ActivityLevel.allCases.first(where: { $0.displayName == activityLevel })
        else {
            return false
        }

        // Build user profile for calculator
        let profile = NutritionCalculator.UserProfile(
            gender: genderEnum,
            age: age,
            weightLbs: weightLbs,
            heightFeet: heightFeet,
            heightInches: heightInches,
            activityLevel: activityLevelEnum,
            goalWeightLbs: goalWeightLbs,
            weeklyWeightChangeRate: goalWeightLbs != weightLbs ? weeklyWeightChangeRate : nil
        )

        // Calculate new goals
        let calculated = NutritionCalculator.calculate(for: profile)

        // Update goals
        let newGoals = NutritionGoals(
            calories: calculated.calories,
            proteinGrams: Double(calculated.proteinGrams),
            carbGrams: Double(calculated.carbGrams),
            fatGrams: Double(calculated.fatGrams),
            fiberGrams: Double(calculated.fiberGrams)
        )
        updateGoals(newGoals)

        return true
    }

    // MARK: - Goals Loading

    private func loadGoalsFromDB(userId: UUID) async {
        do {
            if let dbGoals = try await DatabaseService.shared.fetchGoals(userId: userId) {
                let goals = NutritionGoals(
                    calories: dbGoals.calories,
                    proteinGrams: dbGoals.proteinGrams,
                    carbGrams: dbGoals.carbGrams,
                    fatGrams: dbGoals.fatGrams,
                    fiberGrams: dbGoals.fiberGrams
                )
                updateGoals(goals)
            }
        } catch {
            print("Failed to load goals: \(error)")
        }
    }

    // MARK: - Loading from Database

    func loadTodaysMeals(userId: UUID) async {
        do {
            let dbMeals = try await DatabaseService.shared.fetchTodaysMeals(userId: userId)
            print(
                """
                [MealPersistence] Loaded today's meals
                userId: \(userId)
                date: \(DatabaseDateCoding.string(from: Date()))
                count: \(dbMeals.count)
                """
            )

            var loadedMeals: [Meal] = []
            for dbMeal in dbMeals {
                let dbChats = try await DatabaseService.shared.fetchMealChats(mealId: dbMeal.id)
                let chatHistory = dbChats.map { ChatMessage(from: $0) }
                let meal = Meal(from: dbMeal, chatHistory: chatHistory)
                loadedMeals.append(meal)
            }

            meals = Self.mergedTodaysMeals(existingMeals: meals, loadedMeals: loadedMeals)
            recalculateTotals()
        } catch {
            print("Failed to load today's meals: \(error)")
        }
    }

    static func mergedTodaysMeals(existingMeals: [Meal], loadedMeals: [Meal]) -> [Meal] {
        var loadedByID: [UUID: Meal] = [:]
        for loadedMeal in loadedMeals where loadedByID[loadedMeal.id] == nil {
            loadedByID[loadedMeal.id] = loadedMeal
        }

        var seenIDs = Set<UUID>()
        var mergedMeals: [Meal] = []

        for localMeal in existingMeals where !localMeal.isPersisted {
            guard seenIDs.insert(localMeal.id).inserted else {
                continue
            }

            if let loadedMeal = loadedByID[localMeal.id] {
                mergedMeals.append(localMeal.mergedWithPersistedMeal(loadedMeal))
            } else {
                mergedMeals.append(localMeal)
            }
        }

        for loadedMeal in loadedMeals {
            guard seenIDs.insert(loadedMeal.id).inserted else {
                continue
            }

            mergedMeals.append(loadedMeal)
        }

        return mergedMeals
    }

    /// Adds a placeholder meal that shows as "analyzing" while the upload happens in background
    func addPendingMeal(thumbnail: UIImage?, date: Date = Date()) -> UUID {
        let mealID = UUID()
        let thumbnailData = thumbnail?.jpegData(compressionQuality: 0.5)
        let normalizedDate = Calendar.current.startOfDay(for: date)

        let meal = Meal(
            id: mealID,
            title: "Analyzing...",
            summary: "",
            totals: .zero,
            detectedItems: [],
            createdAt: normalizedDate,
            status: .analyzing,
            thumbnailData: thumbnailData
        )

        meals.insert(meal, at: 0)
        return mealID
    }

    /// Updates a pending meal with the analysis results and persists to database
    func completePendingMeal(id: UUID, analysis: MealAnalysis, createdAt: Date, initialChatHistory: [ChatMessage] = [], userId: UUID?) {
        guard let index = meals.firstIndex(where: { $0.id == id }) else {
            return
        }

        let pendingMeal = meals[index]
        let localHour = Calendar.current.component(.hour, from: createdAt)
        let meal = Meal(
            id: pendingMeal.id,
            title: resolvedTitle(from: analysis),
            summary: analysis.summary,
            totals: NutritionTotals(
                calories: analysis.totals.calories,
                proteinGrams: analysis.totals.proteinGrams,
                carbGrams: analysis.totals.carbGrams,
                fatGrams: analysis.totals.fatGrams,
                fiberGrams: analysis.totals.fiberGrams
            ),
            detectedItems: analysis.items.map(\.name),
            createdAt: Calendar.current.startOfDay(for: createdAt),
            status: .ready,
            thumbnailData: pendingMeal.thumbnailData,
            thumbnailUrl: pendingMeal.thumbnailUrl,
            isPersisted: pendingMeal.isPersisted,
            chatHistory: initialChatHistory,
            localLoggedHour: localHour
        )

        meals[index] = meal
        recalculateTotals()

        // Persist to database if we have a userId
        if let userId = userId {
            let mealToSave = meal
            Task {
                await persistMeal(mealToSave, userId: userId, initialChatHistory: initialChatHistory)
            }
        } else {
            print(
                """
                [MealPersistence] Skipped save
                id: \(meal.id)
                title: \(meal.title)
                reason: missing authenticated user id
                """
            )
        }
    }

    private func persistMeal(_ meal: Meal, userId: UUID, initialChatHistory: [ChatMessage]) async {
        do {
            try await persistMealWithRetry(meal, userId: userId, initialChatHistory: initialChatHistory)
        } catch {
            print(
                """
                [MealPersistence] Failed to save meal
                id: \(meal.id)
                title: \(meal.title)
                error: \(error)
                """
            )
        }
    }

    private func persistMealWithRetry(_ meal: Meal, userId: UUID, initialChatHistory: [ChatMessage]) async throws {
        let maxAttempts = 3

        for attempt in 1...maxAttempts {
            do {
                try await persistMealOnce(meal, userId: userId, initialChatHistory: initialChatHistory, attempt: attempt)
                return
            } catch {
                guard attempt < maxAttempts, isTransientPersistenceError(error) else {
                    throw error
                }

                print(
                    """
                    [MealPersistence] Retry scheduled
                    id: \(meal.id)
                    attempt: \(attempt + 1)
                    previousError: \(error.localizedDescription)
                    """
                )
                try await Task.sleep(nanoseconds: UInt64(attempt) * 1_500_000_000)
            }
        }
    }

    private func persistMealOnce(_ meal: Meal, userId: UUID, initialChatHistory: [ChatMessage], attempt: Int) async throws {
        // Upload thumbnail if available
        var thumbnailUrl: String? = nil
        if let thumbnailData = meal.thumbnailData {
            thumbnailUrl = try await DatabaseService.shared.uploadMealThumbnail(
                mealId: meal.id,
                userId: userId,
                date: meal.createdAt,
                imageData: thumbnailData
            )
        }

        // Create DB insert model
        let dbMealInsert = DBMealInsert(
            userId: userId,
            title: meal.title,
            summary: meal.summary,
            calories: meal.totals.calories,
            proteinGrams: meal.totals.proteinGrams,
            carbGrams: meal.totals.carbGrams,
            fatGrams: meal.totals.fatGrams,
            fiberGrams: meal.totals.fiberGrams,
            detectedItems: meal.detectedItems,
            thumbnailUrl: thumbnailUrl,
            date: meal.createdAt,
            localLoggedHour: meal.localLoggedHour
        )

        // Insert meal with specific ID to preserve local ID
        _ = try await DatabaseService.shared.insertMealWithId(id: meal.id, meal: dbMealInsert)

        // Insert chat history
        if !initialChatHistory.isEmpty {
            let chatInserts = initialChatHistory.map { $0.toDBMealChatInsert(mealId: meal.id) }
            _ = try await DatabaseService.shared.upsertMealChats(chatInserts)
        }

        print(
            """
            [MealPersistence] Saved meal
            id: \(meal.id)
            attempt: \(attempt)
            userId: \(userId)
            title: \(meal.title)
            date: \(meal.createdAt)
            totals: kcal=\(meal.totals.calories), protein=\(meal.totals.proteinGrams), carbs=\(meal.totals.carbGrams), fat=\(meal.totals.fatGrams), fiber=\(meal.totals.fiberGrams)
            detectedItems: \(meal.detectedItems.joined(separator: ", "))
            thumbnailUploaded: \(thumbnailUrl != nil)
            chatMessages: \(initialChatHistory.count)
            """
        )

        // Mark as persisted and update thumbnail URL
        if let index = meals.firstIndex(where: { $0.id == meal.id }) {
            meals[index].isPersisted = true
            meals[index].thumbnailUrl = thumbnailUrl
        }
    }

    private func isTransientPersistenceError(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            return transientURLErrorCodes.contains(nsError.code)
        }

        if let underlyingError = nsError.userInfo[NSUnderlyingErrorKey] as? NSError,
           underlyingError.domain == NSURLErrorDomain
        {
            return transientURLErrorCodes.contains(underlyingError.code)
        }

        return false
    }

    private var transientURLErrorCodes: Set<Int> {
        [
            NSURLErrorTimedOut,
            NSURLErrorCannotFindHost,
            NSURLErrorCannotConnectToHost,
            NSURLErrorNetworkConnectionLost,
            NSURLErrorDNSLookupFailed,
            NSURLErrorNotConnectedToInternet,
            NSURLErrorInternationalRoamingOff,
            NSURLErrorCallIsActive,
            NSURLErrorDataNotAllowed
        ]
    }

    /// Marks a pending meal as failed
    func failPendingMeal(id: UUID, error: String) {
        guard let index = meals.firstIndex(where: { $0.id == id }) else {
            return
        }

        var meal = meals[index]
        meal.title = "Upload Failed"
        meal.status = .failed(error)
        meals[index] = meal
    }

    func addMeal(from analysis: MealAnalysis, createdAt: Date) {
        let localHour = Calendar.current.component(.hour, from: createdAt)
        let meal = Meal(
            title: resolvedTitle(from: analysis),
            summary: analysis.summary,
            totals: NutritionTotals(
                calories: analysis.totals.calories,
                proteinGrams: analysis.totals.proteinGrams,
                carbGrams: analysis.totals.carbGrams,
                fatGrams: analysis.totals.fatGrams,
                fiberGrams: analysis.totals.fiberGrams
            ),
            detectedItems: analysis.items.map(\.name),
            createdAt: Calendar.current.startOfDay(for: createdAt),
            localLoggedHour: localHour
        )

        meals.insert(meal, at: 0)
        recalculateTotals()
    }

    func updateMeal(_ updatedMeal: Meal, userId: UUID? = nil) {
        let mealToSync: Meal

        if let index = meals.firstIndex(where: { $0.id == updatedMeal.id }) {
            let mergedMeal = updatedMeal.mergedWithExistingMetadata(from: meals[index])
            meals[index] = mergedMeal
            mealToSync = mergedMeal
            recalculateTotals()
        } else {
            mealToSync = updatedMeal
        }

        // Sync to database if persisted. This also covers persisted meals edited from historical day detail views.
        guard mealToSync.isPersisted, let userId = userId else {
            return
        }

        Task {
            await syncMealToDatabase(mealToSync, userId: userId)
        }
    }

    private func syncMealToDatabase(_ meal: Meal, userId: UUID) async {
        do {
            let dbMealUpdate = meal.toDBMealUpdate()
            try await DatabaseService.shared.updateMeal(id: meal.id, update: dbMealUpdate)

            // Sync chat history: delete existing and re-insert
            try await DatabaseService.shared.deleteMealChats(mealId: meal.id)
            if !meal.chatHistory.isEmpty {
                let chatInserts = meal.chatHistory.map { $0.toDBMealChatInsert(mealId: meal.id) }
                _ = try await DatabaseService.shared.insertMealChats(chatInserts)
            }
        } catch {
            print("Failed to sync meal to database: \(error)")
        }
    }

    func deleteMeal(id: Meal.ID, userId: UUID? = nil) {
        // Check if meal is persisted before removing
        let mealToDelete = meals.first { $0.id == id }
        let wasPersisted = mealToDelete?.isPersisted ?? false
        let mealDate = mealToDelete?.createdAt

        meals.removeAll { $0.id == id }
        recalculateTotals()

        // Delete from database if it was persisted
        if wasPersisted, let userId = userId, let date = mealDate {
            Task {
                await deleteMealFromDatabase(id: id, userId: userId, date: date)
            }
        }
    }

    private func deleteMealFromDatabase(id: UUID, userId: UUID, date: Date) async {
        // 1. Delete thumbnail from storage bucket
        do {
            try await DatabaseService.shared.deleteMealThumbnail(mealId: id, userId: userId, date: date)
        } catch {
            // Thumbnail may not exist, that's ok
            print("Note: Could not delete thumbnail (may not exist): \(error)")
        }

        // 2. Delete all chat history for this meal
        do {
            try await DatabaseService.shared.deleteMealChats(mealId: id)
        } catch {
            print("Note: Could not delete meal chats (may not exist): \(error)")
        }

        // 3. Delete the meal record
        do {
            try await DatabaseService.shared.deleteMeal(id: id)
        } catch {
            print("Failed to delete meal from database: \(error)")
        }
    }

    func updateGoals(_ updatedGoals: NutritionGoals) {
        goals = updatedGoals
        persistGoals()
    }

    // MARK: - Interdependent Goal Updates

    /// Updates calories, recalculates macros, and updates weekly rate to match.
    /// Returns true if successful, false if there's a contradiction with weight goal or unhealthy value.
    @discardableResult
    func updateCaloriesWithRecalculation(_ newCalories: Int) -> Bool {
        // Clear any previous contradiction message
        goalContradictionMessage = nil

        // Check minimum calorie floor based on BMR (accounts for gender, age, weight, height)
        if let genderEnum = Gender(rawValue: gender), age > 0, weightLbs > 0, (heightFeet > 0 || heightInches > 0) {
            let minimumCalories = NutritionCalculator.minimumSafeCalories(
                gender: genderEnum,
                age: age,
                weightLbs: weightLbs,
                heightFeet: heightFeet,
                heightInches: heightInches
            )
            if newCalories < minimumCalories {
                goalContradictionMessage = "A calorie goal below \(minimumCalories) is not safe for your body. This is your BMR - the minimum energy your body needs to function at rest."
                return false
            }
        } else if let genderEnum = Gender(rawValue: gender) {
            // Fallback to gender-based minimum if we don't have full profile
            let minimumCalories = NutritionCalculator.minimumCaloriesFloor(for: genderEnum)
            if newCalories < minimumCalories {
                goalContradictionMessage = "A calorie goal below \(minimumCalories) is not recommended. This could be harmful to your health."
                return false
            }
        } else {
            // Default minimum if gender unknown
            if newCalories < 1200 {
                goalContradictionMessage = "A calorie goal below 1200 is not recommended. This could be harmful to your health."
                return false
            }
        }

        // Calculate TDEE to determine implied weekly rate
        guard let genderEnum = Gender(rawValue: gender),
              let activityLevelEnum = ActivityLevel.allCases.first(where: { $0.displayName == activityLevel }),
              weightLbs > 0
        else {
            // Can't calculate TDEE, just update calories and macros
            let goalType: NutritionCalculator.GoalType = goalWeightLbs < weightLbs ? .lose : (goalWeightLbs > weightLbs ? .gain : .maintain)
            let macros = NutritionCalculator.recalculateMacrosForCalories(
                newCalories: newCalories,
                weightLbs: max(weightLbs, 100),
                goalType: goalType
            )
            updateGoals(NutritionGoals(
                calories: newCalories,
                proteinGrams: Double(macros.protein),
                carbGrams: Double(macros.carbs),
                fatGrams: Double(macros.fat),
                fiberGrams: Double(NutritionCalculator.recommendedFiberGrams(forCalories: newCalories))
            ))
            return true
        }

        let tdee = NutritionCalculator.calculateTDEE(
            gender: genderEnum,
            age: age,
            weightLbs: weightLbs,
            heightFeet: heightFeet,
            heightInches: heightInches,
            activityLevel: activityLevelEnum
        )

        // Check if the new calories contradict the weight goal
        let result = NutritionCalculator.calculateImpliedWeeklyRate(
            targetCalories: newCalories,
            tdee: tdee,
            currentWeight: weightLbs,
            goalWeight: goalWeightLbs
        )

        if result.isContradictory {
            goalContradictionMessage = result.message
            return false
        }

        // Update weekly rate to match the new calories
        weeklyWeightChangeRate = result.impliedWeeklyRate

        // Determine goal type and recalculate macros
        let goalType: NutritionCalculator.GoalType
        if goalWeightLbs < weightLbs {
            goalType = .lose
        } else if goalWeightLbs > weightLbs {
            goalType = .gain
        } else {
            goalType = .maintain
        }

        let macros = NutritionCalculator.recalculateMacrosForCalories(
            newCalories: newCalories,
            weightLbs: weightLbs,
            goalType: goalType
        )

        updateGoals(NutritionGoals(
            calories: newCalories,
            proteinGrams: Double(macros.protein),
            carbGrams: Double(macros.carbs),
            fatGrams: Double(macros.fat),
            fiberGrams: Double(NutritionCalculator.recommendedFiberGrams(forCalories: newCalories))
        ))

        return true
    }

    /// Updates protein and redistributes carbs/fat to maintain the same total calories
    func updateProteinWithRedistribution(_ newProtein: Int) {
        let redistribution = NutritionCalculator.redistributeForProteinChange(
            newProtein: newProtein,
            currentCalories: goals.calories,
            currentCarbs: Int(goals.carbGrams),
            currentFat: Int(goals.fatGrams)
        )

        updateGoals(NutritionGoals(
            calories: goals.calories,
            proteinGrams: Double(newProtein),
            carbGrams: Double(redistribution.carbs),
            fatGrams: Double(redistribution.fat),
            fiberGrams: goals.fiberGrams
        ))
    }

    /// Updates carbs and adjusts fat to maintain the same total calories (protein stays fixed)
    func updateCarbsWithRedistribution(_ newCarbs: Int) {
        let newFat = NutritionCalculator.redistributeForCarbsChange(
            newCarbs: newCarbs,
            currentCalories: goals.calories,
            currentProtein: Int(goals.proteinGrams)
        )

        updateGoals(NutritionGoals(
            calories: goals.calories,
            proteinGrams: goals.proteinGrams,
            carbGrams: Double(newCarbs),
            fatGrams: Double(newFat),
            fiberGrams: goals.fiberGrams
        ))
    }

    /// Updates fat and adjusts carbs to maintain the same total calories (protein stays fixed)
    func updateFatWithRedistribution(_ newFat: Int) {
        let newCarbs = NutritionCalculator.redistributeForFatChange(
            newFat: newFat,
            currentCalories: goals.calories,
            currentProtein: Int(goals.proteinGrams)
        )

        updateGoals(NutritionGoals(
            calories: goals.calories,
            proteinGrams: goals.proteinGrams,
            carbGrams: Double(newCarbs),
            fatGrams: Double(newFat),
            fiberGrams: goals.fiberGrams
        ))
    }

    func updateFiberGoal(_ newFiber: Int) {
        updateGoals(NutritionGoals(
            calories: goals.calories,
            proteinGrams: goals.proteinGrams,
            carbGrams: goals.carbGrams,
            fatGrams: goals.fatGrams,
            fiberGrams: Double(max(newFiber, 0))
        ))
    }

    private func resolvedTitle(from analysis: MealAnalysis) -> String {
        let trimmedMealTitle = analysis.mealTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmedMealTitle.isEmpty == false {
            return trimmedMealTitle
        }

        let itemNames = analysis.items.map(\.name).filter { $0.isEmpty == false }
        if itemNames.isEmpty == false {
            return itemNames.joined(separator: ", ")
        }

        let trimmedSummary = analysis.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedSummary.isEmpty == false {
            return trimmedSummary
        }

        return "Meal"
    }

    func recalculateTotals() {
        totals = meals.filter {
            !$0.isAnalyzing && !$0.isFailed && Calendar.current.isDateInToday($0.createdAt)
        }.reduce(.zero) { partialResult, meal in
            partialResult + meal.totals
        }
    }

    private func persistGoals() {
        guard let encodedGoals = try? JSONEncoder().encode(goals) else {
            return
        }

        UserDefaults.standard.set(encodedGoals, forKey: Self.goalsStorageKey)
    }

    private static func loadGoals() -> NutritionGoals {
        guard let storedGoals = UserDefaults.standard.data(forKey: goalsStorageKey),
              let decodedGoals = try? JSONDecoder().decode(NutritionGoals.self, from: storedGoals) else {
            return .default
        }

        return decodedGoals
    }
}

// MARK: - Model Converters

extension Meal {
    init(from dbMeal: DBMeal, chatHistory: [ChatMessage] = []) {
        self.init(
            id: dbMeal.id,
            title: dbMeal.title,
            summary: dbMeal.summary ?? "",
            totals: NutritionTotals(
                calories: dbMeal.calories,
                proteinGrams: dbMeal.proteinGrams,
                carbGrams: dbMeal.carbGrams,
                fatGrams: dbMeal.fatGrams,
                fiberGrams: dbMeal.fiberGrams
            ),
            detectedItems: dbMeal.detectedItems,
            createdAt: dbMeal.dateAsDate,
            status: .ready,
            thumbnailData: nil,
            thumbnailUrl: dbMeal.thumbnailUrl,
            isPersisted: true,
            chatHistory: chatHistory,
            localLoggedHour: dbMeal.localLoggedHour
        )
    }

    func editedCopy(title: String, totals: NutritionTotals, chatHistory: [ChatMessage]) -> Meal {
        var editedMeal = self
        editedMeal.title = title
        editedMeal.totals = totals
        editedMeal.chatHistory = chatHistory
        return editedMeal
    }

    func mergedWithExistingMetadata(from existingMeal: Meal) -> Meal {
        var mergedMeal = self
        mergedMeal.status = existingMeal.status
        mergedMeal.thumbnailData = existingMeal.thumbnailData
        mergedMeal.thumbnailUrl = existingMeal.thumbnailUrl
        mergedMeal.isPersisted = existingMeal.isPersisted
        return mergedMeal
    }

    func mergedWithPersistedMeal(_ persistedMeal: Meal) -> Meal {
        var mergedMeal = persistedMeal
        mergedMeal.isPersisted = true

        if mergedMeal.thumbnailData == nil {
            mergedMeal.thumbnailData = thumbnailData
        }

        if mergedMeal.thumbnailUrl == nil {
            mergedMeal.thumbnailUrl = thumbnailUrl
        }

        if mergedMeal.chatHistory.isEmpty {
            mergedMeal.chatHistory = chatHistory
        }

        return mergedMeal
    }

    func toDBMealInsert(userId: UUID) -> DBMealInsert {
        DBMealInsert(
            userId: userId,
            title: title,
            summary: summary,
            calories: totals.calories,
            proteinGrams: totals.proteinGrams,
            carbGrams: totals.carbGrams,
            fatGrams: totals.fatGrams,
            fiberGrams: totals.fiberGrams,
            detectedItems: detectedItems,
            thumbnailUrl: thumbnailUrl,
            date: createdAt,
            localLoggedHour: localLoggedHour
        )
    }

    func toDBMeal(userId: UUID) -> DBMeal {
        return DBMeal(
            id: id,
            userId: userId,
            title: title,
            summary: summary,
            calories: totals.calories,
            proteinGrams: totals.proteinGrams,
            carbGrams: totals.carbGrams,
            fatGrams: totals.fatGrams,
            fiberGrams: totals.fiberGrams,
            detectedItems: detectedItems,
            thumbnailUrl: thumbnailUrl,
            date: DatabaseDateCoding.string(from: createdAt),
            createdAt: createdAt,
            updatedAt: nil  // Server will set this via trigger
        )
    }

    func toDBMealUpdate() -> DBMealUpdate {
        DBMealUpdate(
            title: title,
            summary: summary,
            calories: totals.calories,
            proteinGrams: totals.proteinGrams,
            carbGrams: totals.carbGrams,
            fatGrams: totals.fatGrams,
            fiberGrams: totals.fiberGrams,
            detectedItems: detectedItems,
            thumbnailUrl: thumbnailUrl,
            date: DatabaseDateCoding.string(from: createdAt)
        )
    }
}

extension ChatMessage {
    init(from dbChat: DBMealChat) {
        self.init(
            id: dbChat.id,
            role: ChatRole(rawValue: dbChat.role) ?? .assistant,
            content: dbChat.content,
            timestamp: dbChat.createdAt ?? Date()
        )
    }

    func toDBMealChatInsert(mealId: UUID) -> DBMealChatInsert {
        DBMealChatInsert(
            id: id,
            mealId: mealId,
            role: role.rawValue,
            content: content
        )
    }
}

extension Array where Element == Meal {
    func groupedByCategory() -> [(category: MealCategory, meals: [Meal])] {
        let grouped = Dictionary(grouping: self) { $0.category }
        return MealCategory.allCases.compactMap { category in
            guard let meals = grouped[category], !meals.isEmpty else { return nil }
            return (category: category, meals: meals)
        }
    }
}

extension NutritionStore {
    static var preview: NutritionStore {
        NutritionStore(
            totals: NutritionTotals(calories: 1543, proteinGrams: 86, carbGrams: 81, fatGrams: 62, fiberGrams: 18),
            meals: [
                Meal(
                    title: "Eggs & Toast",
                    summary: "Eggs with toast",
                    totals: NutritionTotals(calories: 404, proteinGrams: 24, carbGrams: 28, fatGrams: 18, fiberGrams: 4),
                    detectedItems: ["Eggs", "Toast"],
                    createdAt: .now
                ),
                Meal(
                    title: "Spicy Tuna Roll",
                    summary: "Spicy tuna roll",
                    totals: NutritionTotals(calories: 932, proteinGrams: 42, carbGrams: 89, fatGrams: 40, fiberGrams: 6),
                    detectedItems: ["Spicy Tuna Roll"],
                    createdAt: .now
                ),
                Meal(
                    title: "Pineapple Slices",
                    summary: "Pineapple slices",
                    totals: NutritionTotals(calories: 232, proteinGrams: 20, carbGrams: 18, fatGrams: 4, fiberGrams: 8),
                    detectedItems: ["Pineapple"],
                    createdAt: .now
                )
            ],
            goals: .default
        )
    }
}
