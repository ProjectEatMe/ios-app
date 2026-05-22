import SwiftUI
import UIKit
import PostHog

struct DayDetailView: View {
    let dayStats: DayStats
    let mealEditor: any AIMealEditing
    let onLogMealForDate: (Date) -> Void

    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @State private var meals: [Meal] = []
    @State private var isLoading = true
    @State private var hasLoadedMeals = false
    @State private var selectedMeal: Meal?

    private var displayedMeals: [Meal] {
        let calendar = Calendar.current
        let localMealsForDay = nutritionStore.meals.filter {
            calendar.isDate($0.createdAt, inSameDayAs: dayStats.date)
        }

        return DayStats.mergedMealHistory(
            persistedMeals: meals,
            localMeals: localMealsForDay
        )
        .filter { calendar.isDate($0.createdAt, inSameDayAs: dayStats.date) }
    }

    private var readyMeals: [Meal] {
        displayedMeals.filter { !$0.isAnalyzing && !$0.isFailed }
    }

    private var displayedTotals: NutritionTotals {
        guard hasLoadedMeals else {
            return dayStats.totals
        }

        return readyMeals.reduce(NutritionTotals.zero) { $0 + $1.totals }
    }

    var body: some View {
        Group {
            if isLoading && displayedMeals.isEmpty {
                loadingView
            } else {
                DayNutritionContentView(
                    date: dayStats.date,
                    totals: displayedTotals,
                    goals: nutritionStore.goals,
                    meals: displayedMeals,
                    weightEntry: nutritionStore.weightEntry(for: dayStats.date),
                    goalWeight: nutritionStore.goalWeightLbs > 0 ? nutritionStore.goalWeightLbs : nil,
                    showBackButton: true,
                    onBack: { dismiss() },
                    onMealTapped: { meal in
                        selectedMeal = meal
                    },
                    onMealDeleted: { meal in
                        deleteMeal(meal)
                    },
                    onLogFirstMealTapped: { onLogMealForDate(dayStats.date) }
                )
            }
        }
        .background(homeDashboardBackground)
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .task {
            await loadMeals()
        }
        .onAppear {
            let calendar = Calendar.current
            let isToday = calendar.isDateInToday(dayStats.date)
            let daysAgo = calendar.dateComponents([.day], from: dayStats.date, to: Date()).day ?? 0

            PostHogSDK.shared.capture("stats_day_detail_viewed", properties: [
                "is_today": isToday,
                "days_ago": daysAgo,
                "meal_count": dayStats.mealCount
            ])
        }
        .sheet(item: $selectedMeal) { meal in
            MealEditorView(meal: meal, onSave: { updatedMeal in
                // Update local meals array
                if let index = meals.firstIndex(where: { $0.id == updatedMeal.id }) {
                    meals[index] = updatedMeal
                    hasLoadedMeals = true
                }
                nutritionStore.updateMeal(updatedMeal, userId: authManager.currentUserId)
            }, mealEditor: mealEditor)
        }
    }

    private var loadingView: some View {
        VStack {
            ProgressView()
            Text("Loading...")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var homeDashboardBackground: some View {
        HomeDashboardStyle.Palette.screenGradient(for: colorScheme)
            .ignoresSafeArea()
    }

    // MARK: - Actions

    private func deleteMeal(_ meal: Meal) {
        // Remove from local state
        meals.removeAll { $0.id == meal.id }

        // Remove from nutrition store and database
        nutritionStore.deleteMeal(id: meal.id, userId: authManager.currentUserId)

        PostHogSDK.shared.capture("meal_deleted", properties: [
            "meal_id": meal.id.uuidString,
            "source": "stats_day_detail"
        ])
    }

    // MARK: - Data Loading

    private func loadMeals() async {
        guard let userId = authManager.currentUserId else {
            isLoading = false
            return
        }

        do {
            let dbMeals = try await DatabaseService.shared.fetchMeals(userId: userId, date: dayStats.date)

            var loadedMeals: [Meal] = []
            for dbMeal in dbMeals {
                let dbChats = try await DatabaseService.shared.fetchMealChats(mealId: dbMeal.id)
                let chatHistory = dbChats.map { ChatMessage(from: $0) }
                let meal = Meal(from: dbMeal, chatHistory: chatHistory)
                loadedMeals.append(meal)
            }

            meals = loadedMeals
            hasLoadedMeals = true
        } catch {
            print("Failed to load meals: \(error)")
        }

        isLoading = false
    }
}

// MARK: - Preview

struct DayDetailView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            DayDetailView(
                dayStats: DayStats(
                    date: Date(),
                    totals: NutritionTotals(calories: 1543, proteinGrams: 86, carbGrams: 81, fatGrams: 62, fiberGrams: 18),
                    mealCount: 3
                ),
                mealEditor: SupabaseMealService(),
                onLogMealForDate: { _ in }
            )
        }
        .environmentObject(NutritionStore.preview)
        .environmentObject(AuthManager.shared)
    }
}
