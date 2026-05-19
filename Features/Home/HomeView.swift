import SwiftUI
import PostHog

struct HomeView: View {
    let mealEditor: any AIMealEditing
    var onLogFirstMealTapped: (() -> Void)?

    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedMeal: Meal?
    @State private var isEditingTodayWeight = false

    private var todaysMeals: [Meal] {
        nutritionStore.meals.filter { Calendar.current.isDateInToday($0.createdAt) }
    }

    var body: some View {
        DayNutritionContentView(
            date: Date(),
            totals: nutritionStore.totals,
            goals: nutritionStore.goals,
            meals: todaysMeals,
            weightEntry: nutritionStore.todayWeightEntry,
            goalWeight: nutritionStore.goalWeightLbs > 0 ? nutritionStore.goalWeightLbs : nil,
            showBackButton: false,
            onMealTapped: { meal in
                PostHogSDK.shared.capture("meal_card_tapped", properties: [
                    "meal_calories": meal.totals.calories
                ])
                selectedMeal = meal
            },
            onMealDeleted: { meal in
                PostHogSDK.shared.capture("meal_deleted")
                nutritionStore.deleteMeal(id: meal.id, userId: authManager.currentUserId)
            },
            onLogFirstMealTapped: onLogFirstMealTapped,
            onEditWeight: {
                isEditingTodayWeight = true
            },
            healthKitEnabled: nutritionStore.healthKitEnabled,
            activityAdjustment: nutritionStore.todayActivityAdjustment
        )
        .background(homeDashboardBackground)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $selectedMeal) { meal in
            MealEditorView(meal: meal, onSave: { updatedMeal in
                nutritionStore.updateMeal(updatedMeal, userId: authManager.currentUserId)
            }, mealEditor: mealEditor)
        }
        .sheet(isPresented: $isEditingTodayWeight) {
            WeightEntryView(initialWeightEntry: nutritionStore.todayWeightEntry) {
                // onDismiss callback - nothing extra needed
            }
            .environmentObject(nutritionStore)
            .environmentObject(authManager)
        }
    }

    private var homeDashboardBackground: some View {
        HomeDashboardStyle.Palette.screenGradient(for: colorScheme)
            .ignoresSafeArea()
    }
}

// MARK: - Preview

struct HomeView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            HomeView(mealEditor: SupabaseMealService())
        }
        .environmentObject(NutritionStore.preview)
        .environmentObject(AuthManager.shared)
    }
}
