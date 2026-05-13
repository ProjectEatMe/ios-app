import SwiftUI
import PostHog

private struct MacroSummary: Identifiable {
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

struct HomeView: View {
    let mealEditor: any AIMealEditing
    var onLogFirstMealTapped: (() -> Void)?

    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedMeal: Meal?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                headerSection
                calorieCard
                macroRow
                mealsSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 120)
        }
        .background(homeDashboardBackground)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $selectedMeal) { meal in
            MealEditorView(meal: meal, onSave: { updatedMeal in
                nutritionStore.updateMeal(updatedMeal, userId: authManager.currentUserId)
            }, mealEditor: mealEditor)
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
        nutritionStore.meals.filter { !$0.isAnalyzing && !$0.isFailed }.count
    }

    private var calorieProgressLabel: String {
        "\(Int((calorieProgress * 100).rounded()))%"
    }

    private var calorieProgressFill: LinearGradient {
        if isCaloriesOver {
            return LinearGradient(
                colors: [HomeDashboardStyle.Palette.red, Color(red: 0.70, green: 0.12, blue: 0.10)],
                startPoint: .leading,
                endPoint: .trailing
            )
        }

        return LinearGradient(
            colors: [
                HomeDashboardStyle.Palette.primary,
                HomeDashboardStyle.Palette.blue,
                HomeDashboardStyle.Palette.mint,
                HomeDashboardStyle.Palette.orange
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private var calorieStatusColor: Color {
        if isCaloriesOver {
            return HomeDashboardStyle.Palette.red
        }
        return HomeDashboardStyle.Palette.mint
    }

    private var calorieProgressBar: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(HomeDashboardStyle.Palette.recessed(for: colorScheme))

                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(calorieProgressFill)
                    .frame(width: max(22, geometry.size.width * calorieProgress))
                    .shadow(color: calorieStatusColor.opacity(0.18), radius: 10, x: 0, y: 5)
            }
        }
        .frame(height: 18)
        .accessibilityLabel("Daily calorie progress")
        .accessibilityValue(calorieProgressLabel)
    }

    private var calorieHeroHeader: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(HomeDashboardStyle.Palette.orange)
                        .frame(width: 8, height: 8)

                    Text("Daily energy")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(nutritionStore.totals.calories)")
                        .font(.system(size: 52, weight: .black, design: .rounded))
                        .foregroundStyle(isCaloriesOver ? HomeDashboardStyle.Palette.red : .primary)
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
                    .foregroundStyle(calorieStatusColor)
                    .lineLimit(1)

                Text("of \(nutritionStore.goals.calories)")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
            .padding(.bottom, 8)
        }
    }

    private var calorieHeroFooter: some View {
        VStack(alignment: .leading, spacing: 12) {
            calorieProgressBar
            insightPill
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var heroBottomAccent: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(HomeDashboardStyle.Palette.orange)
            .frame(width: 54, height: 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .offset(x: 22, y: 4)
            .allowsHitTesting(false)
    }

    private var calorieCard: some View {
        VStack(alignment: .leading, spacing: 13) {
            calorieHeroHeader
            calorieHeroFooter
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .homeDashboardPanel(fill: HomeDashboardStyle.Palette.energyPanel(for: colorScheme))
        .overlay(heroBottomAccent)
    }

    private var hasMeals: Bool {
        !nutritionStore.meals.filter { !$0.isAnalyzing && !$0.isFailed }.isEmpty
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

    // MARK: - Macro Row

    private var macroRow: some View {
        HStack(spacing: 12) {
            ForEach(macroSummaries) { macro in
                macroCard(macro)
            }
        }
    }

    private let overColor = HomeDashboardStyle.Palette.red

    private func macroCard(_ macro: MacroSummary) -> some View {
        let displayColor = macro.isOver ? overColor : macro.color

        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 6) {
                Text(macro.name)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                Spacer(minLength: 4)

                Circle()
                    .fill(displayColor)
                    .frame(width: 9, height: 9)
            }

            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(macro.value)")
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .foregroundStyle(macro.isOver ? overColor : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                if macro.isOver {
                    Text("+\(macro.overAmount)")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(overColor)
                } else {
                    Text("g")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(.tertiary)
                }
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(HomeDashboardStyle.Palette.recessed(for: colorScheme))

                    Capsule(style: .continuous)
                        .fill(displayColor)
                        .frame(width: max(8, geometry.size.width * macro.progress))
                }
            }
            .frame(height: 8)

            Text(macro.isOver ? "over goal" : "goal \(macro.goal)g")
                .font(.system(size: 11, weight: .heavy, design: .rounded))
                .foregroundStyle(macro.isOver ? overColor : Color(uiColor: .tertiaryLabel))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(14)
        .homeDashboardPanel(
            cornerRadius: HomeDashboardStyle.Radius.card,
            fill: HomeDashboardStyle.Palette.tintedPanel(displayColor, for: colorScheme)
        )
    }

    // MARK: - Meals Section

    private var mealsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Today's plate")
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .foregroundStyle(.white)

                    Text("Meals, scans, and logged weight")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.68))
                }

                Spacer()

                HomeDashboardStatusPill(
                    text: "\(readyMealsCount)",
                    systemImage: "fork.knife",
                    color: .white
                )
                .accessibilityLabel("\(readyMealsCount) meals")
            }

            VStack(spacing: 10) {
                if nutritionStore.meals.isEmpty {
                    emptyMealsCard
                } else {
                    ForEach(nutritionStore.meals) { meal in
                        if meal.isAnalyzing {
                            analyzingMealCard(meal)
                        } else if meal.isFailed {
                            failedMealCard(meal)
                        } else {
                            mealCard(meal)
                        }
                    }
                }

                if let todayWeight = nutritionStore.todayWeightEntry {
                    WeightLoggedCard(
                        weightEntry: todayWeight,
                        goalWeight: nutritionStore.goalWeightLbs > 0 ? nutritionStore.goalWeightLbs : nil
                    )
                }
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
        VStack(spacing: 14) {
            HomeDashboardIconBadge(
                systemName: "camera.fill",
                color: HomeDashboardStyle.Palette.primaryDeep,
                size: 58,
                symbolSize: 22
            )

            VStack(spacing: 5) {
                Text("No meals logged yet")
                    .font(.system(size: 19, weight: .black, design: .rounded))
                    .foregroundStyle(.primary)

                Text("Snap a meal photo or add one from the plus button.")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            HomeDashboardStatusPill(
                text: "Start with camera",
                systemImage: "sparkles",
                color: HomeDashboardStyle.Palette.primaryDeep
            )
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 34)
        .homeDashboardPanel(
            fill: HomeDashboardStyle.Palette.tintedPanel(HomeDashboardStyle.Palette.mint, for: colorScheme)
        )
    }

    // MARK: - Meal Thumbnail

    @ViewBuilder
    private func mealThumbnail(for meal: Meal, size: CGFloat = 52) -> some View {
        switch meal.imageSource {
        case .data(let data):
            if let uiImage = UIImage(data: data) {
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
            mealThumbnail(for: meal)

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
        SwipeToDeleteWrapper {
            HStack(spacing: 14) {
                if case .none = meal.imageSource {
                    HomeDashboardIconBadge(
                        systemName: mealIcon(for: meal),
                        color: mealAccentColor(for: meal),
                        size: 46,
                        symbolSize: 18
                    )
                } else {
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
        } onDelete: {
            PostHogSDK.shared.capture("meal_deleted")
            nutritionStore.deleteMeal(id: meal.id, userId: authManager.currentUserId)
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
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: Date())
    }

    private var macroSummaries: [MacroSummary] {
        [
            MacroSummary(
                name: "Protein",
                value: Int(nutritionStore.totals.proteinGrams.rounded()),
                goal: Int(nutritionStore.goals.proteinGrams.rounded()),
                progress: progress(current: nutritionStore.totals.proteinGrams, goal: nutritionStore.goals.proteinGrams),
                color: HomeDashboardStyle.Palette.berry
            ),
            MacroSummary(
                name: "Carbs",
                value: Int(nutritionStore.totals.carbGrams.rounded()),
                goal: Int(nutritionStore.goals.carbGrams.rounded()),
                progress: progress(current: nutritionStore.totals.carbGrams, goal: nutritionStore.goals.carbGrams),
                color: HomeDashboardStyle.Palette.blue
            ),
            MacroSummary(
                name: "Fat",
                value: Int(nutritionStore.totals.fatGrams.rounded()),
                goal: Int(nutritionStore.goals.fatGrams.rounded()),
                progress: progress(current: nutritionStore.totals.fatGrams, goal: nutritionStore.goals.fatGrams),
                color: HomeDashboardStyle.Palette.orange
            )
        ]
    }

    private var calorieProgress: CGFloat {
        progress(current: Double(nutritionStore.totals.calories), goal: Double(nutritionStore.goals.calories))
    }

    private var insightMessage: String {
        let baseRemaining = nutritionStore.goals.calories - nutritionStore.totals.calories
        let activityAdjustment = nutritionStore.todayActivityAdjustment
        let readyMeals = nutritionStore.meals.filter { !$0.isAnalyzing && !$0.isFailed }

        if readyMeals.isEmpty {
            return "Snap a photo to log your first meal"
        }

        // Show activity adjustment if HealthKit is enabled and there's an adjustment
        if nutritionStore.healthKitEnabled && activityAdjustment != 0 {
            let adjustedRemaining = baseRemaining + activityAdjustment
            if adjustedRemaining > 0 {
                let adjustmentText = activityAdjustment > 0 ? "+\(activityAdjustment) activity" : "\(activityAdjustment) less active"
                return "\(adjustedRemaining) kcal remaining (\(adjustmentText))"
            } else if adjustedRemaining < 0 {
                return "\(-adjustedRemaining) kcal over"
            } else {
                return "Daily goal reached!"
            }
        }

        // Standard message without HealthKit
        if baseRemaining > 0 {
            return "\(baseRemaining) kcal remaining"
        } else if baseRemaining < 0 {
            return "\(-baseRemaining) kcal over"
        } else {
            return "Daily goal reached!"
        }
    }

    private var insightIcon: String {
        let readyMeals = nutritionStore.meals.filter { !$0.isAnalyzing && !$0.isFailed }
        if readyMeals.isEmpty {
            return "camera"
        } else if nutritionStore.totals.calories > nutritionStore.goals.calories {
            return "exclamationmark.triangle.fill"
        } else if nutritionStore.totals.calories == nutritionStore.goals.calories {
            return "checkmark.circle.fill"
        } else {
            return "flame"
        }
    }

    private var insightColor: Color {
        if nutritionStore.totals.calories > nutritionStore.goals.calories {
            return HomeDashboardStyle.Palette.red
        } else if nutritionStore.totals.calories == nutritionStore.goals.calories {
            return HomeDashboardStyle.Palette.mint
        } else {
            return HomeDashboardStyle.Palette.orange
        }
    }

    private func mealIcon(for meal: Meal) -> String {
        let title = meal.title.lowercased()
        if title.contains("breakfast") || title.contains("egg") || title.contains("toast") {
            return "sun.horizon.fill"
        } else if title.contains("lunch") || title.contains("sandwich") {
            return "sun.max.fill"
        } else if title.contains("dinner") || title.contains("steak") {
            return "moon.fill"
        } else if title.contains("snack") || title.contains("fruit") || title.contains("pineapple") {
            return "leaf.fill"
        } else {
            return "fork.knife"
        }
    }

    private func mealAccentColor(for meal: Meal) -> Color {
        let title = meal.title.lowercased()
        if title.contains("breakfast") || title.contains("egg") || title.contains("toast") {
            return HomeDashboardStyle.Palette.orange
        } else if title.contains("lunch") || title.contains("sandwich") {
            return HomeDashboardStyle.Palette.mint
        } else if title.contains("dinner") || title.contains("steak") {
            return HomeDashboardStyle.Palette.blue
        } else if title.contains("snack") || title.contains("fruit") || title.contains("pineapple") {
            return HomeDashboardStyle.Palette.primary
        } else {
            return Color(red: 0.55, green: 0.60, blue: 0.70)
        }
    }

    private func progress(current: Double, goal: Double) -> CGFloat {
        guard goal > 0 else { return 0 }
        return CGFloat(min(max(current / goal, 0), 1))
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
