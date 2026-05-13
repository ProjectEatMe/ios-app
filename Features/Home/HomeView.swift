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
    @State private var selectedMeal: Meal?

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
            .padding(.bottom, 120)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $selectedMeal) { meal in
            MealEditorView(meal: meal, onSave: { updatedMeal in
                nutritionStore.updateMeal(updatedMeal, userId: authManager.currentUserId)
            }, mealEditor: mealEditor)
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(greeting)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)

                Text("Today")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
            }

            Spacer()

            Text(formattedDate)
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
        nutritionStore.totals.calories > nutritionStore.goals.calories
    }

    private var caloriesOverAmount: Int {
        max(0, nutritionStore.totals.calories - nutritionStore.goals.calories)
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

                // Glow effect when over
                if isCaloriesOver {
                    ArcShape(progress: 1.0)
                        .stroke(
                            Color(red: 0.95, green: 0.45, blue: 0.35).opacity(0.3),
                            style: StrokeStyle(lineWidth: 20, lineCap: .round)
                        )
                        .blur(radius: 4)
                }

                VStack(spacing: 2) {
                    Text("\(nutritionStore.totals.calories)")
                        .font(.system(size: 56, weight: .bold, design: .rounded))
                        .foregroundStyle(isCaloriesOver ? Color(red: 0.95, green: 0.45, blue: 0.35) : .primary)

                    if isCaloriesOver {
                        Text("+\(caloriesOverAmount) over")
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color(red: 0.95, green: 0.45, blue: 0.35))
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

            insightPill
                .padding(.top, 12)
        }
        .padding(20)
        .background(cardBackground)
    }

    private var hasMeals: Bool {
        !nutritionStore.meals.filter { !$0.isAnalyzing && !$0.isFailed }.isEmpty
    }

    private var insightPillContent: some View {
        HStack(spacing: 8) {
            Image(systemName: insightIcon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(insightColor)

            Text(insightMessage)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            Capsule()
                .fill(Color(uiColor: .tertiarySystemGroupedBackground))
        )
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

    private let overColor = Color(red: 0.95, green: 0.45, blue: 0.35)

    private func macroCard(_ macro: MacroSummary) -> some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(Color(uiColor: .systemGray5), lineWidth: 6)

                // Glow effect when over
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

    // MARK: - Meals Section

    private var mealsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Meals")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)

                Spacer()

                let readyMealsCount = nutritionStore.meals.filter { !$0.isAnalyzing && !$0.isFailed }.count
                Text("\(readyMealsCount)")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        Capsule()
                            .fill(Color(uiColor: .tertiarySystemGroupedBackground))
                    )
            }

            if nutritionStore.meals.isEmpty {
                emptyMealsCard
            } else {
                VStack(spacing: 10) {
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
            }

            // Weight logged card
            if let todayWeight = nutritionStore.todayWeightEntry {
                WeightLoggedCard(
                    weightEntry: todayWeight,
                    goalWeight: nutritionStore.goalWeightLbs > 0 ? nutritionStore.goalWeightLbs : nil
                )
            }
        }
    }

    private var emptyMealsCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "camera.fill")
                .font(.system(size: 32, weight: .medium))
                .foregroundStyle(.tertiary)

            Text("No meals logged yet")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)

            Text("Snap a photo to get started")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .background(cardBackground)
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
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.tertiary)
            )
    }

    // MARK: - Analyzing Meal Card

    private func analyzingMealCard(_ meal: Meal) -> some View {
        HStack(spacing: 14) {
            mealThumbnail(for: meal)

            VStack(alignment: .leading, spacing: 6) {
                Text("Analyzing meal...")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)

                HStack(spacing: 6) {
                    ProgressView()
                        .scaleEffect(0.8)
                        .tint(Color(red: 0.35, green: 0.78, blue: 0.48))

                    Text("AI is identifying your food")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer()
        }
        .padding(16)
        .background(cardBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color(red: 0.35, green: 0.78, blue: 0.48).opacity(0.3), lineWidth: 1.5)
        )
    }

    // MARK: - Failed Meal Card

    private func failedMealCard(_ meal: Meal) -> some View {
        HStack(spacing: 14) {
            ZStack {
                mealThumbnail(for: meal)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.black.opacity(0.4))
                    )

                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color(red: 0.95, green: 0.45, blue: 0.35))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Analysis failed")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)

                if let errorMessage = meal.errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.tertiary)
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
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(10)
                    .background(
                        Circle()
                            .fill(Color(uiColor: .tertiarySystemGroupedBackground))
                    )
            }
        }
        .padding(16)
        .background(cardBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color(red: 0.95, green: 0.35, blue: 0.35).opacity(0.3), lineWidth: 1.5)
        )
    }

    // MARK: - Regular Meal Card

    private func mealCard(_ meal: Meal) -> some View {
        SwipeToDeleteWrapper {
            HStack(spacing: 14) {
                if case .none = meal.imageSource {
                    Circle()
                        .fill(mealAccentColor(for: meal).opacity(0.15))
                        .frame(width: 44, height: 44)
                        .overlay(
                            Image(systemName: mealIcon(for: meal))
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(mealAccentColor(for: meal))
                        )
                } else {
                    mealThumbnail(for: meal, size: 44)
                }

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

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color(uiColor: .secondarySystemGroupedBackground))
    }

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
                color: Color(red: 0.95, green: 0.62, blue: 0.22)
            ),
            MacroSummary(
                name: "Carbs",
                value: Int(nutritionStore.totals.carbGrams.rounded()),
                goal: Int(nutritionStore.goals.carbGrams.rounded()),
                progress: progress(current: nutritionStore.totals.carbGrams, goal: nutritionStore.goals.carbGrams),
                color: Color(red: 0.35, green: 0.55, blue: 0.95)
            ),
            MacroSummary(
                name: "Fat",
                value: Int(nutritionStore.totals.fatGrams.rounded()),
                goal: Int(nutritionStore.goals.fatGrams.rounded()),
                progress: progress(current: nutritionStore.totals.fatGrams, goal: nutritionStore.goals.fatGrams),
                color: Color(red: 0.85, green: 0.35, blue: 0.45)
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
                return "\(-adjustedRemaining) kcal over today"
            } else {
                return "Daily goal reached!"
            }
        }

        // Standard message without HealthKit
        if baseRemaining > 0 {
            return "\(baseRemaining) kcal remaining today"
        } else if baseRemaining < 0 {
            return "\(-baseRemaining) kcal over today"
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
            return Color(red: 0.95, green: 0.45, blue: 0.35)
        } else if nutritionStore.totals.calories == nutritionStore.goals.calories {
            return Color(red: 0.35, green: 0.78, blue: 0.48)
        } else {
            return Color(red: 0.95, green: 0.62, blue: 0.22)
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
            return Color(red: 0.95, green: 0.75, blue: 0.30)
        } else if title.contains("lunch") || title.contains("sandwich") {
            return Color(red: 0.35, green: 0.78, blue: 0.48)
        } else if title.contains("dinner") || title.contains("steak") {
            return Color(red: 0.55, green: 0.45, blue: 0.85)
        } else if title.contains("snack") || title.contains("fruit") || title.contains("pineapple") {
            return Color(red: 0.35, green: 0.75, blue: 0.65)
        } else {
            return Color(red: 0.55, green: 0.60, blue: 0.70)
        }
    }

    private func progress(current: Double, goal: Double) -> CGFloat {
        guard goal > 0 else { return 0 }
        return CGFloat(min(max(current / goal, 0), 1))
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
