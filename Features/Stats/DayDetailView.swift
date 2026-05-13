import SwiftUI
import PostHog

struct DayDetailView: View {
    let dayStats: DayStats
    let mealEditor: any AIMealEditing

    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager
    @State private var meals: [Meal] = []
    @State private var isLoading = true
    @State private var hasLoadedMeals = false
    @State private var selectedMeal: Meal?

    private let accentColor = Color(red: 0.35, green: 0.78, blue: 0.48)
    private let overColor = Color(red: 0.95, green: 0.45, blue: 0.35)

    private var readyMeals: [Meal] {
        meals.filter { !$0.isAnalyzing && !$0.isFailed }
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

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 24) {
                headerSection
                calorieCard
                macroRow
                mealsSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 40)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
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

        return HStack {
            HStack(spacing: 12) {
                Text(dayStats.weekdayName)
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)

                if isToday {
                    Text("Today")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(accentColor.opacity(0.15))
                        )
                }
            }

            Spacer()

            Text(dayStats.shortDate)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(Color(uiColor: .tertiarySystemGroupedBackground))
                )
        }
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
        if isCaloriesOver {
            return LinearGradient(
                colors: [Color(red: 0.95, green: 0.45, blue: 0.35), Color(red: 0.85, green: 0.30, blue: 0.25)],
                startPoint: .leading,
                endPoint: .trailing
            )
        } else {
            return LinearGradient(
                colors: [Color(red: 0.35, green: 0.78, blue: 0.48), Color(red: 0.28, green: 0.65, blue: 0.40)],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
    }

    private var calorieCard: some View {
        VStack(spacing: 0) {
            ZStack {
                ArcShape()
                    .stroke(
                        Color(uiColor: .systemGray5),
                        style: StrokeStyle(lineWidth: 14, lineCap: .round)
                    )

                ArcShape(progress: calorieProgress)
                    .stroke(
                        calorieArcGradient,
                        style: StrokeStyle(lineWidth: 14, lineCap: .round)
                    )

                if isCaloriesOver {
                    ArcShape(progress: 1.0)
                        .stroke(
                            Color(red: 0.95, green: 0.45, blue: 0.35).opacity(0.3),
                            style: StrokeStyle(lineWidth: 20, lineCap: .round)
                        )
                        .blur(radius: 4)
                }

                VStack(spacing: 2) {
                    Text("\(displayedTotals.calories)")
                        .font(.system(size: 56, weight: .bold, design: .rounded))
                        .foregroundStyle(isCaloriesOver ? overColor : .primary)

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
                    .stroke(Color(uiColor: .systemGray5), lineWidth: 6)

                if macro.isOver {
                    Circle()
                        .stroke(overColor.opacity(0.3), lineWidth: 10)
                        .blur(radius: 3)
                }

                Circle()
                    .trim(from: 0, to: macro.progress)
                    .stroke(
                        macro.isOver ? overColor : macro.color,
                        style: StrokeStyle(lineWidth: 6, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                Text("\(macro.value)")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(macro.isOver ? overColor : .primary)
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
                color: Color(red: 0.95, green: 0.62, blue: 0.22)
            ),
            MacroSummaryData(
                name: "Carbs",
                value: Int(displayedTotals.carbGrams.rounded()),
                goal: Int(nutritionStore.goals.carbGrams.rounded()),
                progress: progress(current: displayedTotals.carbGrams, goal: nutritionStore.goals.carbGrams),
                color: Color(red: 0.35, green: 0.55, blue: 0.95)
            ),
            MacroSummaryData(
                name: "Fat",
                value: Int(displayedTotals.fatGrams.rounded()),
                goal: Int(nutritionStore.goals.fatGrams.rounded()),
                progress: progress(current: displayedTotals.fatGrams, goal: nutritionStore.goals.fatGrams),
                color: Color(red: 0.85, green: 0.35, blue: 0.45)
            )
        ]
    }

    private func progress(current: Double, goal: Double) -> CGFloat {
        guard goal > 0 else { return 0 }
        return CGFloat(min(max(current / goal, 0), 1))
    }

    // MARK: - Meals Section

    private var mealsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Meals")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)

                Spacer()

                Text("\(displayedMealCount)")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(Color(uiColor: .tertiarySystemGroupedBackground))
                    )
            }

            if isLoading {
                loadingCard
            } else if meals.isEmpty {
                emptyMealsCard
            } else {
                VStack(spacing: 10) {
                    ForEach(meals) { meal in
                        mealCard(meal)
                    }
                }
            }

            // Weight logged card for this day
            if let weightEntry = nutritionStore.weightEntry(for: dayStats.date) {
                WeightLoggedCard(
                    weightEntry: weightEntry,
                    goalWeight: nutritionStore.goalWeightLbs > 0 ? nutritionStore.goalWeightLbs : nil
                )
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
        VStack(spacing: 12) {
            Image(systemName: "fork.knife")
                .font(.system(size: 32, weight: .medium))
                .foregroundStyle(.tertiary)

            Text("No meals logged")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)

            Text("No meals were recorded on this day")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .background(cardBackground)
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
                        .fill(Color(uiColor: .tertiarySystemGroupedBackground))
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
            .fill(Color(uiColor: .tertiarySystemGroupedBackground))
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
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color(uiColor: .secondarySystemGroupedBackground))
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
    var progress: CGFloat = 1

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.maxY - 10)
        let radius = min(rect.width / 2, rect.height) - 20
        let startAngle = Angle.degrees(180)
        let endAngle = Angle.degrees(180 + (180 * Double(progress)))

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
                    totals: NutritionTotals(calories: 1543, proteinGrams: 86, carbGrams: 81, fatGrams: 62),
                    mealCount: 3
                ),
                mealEditor: SupabaseMealService()
            )
        }
        .environmentObject(NutritionStore.preview)
        .environmentObject(AuthManager.shared)
    }
}
