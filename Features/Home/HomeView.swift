import SwiftUI
import PostHog

private struct MacroSummary: Identifiable {
    let id = UUID()
    let name: String
    let value: Int?
    let goal: Int?
    let progress: CGFloat
    let color: Color

    var isTracked: Bool {
        value != nil && goal != nil
    }

    var isOver: Bool {
        guard let value, let goal else { return false }
        return value > goal
    }

    var overAmount: Int {
        guard let value, let goal else { return 0 }
        return max(0, value - goal)
    }

    var valueLabel: String {
        guard let value else { return "--" }
        return "\(value)g"
    }
}

@MainActor
private enum HomeMealThumbnailCache {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(for meal: Meal, data: Data) -> UIImage? {
        let key = "\(meal.id.uuidString)-\(data.count)" as NSString
        if let cachedImage = cache.object(forKey: key) {
            return cachedImage
        }

        guard let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}

struct HomeView: View {
    let mealEditor: any AIMealEditing
    var onLogFirstMealTapped: (() -> Void)?

    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedMeal: Meal?
    @State private var isEditingTodayWeight = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                headerSection
                calorieCard
                mealsSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 120)
        }
        .scrollBounceBehavior(.always, axes: .vertical)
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

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(greeting)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))

                Text("Today")
                    .font(.system(size: 42, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer()

            HStack(spacing: 7) {
                Image(systemName: "calendar")
                    .font(.system(size: 12, weight: .heavy))

                Text(formattedDate)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                Capsule(style: .continuous)
                    .fill(.white.opacity(colorScheme == .dark ? 0.18 : 0.22))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(.white.opacity(colorScheme == .dark ? 0.18 : 0.34), lineWidth: 1)
            )
            .padding(.top, 4)
        }
    }

    // MARK: - Calorie Card

    private var isCaloriesOver: Bool {
        nutritionStore.totals.calories > nutritionStore.goals.calories
    }

    private var readyMealsCount: Int {
        todaysMeals.filter { !$0.isAnalyzing && !$0.isFailed }.count
    }

    private var todaysMeals: [Meal] {
        nutritionStore.meals.filter { Calendar.current.isDateInToday($0.createdAt) }
    }

    private var calorieProgressLabel: String {
        "\(Int((calorieProgressRatio * 100).rounded()))%"
    }

    private var calorieProgressFill: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.16, green: 0.34, blue: 1.00),
                Color(red: 0.16, green: 0.76, blue: 1.00),
                Color(red: 0.00, green: 0.92, blue: 0.54),
                Color(red: 1.00, green: 0.72, blue: 0.08)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private var calorieStatusColor: Color {
        if isCaloriesOver {
            return HomeDashboardStyle.Palette.excess
        }
        return HomeDashboardStyle.Palette.mint
    }

    private var calorieProgressBar: some View {
        GeometryReader { geometry in
            let progressWidth = max(24, geometry.size.width * calorieProgress)
            let excessWidth = calorieExcessCapWidth(in: geometry.size.width)

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(HomeDashboardStyle.Palette.recessed(for: colorScheme))

                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(calorieProgressFill)
                    .frame(width: progressWidth)
                    .blur(radius: 7)
                    .opacity(0.72)

                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(calorieProgressFill)
                    .frame(width: progressWidth)
                    .overlay(alignment: .top) {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(.white.opacity(0.24))
                            .frame(height: 5)
                            .padding(.horizontal, 5)
                            .padding(.top, 3)
                    }
                    .shadow(color: calorieStatusColor.opacity(0.48), radius: 13, x: 0, y: 5)

                if isCaloriesOver, excessWidth > 0 {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(HomeDashboardStyle.Palette.excess)
                        .frame(width: excessWidth)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .shadow(color: HomeDashboardStyle.Palette.excess.opacity(0.34), radius: 8, x: 0, y: 3)
                }
            }
        }
        .frame(height: 18)
        .accessibilityLabel("Daily calorie progress")
        .accessibilityValue(calorieProgressLabel)
    }

    private var calorieHeroHeader: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Daily energy")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(.secondary)

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(nutritionStore.totals.calories)")
                        .font(.system(size: 52, weight: .black, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)

                    Text("kcal")
                        .font(.system(size: 16, weight: .black, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(calorieProgressLabel)
                    .font(.system(size: 27, weight: .black, design: .rounded))
                    .foregroundStyle(isCaloriesOver ? .primary : calorieStatusColor)
                    .lineLimit(1)

                Text("of \(nutritionStore.goals.calories)")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.tertiary)

                insightPill
                    .padding(.top, 4)
            }
            .padding(.bottom, 8)
        }
    }

    private var calorieHeroFooter: some View {
        VStack(alignment: .leading, spacing: 12) {
            calorieProgressBar
            macroRail
        }
    }

    private var calorieCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            calorieHeroHeader
            calorieHeroFooter
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .homeDashboardPanel(fill: HomeDashboardStyle.Palette.energyPanel(for: colorScheme))
    }

    private var hasMeals: Bool {
        !todaysMeals.filter { !$0.isAnalyzing && !$0.isFailed }.isEmpty
    }

    private var insightPillContent: some View {
        HStack(spacing: 7) {
            Image(systemName: insightIcon)
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(insightColor)

            Text(insightMessage)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(insightColor)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .padding(.top, 1)
    }

    @ViewBuilder
    private var insightPill: some View {
        if !hasMeals, let onLogFirstMealTapped {
            Button(action: onLogFirstMealTapped) {
                insightPillContent
            }
            .buttonStyle(LogFirstMealButtonStyle())
        } else {
            insightPillContent
        }
    }

    // MARK: - Macro Rail

    private var macroRail: some View {
        HStack(spacing: 7) {
            ForEach(macroSummaries) { macro in
                compactMacroMetric(macro)
            }
        }
    }

    private func compactMacroMetric(_ macro: MacroSummary) -> some View {
        let displayColor = macro.color
        let fillOpacity = colorScheme == .dark ? 0.24 : 0.21

        return VStack(alignment: .leading, spacing: 6) {
            Text(macro.name)
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(displayColor)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(macro.valueLabel)
                    .font(.system(size: 14, weight: .black, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                if macro.isOver {
                    Text("+\(macro.overAmount)")
                        .font(.system(size: 9, weight: .black, design: .rounded))
                        .foregroundStyle(HomeDashboardStyle.Palette.excess)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(.white.opacity(colorScheme == .dark ? 0.15 : 0.22))

                    if macro.isTracked {
                        Capsule(style: .continuous)
                            .fill(displayColor)
                            .frame(width: max(6, geometry.size.width * macro.progress))
                            .shadow(color: displayColor.opacity(0.36), radius: 5, x: 0, y: 2)

                        if macro.isOver {
                            Capsule(style: .continuous)
                                .fill(HomeDashboardStyle.Palette.excess)
                                .frame(width: macroExcessCapWidth(for: macro, in: geometry.size.width))
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                }
            }
            .frame(height: 5)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(displayColor.opacity(fillOpacity))
        )
        .shadow(color: displayColor.opacity(colorScheme == .dark ? 0.16 : 0.12), radius: 10, x: 0, y: 5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(macroAccessibilityLabel(for: macro))
    }

    // MARK: - Meals Section

    private var mealsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Text("Today's logs")
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .foregroundStyle(.white)

                Spacer()

                HomeDashboardStatusPill(
                    text: "\(readyMealsCount)",
                    systemImage: "fork.knife",
                    color: .white
                )
                .accessibilityLabel("\(readyMealsCount) meals")
            }

            LazyVStack(spacing: 10) {
                if todaysMeals.isEmpty {
                    emptyMealsCard
                } else {
                    // Show analyzing/failed meals first (ungrouped)
                    ForEach(todaysMeals.filter { $0.isAnalyzing || $0.isFailed }) { meal in
                        if meal.isAnalyzing {
                            analyzingMealCard(meal)
                        } else if meal.isFailed {
                            failedMealCard(meal)
                        }
                    }

                    // Group ready meals by category
                    let readyMealsList = todaysMeals.filter { !$0.isAnalyzing && !$0.isFailed }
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

                if let todayWeight = nutritionStore.todayWeightEntry {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Weight")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .foregroundStyle(.white.opacity(0.72))
                            .padding(.top, 6)

                        WeightLoggedCard(
                            weightEntry: todayWeight,
                            goalWeight: nutritionStore.goalWeightLbs > 0 ? nutritionStore.goalWeightLbs : nil,
                            onEdit: {
                                isEditingTodayWeight = true
                            }
                        )
                    }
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

    @ViewBuilder
    private var emptyMealsCard: some View {
        if let onLogFirstMealTapped {
            Button(action: onLogFirstMealTapped) {
                emptyMealsCardContent
            }
            .buttonStyle(LogFirstMealButtonStyle())
        } else {
            emptyMealsCardContent
        }
    }

    private var emptyMealsCardContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("No logs yet")
                .font(.system(size: 17, weight: .black, design: .rounded))
                .foregroundStyle(.white)

            Text("Tap + to add one.")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(0.70))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
        .homeDashboardPanel(
            cornerRadius: HomeDashboardStyle.Radius.card,
            fill: HomeDashboardStyle.Palette.chrome(for: colorScheme)
        )
    }

    // MARK: - Meal Thumbnail

    @ViewBuilder
    private func mealThumbnail(for meal: Meal, size: CGFloat = 52) -> some View {
        switch meal.imageSource {
        case .data(let data):
            if let uiImage = HomeMealThumbnailCache.image(for: meal, data: data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.thumbnail, style: .continuous))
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
                        .clipShape(RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.thumbnail, style: .continuous))
                case .failure:
                    placeholderThumbnail(size: size)
                case .empty:
                    RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.thumbnail, style: .continuous)
                        .fill(HomeDashboardStyle.Palette.recessed(for: colorScheme))
                        .frame(width: size, height: size)
                        .overlay(ProgressView().scaleEffect(0.8).tint(HomeDashboardStyle.Palette.primaryDeep))
                @unknown default:
                    placeholderThumbnail(size: size)
                }
            }
        case .none:
            placeholderThumbnail(size: size)
        }
    }

    private func placeholderThumbnail(size: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.thumbnail, style: .continuous)
            .fill(HomeDashboardStyle.Palette.recessed(for: colorScheme))
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: "photo")
                    .font(.system(size: 19, weight: .heavy))
                    .foregroundStyle(.tertiary)
            )
    }

    // MARK: - Analyzing Meal Card

    private func analyzingMealCard(_ meal: Meal) -> some View {
        HStack(spacing: 14) {
            if hasMealImage(meal) {
                mealThumbnail(for: meal)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Analyzing meal...")
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .foregroundStyle(.primary)

                HStack(spacing: 6) {
                    ProgressView()
                        .scaleEffect(0.8)
                        .tint(HomeDashboardStyle.Palette.primaryDeep)

                    Text("AI is identifying your food")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            HomeDashboardStatusPill(
                text: "Pending",
                systemImage: "sparkles",
                color: HomeDashboardStyle.Palette.primaryDeep
            )
        }
        .padding(16)
        .homeDashboardPanel(
            cornerRadius: HomeDashboardStyle.Radius.card,
            fill: HomeDashboardStyle.Palette.tintedPanel(HomeDashboardStyle.Palette.blue, for: colorScheme)
        )
        .overlay(
            RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.card, style: .continuous)
                .stroke(HomeDashboardStyle.Palette.primary.opacity(0.36), lineWidth: 1.5)
        )
    }

    // MARK: - Failed Meal Card

    private func failedMealCard(_ meal: Meal) -> some View {
        HStack(spacing: 14) {
            if hasMealImage(meal) {
                ZStack {
                    mealThumbnail(for: meal)
                        .overlay(
                            RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.thumbnail, style: .continuous)
                                .fill(Color.black.opacity(0.4))
                        )

                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 18, weight: .heavy))
                        .foregroundStyle(HomeDashboardStyle.Palette.red)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Analysis failed")
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .foregroundStyle(.primary)

                if let errorMessage = meal.errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.25)) {
                    nutritionStore.deleteMeal(id: meal.id, userId: authManager.currentUserId)
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundStyle(HomeDashboardStyle.Palette.red)
                    .padding(10)
                    .background(
                        Circle()
                            .fill(HomeDashboardStyle.Palette.red.opacity(0.12))
                    )
            }
        }
        .padding(16)
        .homeDashboardPanel(
            cornerRadius: HomeDashboardStyle.Radius.card,
            fill: HomeDashboardStyle.Palette.tintedPanel(HomeDashboardStyle.Palette.red, for: colorScheme)
        )
        .overlay(
            RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.card, style: .continuous)
                .stroke(HomeDashboardStyle.Palette.red.opacity(0.28), lineWidth: 1.5)
        )
    }

    // MARK: - Regular Meal Card

    private func mealCard(_ meal: Meal) -> some View {
        HStack(spacing: 14) {
            if hasMealImage(meal) {
                mealThumbnail(for: meal, size: 46)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(meal.title)
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if !meal.detectedItems.isEmpty {
                    Text(meal.detectedItems.joined(separator: " · "))
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text("\(meal.totals.calories)")
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundStyle(.primary)

                Text("kcal")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(16)
        .homeDashboardPanel(
            cornerRadius: HomeDashboardStyle.Radius.card,
            fill: HomeDashboardStyle.Palette.raisedPanel(for: colorScheme)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            PostHogSDK.shared.capture("meal_card_tapped", properties: [
                "meal_calories": meal.totals.calories
            ])
            selectedMeal = meal
        }
        .contextMenu {
            Button(role: .destructive) {
                PostHogSDK.shared.capture("meal_deleted")
                nutritionStore.deleteMeal(id: meal.id, userId: authManager.currentUserId)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    // MARK: - Helpers

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<21: return "Good evening"
        default: return "Good night"
        }
    }

    private var formattedDate: String {
        Date().formatted(.dateTime.month(.abbreviated).day())
    }

    private var macroSummaries: [MacroSummary] {
        [
            MacroSummary(
                name: "Protein",
                value: Int(nutritionStore.totals.proteinGrams.rounded()),
                goal: Int(nutritionStore.goals.proteinGrams.rounded()),
                progress: progress(current: nutritionStore.totals.proteinGrams, goal: nutritionStore.goals.proteinGrams),
                color: HomeDashboardStyle.Palette.protein
            ),
            MacroSummary(
                name: "Carbs",
                value: Int(nutritionStore.totals.carbGrams.rounded()),
                goal: Int(nutritionStore.goals.carbGrams.rounded()),
                progress: progress(current: nutritionStore.totals.carbGrams, goal: nutritionStore.goals.carbGrams),
                color: HomeDashboardStyle.Palette.carbs
            ),
            MacroSummary(
                name: "Fat",
                value: Int(nutritionStore.totals.fatGrams.rounded()),
                goal: Int(nutritionStore.goals.fatGrams.rounded()),
                progress: progress(current: nutritionStore.totals.fatGrams, goal: nutritionStore.goals.fatGrams),
                color: HomeDashboardStyle.Palette.fat
            ),
            MacroSummary(
                name: "Fiber",
                value: Int(nutritionStore.totals.fiberGrams.rounded()),
                goal: Int(nutritionStore.goals.fiberGrams.rounded()),
                progress: progress(current: nutritionStore.totals.fiberGrams, goal: nutritionStore.goals.fiberGrams),
                color: HomeDashboardStyle.Palette.fiber
            )
        ]
    }

    private var calorieProgress: CGFloat {
        CGFloat(min(calorieProgressRatio, 1))
    }

    private var calorieProgressRatio: Double {
        let goal = Double(nutritionStore.goals.calories)
        guard goal > 0 else { return 0 }
        return max(Double(nutritionStore.totals.calories) / goal, 0)
    }

    private var insightMessage: String {
        let baseRemaining = nutritionStore.goals.calories - nutritionStore.totals.calories
        let activityAdjustment = nutritionStore.todayActivityAdjustment
        let readyMeals = todaysMeals.filter { !$0.isAnalyzing && !$0.isFailed }

        if readyMeals.isEmpty {
            return "Start scan"
        }

        // Show activity adjustment if HealthKit is enabled and there's an adjustment
        if nutritionStore.healthKitEnabled && activityAdjustment != 0 {
            let adjustedRemaining = baseRemaining + activityAdjustment
            if adjustedRemaining > 0 {
                return "\(adjustedRemaining) kcal left"
            } else if adjustedRemaining < 0 {
                return "\(-adjustedRemaining) kcal over"
            } else {
                return "Goal hit"
            }
        }

        // Standard message without HealthKit
        if baseRemaining > 0 {
            return "\(baseRemaining) kcal left"
        } else if baseRemaining < 0 {
            return "\(-baseRemaining) kcal over"
        } else {
            return "Goal hit"
        }
    }

    private var insightIcon: String {
        let readyMeals = todaysMeals.filter { !$0.isAnalyzing && !$0.isFailed }
        if readyMeals.isEmpty {
            return "camera"
        } else if nutritionStore.totals.calories > nutritionStore.goals.calories {
            return "plus.circle.fill"
        } else if nutritionStore.totals.calories == nutritionStore.goals.calories {
            return "checkmark.circle.fill"
        } else {
            return "flame"
        }
    }

    private var insightColor: Color {
        if nutritionStore.totals.calories > nutritionStore.goals.calories {
            return HomeDashboardStyle.Palette.excess
        } else if nutritionStore.totals.calories == nutritionStore.goals.calories {
            return HomeDashboardStyle.Palette.mint
        } else {
            return HomeDashboardStyle.Palette.orange
        }
    }

    private func macroAccessibilityLabel(for macro: MacroSummary) -> String {
        guard let value = macro.value, let goal = macro.goal else {
            return "\(macro.name), not tracked"
        }

        if macro.isOver {
            return "\(macro.name), \(value) grams, \(macro.overAmount) grams over goal"
        }

        return "\(macro.name), \(value) grams of \(goal) grams"
    }

    private func hasMealImage(_ meal: Meal) -> Bool {
        switch meal.imageSource {
        case .data, .url:
            return true
        case .none:
            return false
        }
    }

    private func progress(current: Double, goal: Double) -> CGFloat {
        guard goal > 0 else { return 0 }
        return CGFloat(min(max(current / goal, 0), 1))
    }

    private func calorieExcessCapWidth(in totalWidth: CGFloat) -> CGFloat {
        let goal = nutritionStore.goals.calories
        let excess = nutritionStore.totals.calories - goal
        guard goal > 0, excess > 0, totalWidth > 0 else { return 0 }
        return min(max(CGFloat(excess) / CGFloat(goal) * totalWidth, 12), totalWidth * 0.22)
    }

    private func macroExcessCapWidth(for macro: MacroSummary, in totalWidth: CGFloat) -> CGFloat {
        guard let goal = macro.goal, goal > 0, macro.overAmount > 0, totalWidth > 0 else { return 0 }
        return min(max(CGFloat(macro.overAmount) / CGFloat(goal) * totalWidth, 6), totalWidth * 0.28)
    }
}

// MARK: - Preview

// MARK: - Log First Meal Button Style

private struct LogFirstMealButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .opacity(configuration.isPressed ? 0.8 : 1.0)
            .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct HomeView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            HomeView(mealEditor: SupabaseMealService())
        }
        .environmentObject(NutritionStore.preview)
        .environmentObject(AuthManager.shared)
    }
}
