import Combine
import Foundation
import UIKit

struct NutritionTotals: Sendable {
    var calories: Int
    var proteinGrams: Double
    var carbGrams: Double
    var fatGrams: Double

    static let zero = NutritionTotals(calories: 0, proteinGrams: 0, carbGrams: 0, fatGrams: 0)

    mutating func add(_ other: NutritionTotals) {
        calories += other.calories
        proteinGrams += other.proteinGrams
        carbGrams += other.carbGrams
        fatGrams += other.fatGrams
    }

    static func +(lhs: NutritionTotals, rhs: NutritionTotals) -> NutritionTotals {
        NutritionTotals(
            calories: lhs.calories + rhs.calories,
            proteinGrams: lhs.proteinGrams + rhs.proteinGrams,
            carbGrams: lhs.carbGrams + rhs.carbGrams,
            fatGrams: lhs.fatGrams + rhs.fatGrams
        )
    }
}

struct NutritionGoals: Sendable {
    let calories: Int
    let proteinGrams: Double
    let carbGrams: Double
    let fatGrams: Double

    static let `default` = NutritionGoals(
        calories: 1700,
        proteinGrams: 86,
        carbGrams: 125,
        fatGrams: 85
    )
}

enum MealStatus: Sendable {
    case ready
    case analyzing
    case failed(String)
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

    init(
        id: UUID = UUID(),
        title: String,
        summary: String,
        totals: NutritionTotals,
        detectedItems: [String],
        createdAt: Date,
        status: MealStatus = .ready,
        thumbnailData: Data? = nil
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.totals = totals
        self.detectedItems = detectedItems
        self.createdAt = createdAt
        self.status = status
        self.thumbnailData = thumbnailData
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

@MainActor
final class NutritionStore: ObservableObject {
    @Published private(set) var totals: NutritionTotals
    @Published private(set) var meals: [Meal]

    let goals: NutritionGoals

    init(
        totals: NutritionTotals = .zero,
        meals: [Meal] = [],
        goals: NutritionGoals = .default
    ) {
        self.totals = totals
        self.meals = meals
        self.goals = goals
    }

    /// Adds a placeholder meal that shows as "analyzing" while the upload happens in background
    func addPendingMeal(thumbnail: UIImage?) -> UUID {
        let mealID = UUID()
        let thumbnailData = thumbnail?.jpegData(compressionQuality: 0.5)

        let meal = Meal(
            id: mealID,
            title: "Analyzing...",
            summary: "",
            totals: .zero,
            detectedItems: [],
            createdAt: Date(),
            status: .analyzing,
            thumbnailData: thumbnailData
        )

        meals.insert(meal, at: 0)
        return mealID
    }

    /// Updates a pending meal with the analysis results
    func completePendingMeal(id: UUID, analysis: MealAnalysis, createdAt: Date) {
        guard let index = meals.firstIndex(where: { $0.id == id }) else {
            return
        }

        var meal = meals[index]
        meal.title = resolvedTitle(from: analysis)
        meal.summary = analysis.summary
        meal.totals = NutritionTotals(
            calories: analysis.totals.calories,
            proteinGrams: analysis.totals.proteinGrams,
            carbGrams: analysis.totals.carbGrams,
            fatGrams: analysis.totals.fatGrams
        )
        meal.detectedItems = analysis.items.map(\.name)
        meal.status = .ready

        meals[index] = meal
        recalculateTotals()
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
        let meal = Meal(
            title: resolvedTitle(from: analysis),
            summary: analysis.summary,
            totals: NutritionTotals(
                calories: analysis.totals.calories,
                proteinGrams: analysis.totals.proteinGrams,
                carbGrams: analysis.totals.carbGrams,
                fatGrams: analysis.totals.fatGrams
            ),
            detectedItems: analysis.items.map(\.name),
            createdAt: createdAt
        )

        meals.insert(meal, at: 0)
        recalculateTotals()
    }

    func updateMeal(_ updatedMeal: Meal) {
        guard let index = meals.firstIndex(where: { $0.id == updatedMeal.id }) else {
            return
        }

        meals[index] = updatedMeal
        recalculateTotals()
    }

    func deleteMeal(id: Meal.ID) {
        meals.removeAll { $0.id == id }
        recalculateTotals()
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

    private func recalculateTotals() {
        totals = meals.filter { !$0.isAnalyzing && !$0.isFailed }.reduce(.zero) { partialResult, meal in
            partialResult + meal.totals
        }
    }
}

extension NutritionStore {
    static var preview: NutritionStore {
        NutritionStore(
            totals: NutritionTotals(calories: 1543, proteinGrams: 86, carbGrams: 81, fatGrams: 62),
            meals: [
                Meal(
                    title: "Eggs & Toast",
                    summary: "Eggs with toast",
                    totals: NutritionTotals(calories: 404, proteinGrams: 24, carbGrams: 28, fatGrams: 18),
                    detectedItems: ["Eggs", "Toast"],
                    createdAt: .now
                ),
                Meal(
                    title: "Spicy Tuna Roll",
                    summary: "Spicy tuna roll",
                    totals: NutritionTotals(calories: 932, proteinGrams: 42, carbGrams: 89, fatGrams: 40),
                    detectedItems: ["Spicy Tuna Roll"],
                    createdAt: .now
                ),
                Meal(
                    title: "Pineapple Slices",
                    summary: "Pineapple slices",
                    totals: NutritionTotals(calories: 232, proteinGrams: 20, carbGrams: 18, fatGrams: 4),
                    detectedItems: ["Pineapple"],
                    createdAt: .now
                )
            ]
        )
    }
}
