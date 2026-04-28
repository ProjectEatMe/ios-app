import SwiftUI

private struct MacroSummary: Identifiable {
    let id = UUID()
    let name: String
    let value: Int
    let goal: Int
    let progress: CGFloat
    let color: Color
}

struct HomeView: View {
    @EnvironmentObject private var nutritionStore: NutritionStore
    @State private var selectedMeal: Meal?

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                macroHeader
                calorieGauge
                insightCard
                mealList
            }
            .padding(.horizontal, 20)
            .padding(.top, 30)
            .padding(.bottom, 130)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $selectedMeal) { meal in
            MealEditorView(meal: meal) { updatedMeal in
                nutritionStore.updateMeal(updatedMeal)
            }
        }
    }

    private var macroHeader: some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(macroSummaries) { macro in
                VStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .stroke(Color(uiColor: .systemGray5), lineWidth: 7)

                        Circle()
                            .trim(from: 0, to: macro.progress)
                            .stroke(
                                macro.color,
                                style: StrokeStyle(lineWidth: 7, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))

                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text("\(macro.value)")
                                .font(.system(size: 19, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color(uiColor: .label))

                            Text("/\(macro.goal)")
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color(uiColor: .secondaryLabel))
                        }
                    }
                    .frame(width: 72, height: 72)

                    Text(macro.name)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(uiColor: .label))
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var calorieGauge: some View {
        ZStack {
            ArcShape()
                .stroke(
                    Color(uiColor: .systemGray4),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )

            ArcShape(progress: calorieProgress)
                .stroke(
                    Color(red: 0.40, green: 0.77, blue: 0.24),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )

            VStack(spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(nutritionStore.totals.calories)")
                        .font(.system(size: 60, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(uiColor: .label))

                    Text("/\(nutritionStore.goals.calories)")
                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(uiColor: .secondaryLabel))
                }

                Text("kcal")
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(uiColor: .secondaryLabel))
            }
            .offset(y: 68)
        }
        .frame(height: 280)
        .padding(.top, -30)
        .padding(.horizontal, 12)
    }

    private var insightCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(insightMessage)
                .font(.system(size: 22, weight: .medium, design: .rounded))
                .foregroundStyle(Color(uiColor: .label))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color(uiColor: .separator), lineWidth: 1)
        )
    }

    private var mealList: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Meals")
                .font(.system(size: 24, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(uiColor: .label))

            VStack(spacing: 0) {
                if nutritionStore.meals.isEmpty {
                    Text("Upload a meal to start tracking.")
                        .font(.system(size: 18, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(uiColor: .secondaryLabel))
                        .padding(.vertical, 16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    ForEach(nutritionStore.meals.indices, id: \.self) { index in
                        if index > 0 {
                            Divider()
                        }

                        mealRow(nutritionStore.meals[index])
                            .padding(.vertical, 16)
                    }
                }
            }
        }
        .padding(.top, 20)
        .padding(.horizontal, 6)
    }

    private func mealRow(_ meal: Meal) -> some View {
        Button {
            selectedMeal = meal
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(meal.title)
                        .font(.system(size: 24, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(uiColor: .label))

                    Text("\(meal.totals.calories) kcal")
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(uiColor: .secondaryLabel))
                }

                if meal.detectedItems.isEmpty == false {
                    Text(meal.detectedItems.joined(separator: ", "))
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(uiColor: .secondaryLabel))
                }
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var macroSummaries: [MacroSummary] {
        [
            MacroSummary(
                name: "Protein",
                value: Int(nutritionStore.totals.proteinGrams.rounded()),
                goal: Int(nutritionStore.goals.proteinGrams.rounded()),
                progress: progress(current: nutritionStore.totals.proteinGrams, goal: nutritionStore.goals.proteinGrams),
                color: Color(red: 0.98, green: 0.79, blue: 0.18)
            ),
            MacroSummary(
                name: "Carbs",
                value: Int(nutritionStore.totals.carbGrams.rounded()),
                goal: Int(nutritionStore.goals.carbGrams.rounded()),
                progress: progress(current: nutritionStore.totals.carbGrams, goal: nutritionStore.goals.carbGrams),
                color: Color(red: 0.84, green: 0.24, blue: 0.20)
            ),
            MacroSummary(
                name: "Fats",
                value: Int(nutritionStore.totals.fatGrams.rounded()),
                goal: Int(nutritionStore.goals.fatGrams.rounded()),
                progress: progress(current: nutritionStore.totals.fatGrams, goal: nutritionStore.goals.fatGrams),
                color: Color(red: 0.40, green: 0.77, blue: 0.24)
            )
        ]
    }

    private var calorieProgress: CGFloat {
        progress(current: Double(nutritionStore.totals.calories), goal: Double(nutritionStore.goals.calories))
    }

    private var insightMessage: String {
        let remainingProtein = max(nutritionStore.goals.proteinGrams - nutritionStore.totals.proteinGrams, 0)
        if nutritionStore.meals.isEmpty {
            return "Upload a meal and AI will label it, estimate nutrition, and update your day."
        }

        if remainingProtein > 0 {
            return "You’re about \(Int(remainingProtein.rounded()))g short of your protein goal today."
        }

        return "You’ve hit your protein goal for today."
    }

    private func progress(current: Double, goal: Double) -> CGFloat {
        guard goal > 0 else {
            return 0
        }

        return CGFloat(min(max(current / goal, 0), 1))
    }
}

private struct ArcShape: Shape {
    var progress: CGFloat = 1

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.maxY - 22)
        let radius = min(rect.width / 2, rect.height) - 24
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

struct HomeView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            HomeView()
        }
        .environmentObject(NutritionStore.preview)
    }
}
