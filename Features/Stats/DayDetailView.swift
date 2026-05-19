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

    private let accentColor = HomeDashboardStyle.Palette.mint
    private let overColor = HomeDashboardStyle.Palette.excess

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

    private var displayedMealCount: Int {
        hasLoadedMeals ? readyMeals.count : dayStats.mealCount
    }

    private func topContentPadding(for proxy: GeometryProxy) -> CGFloat {
        max(proxy.safeAreaInsets.top, Self.windowTopSafeArea) + 16
    }

    @MainActor
    private static var windowTopSafeArea: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .safeAreaInsets.top ?? 0
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    headerSection
                    calorieCard
                    macroRow
                    mealsSection
                }
                .padding(.horizontal, 20)
                .padding(.top, topContentPadding(for: proxy))
                .padding(.bottom, 40)
            }
            .id(dayStats.id)
            .ignoresSafeArea(edges: .top)
        }
        .homeDashboardScreenBackground()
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

    // MARK: - Header

    private var headerSection: some View {
        let isToday = Calendar.current.isDateInToday(dayStats.date)

        return HStack(spacing: 12) {
            backButton

            Text(dayStats.longDate)
                .font(.system(size: 32, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.66)

            Spacer()

            Text(isToday ? "Today" : dayStats.shortDate)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(HomeDashboardStyle.Palette.chrome(for: colorScheme))
                )
                .overlay(
                    Capsule()
                        .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
                )
        }
    }

    private var backButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
        .accessibilityLabel("Back")
    }

    // MARK: - Calorie Card

    private var isCaloriesOver: Bool {
        displayedTotals.calories > nutritionStore.goals.calories
    }

    private var caloriesOverAmount: Int {
        max(0, displayedTotals.calories - nutritionStore.goals.calories)
    }

    private var calorieProgress: CGFloat {
        guard nutritionStore.goals.calories > 0 else { return 0 }
        return CGFloat(min(max(Double(displayedTotals.calories) / Double(nutritionStore.goals.calories), 0), 1))
    }

    private var calorieArcGradient: LinearGradient {
        LinearGradient(
            colors: [HomeDashboardStyle.Palette.orange, HomeDashboardStyle.Palette.mint],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private var calorieExcessCapProgress: CGFloat {
        guard nutritionStore.goals.calories > 0, caloriesOverAmount > 0 else { return 0 }
        let excessRatio = CGFloat(caloriesOverAmount) / CGFloat(nutritionStore.goals.calories)
        return min(max(excessRatio, 0.04), 0.22)
    }

    private var calorieCard: some View {
        VStack(spacing: 0) {
            ZStack {
                ArcShape()
                    .stroke(
                        HomeDashboardStyle.Palette.chartTrack(for: colorScheme),
                        style: StrokeStyle(lineWidth: 14, lineCap: .round)
                    )

                ArcShape(progress: calorieProgress)
                    .stroke(
                        calorieArcGradient,
                        style: StrokeStyle(lineWidth: 14, lineCap: .round)
                    )

                if isCaloriesOver {
                    ArcShape(startProgress: 1.0 - calorieExcessCapProgress, progress: 1.0)
                        .stroke(
                            overColor,
                            style: StrokeStyle(lineWidth: 14, lineCap: .round)
                        )
                }

                VStack(spacing: 2) {
                    Text("\(displayedTotals.calories)")
                        .font(.system(size: 56, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)

                    if isCaloriesOver {
                        Text("+\(caloriesOverAmount) over")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(overColor)
                    } else {
                        Text("of \(nutritionStore.goals.calories) kcal")
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
                .offset(y: 50)
            }
            .frame(height: 200)
            .padding(.top, 20)
            .padding(.bottom, 8)
        }
        .padding(20)
        .background(cardBackground)
    }

    // MARK: - Macro Row

    private var macroRow: some View {
        HStack(spacing: 12) {
            ForEach(macroSummaries) { macro in
                macroCard(macro)
            }
        }
    }

    private func macroCard(_ macro: MacroSummaryData) -> some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(HomeDashboardStyle.Palette.chartTrack(for: colorScheme), lineWidth: 6)

                Circle()
                    .trim(from: 0, to: macro.progress)
                    .stroke(
                        macro.color,
                        style: StrokeStyle(lineWidth: 6, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                Text("\(macro.value)")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
            }
            .frame(width: 56, height: 56)

            VStack(spacing: 2) {
                Text(macro.name)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)

                if macro.isOver {
                    Text("+\(macro.overAmount)g")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(overColor)
                } else {
                    Text("\(macro.goal)g")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(cardBackground)
    }

    private var macroSummaries: [MacroSummaryData] {
        [
            MacroSummaryData(
                name: "Protein",
                value: Int(displayedTotals.proteinGrams.rounded()),
                goal: Int(nutritionStore.goals.proteinGrams.rounded()),
                progress: progress(current: displayedTotals.proteinGrams, goal: nutritionStore.goals.proteinGrams),
                color: HomeDashboardStyle.Palette.protein
            ),
            MacroSummaryData(
                name: "Carbs",
                value: Int(displayedTotals.carbGrams.rounded()),
                goal: Int(nutritionStore.goals.carbGrams.rounded()),
                progress: progress(current: displayedTotals.carbGrams, goal: nutritionStore.goals.carbGrams),
                color: HomeDashboardStyle.Palette.carbs
            ),
            MacroSummaryData(
                name: "Fat",
                value: Int(displayedTotals.fatGrams.rounded()),
                goal: Int(nutritionStore.goals.fatGrams.rounded()),
                progress: progress(current: displayedTotals.fatGrams, goal: nutritionStore.goals.fatGrams),
                color: HomeDashboardStyle.Palette.fat
            ),
            MacroSummaryData(
                name: "Fiber",
                value: Int(displayedTotals.fiberGrams.rounded()),
                goal: Int(nutritionStore.goals.fiberGrams.rounded()),
                progress: progress(current: displayedTotals.fiberGrams, goal: nutritionStore.goals.fiberGrams),
                color: HomeDashboardStyle.Palette.fiber
            )
        ]
    }

    private func progress(current: Double, goal: Double) -> CGFloat {
        guard goal > 0 else { return 0 }
        return CGFloat(min(max(current / goal, 0), 1))
    }

    // MARK: - Meals Section

    private var mealsSection: some View {
        let mealsToDisplay = displayedMeals

        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Meals")
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundStyle(.white)

                Spacer()

                Text("\(displayedMealCount)")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(HomeDashboardStyle.Palette.chrome(for: colorScheme))
                    )
                    .overlay(
                        Capsule()
                            .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
                    )
            }

            if isLoading && mealsToDisplay.isEmpty {
                loadingCard
            } else if mealsToDisplay.isEmpty {
                emptyMealsCard
            } else {
                VStack(spacing: 10) {
                    // Show analyzing/failed meals first (ungrouped)
                    ForEach(mealsToDisplay.filter { $0.isAnalyzing || $0.isFailed }) { meal in
                        mealCard(meal)
                    }

                    // Group ready meals by category
                    let readyMealsList = mealsToDisplay.filter { !$0.isAnalyzing && !$0.isFailed }
                    let groupedMeals = readyMealsList.groupedByCategory()

                    if groupedMeals.isEmpty {
                        // No ready meals, nothing more to show
                    } else if groupedMeals.count == 1 && groupedMeals.first?.category == .unknown {
                        // All meals are unknown category - show flat list without headers
                        ForEach(readyMealsList) { meal in
                            mealCard(meal)
                        }
                    } else {
                        // Show grouped sections with headers
                        ForEach(groupedMeals, id: \.category) { group in
                            mealCategorySection(category: group.category, meals: group.meals)
                        }
                    }
                }
            }

            // Weight logged card for this day
            if let weightEntry = nutritionStore.weightEntry(for: dayStats.date) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Weight")
                        .font(.system(size: 16, weight: .black, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                        .padding(.top, 6)

                    WeightLoggedCard(
                        weightEntry: weightEntry,
                        goalWeight: nutritionStore.goalWeightLbs > 0 ? nutritionStore.goalWeightLbs : nil
                    )
                }
            }
        }
    }

    private func mealCategorySection(category: MealCategory, meals: [Meal]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(category.displayName)
                .font(.system(size: 16, weight: .black, design: .rounded))
                .foregroundStyle(.white.opacity(0.72))
                .padding(.top, 6)

            ForEach(meals) { meal in
                mealCard(meal)
            }
        }
    }

    private var loadingCard: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text("Loading meals...")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .background(cardBackground)
    }

    private var emptyMealsCard: some View {
        Button {
            onLogMealForDate(dayStats.date)
        } label: {
            VStack(spacing: 12) {
                Image(systemName: "fork.knife")
                    .font(.system(size: 32, weight: .medium))
                    .foregroundStyle(.tertiary)

                Text("No meals logged")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)

                Text("Log a meal for \(dayStats.shortDate)")
                    .font(.system(size: 14, weight: .black, design: .rounded))
                    .foregroundStyle(accentColor)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40)
            .background(cardBackground)
        }
        .buttonStyle(.plain)
    }

    private func mealCard(_ meal: Meal) -> some View {
        Button {
            selectedMeal = meal
        } label: {
            HStack(spacing: 14) {
                mealThumbnail(for: meal, size: 44)

                VStack(alignment: .leading, spacing: 4) {
                    Text(meal.title)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    if !meal.detectedItems.isEmpty {
                        Text(meal.detectedItems.joined(separator: " · "))
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(meal.totals.calories)")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)

                    Text("kcal")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(16)
            .background(cardBackground)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Meal Thumbnail

    @ViewBuilder
    private func mealThumbnail(for meal: Meal, size: CGFloat) -> some View {
        switch meal.imageSource {
        case .data(let data):
            if let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else {
                placeholderThumbnail(size: size)
            }
        case .url(let urlString):
            AsyncImage(url: URL(string: urlString)) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(width: size, height: size)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                case .failure:
                    placeholderThumbnail(size: size)
                case .empty:
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(HomeDashboardStyle.Palette.recessed(for: colorScheme))
                        .frame(width: size, height: size)
                        .overlay(ProgressView().scaleEffect(0.8))
                @unknown default:
                    placeholderThumbnail(size: size)
                }
            }
        case .none:
            placeholderThumbnail(size: size)
        }
    }

    private func placeholderThumbnail(size: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(HomeDashboardStyle.Palette.recessed(for: colorScheme))
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: "photo")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.tertiary)
            )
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

    // MARK: - Helpers

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.card, style: .continuous)
            .fill(HomeDashboardStyle.Palette.raisedPanel(for: colorScheme))
            .shadow(color: HomeDashboardStyle.Shadow.panel(for: colorScheme), radius: 18, x: 0, y: 10)
            .overlay(
                RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.card, style: .continuous)
                    .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
            )
    }
}

// MARK: - Macro Summary Data

private struct MacroSummaryData: Identifiable {
    let id = UUID()
    let name: String
    let value: Int
    let goal: Int
    let progress: CGFloat
    let color: Color

    var isOver: Bool {
        value > goal
    }

    var overAmount: Int {
        max(0, value - goal)
    }
}

// MARK: - Arc Shape

private struct ArcShape: Shape {
    var startProgress: CGFloat = 0
    var progress: CGFloat = 1

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.maxY - 10)
        let radius = min(rect.width / 2, rect.height) - 20
        let clampedStart = min(max(startProgress, 0), 1)
        let clampedEnd = min(max(progress, clampedStart), 1)
        let startAngle = Angle.degrees(180 + (180 * Double(clampedStart)))
        let endAngle = Angle.degrees(180 + (180 * Double(clampedEnd)))

        var path = Path()
        path.addArc(
            center: center,
            radius: radius,
            startAngle: startAngle,
            endAngle: endAngle,
            clockwise: false
        )
        return path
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
