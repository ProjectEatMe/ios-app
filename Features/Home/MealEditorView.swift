import SwiftUI

struct MealEditorView: View {
    let meal: Meal
    let onSave: (Meal) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var calories: String
    @State private var protein: String
    @State private var carbs: String
    @State private var fat: String
    @FocusState private var focusedField: Field?

    private let accentColor = Color(red: 0.35, green: 0.78, blue: 0.48)

    private enum Field: Hashable {
        case title, calories, protein, carbs, fat
    }

    init(meal: Meal, onSave: @escaping (Meal) -> Void) {
        self.meal = meal
        self.onSave = onSave
        _title = State(initialValue: meal.title)
        _calories = State(initialValue: String(meal.totals.calories))
        _protein = State(initialValue: MealEditorView.numberString(meal.totals.proteinGrams))
        _carbs = State(initialValue: MealEditorView.numberString(meal.totals.carbGrams))
        _fat = State(initialValue: MealEditorView.numberString(meal.totals.fatGrams))
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    mealNameCard
                    nutritionCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Edit Meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel")
                            .font(.system(size: 16, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        saveMeal()
                    } label: {
                        Text("Save")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(accentColor)
                    }
                }
            }
        }
    }

    // MARK: - Meal Name Card

    private var mealNameCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "fork.knife")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accentColor)

                Text("Meal Name")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
            }

            TextField("Enter meal name", text: $title)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)
                .focused($focusedField, equals: .title)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(uiColor: .tertiarySystemGroupedBackground))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(focusedField == .title ? accentColor.opacity(0.5) : Color.clear, lineWidth: 1.5)
                        )
                )
                .tint(accentColor)
        }
        .padding(18)
        .background(cardBackground)
    }

    // MARK: - Nutrition Card

    private var nutritionCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accentColor)

                Text("Nutrition")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
            }

            VStack(spacing: 12) {
                nutritionRow(
                    icon: "flame.fill",
                    iconColor: Color(red: 0.95, green: 0.45, blue: 0.35),
                    title: "Calories",
                    value: $calories,
                    unit: "kcal",
                    field: .calories,
                    keyboardType: .numberPad
                )

                nutritionRow(
                    icon: "bolt.fill",
                    iconColor: Color(red: 0.95, green: 0.62, blue: 0.22),
                    title: "Protein",
                    value: $protein,
                    unit: "g",
                    field: .protein,
                    keyboardType: .decimalPad
                )

                nutritionRow(
                    icon: "leaf.fill",
                    iconColor: Color(red: 0.35, green: 0.55, blue: 0.95),
                    title: "Carbs",
                    value: $carbs,
                    unit: "g",
                    field: .carbs,
                    keyboardType: .decimalPad
                )

                nutritionRow(
                    icon: "drop.fill",
                    iconColor: Color(red: 0.85, green: 0.35, blue: 0.45),
                    title: "Fat",
                    value: $fat,
                    unit: "g",
                    field: .fat,
                    keyboardType: .decimalPad
                )
            }
        }
        .padding(18)
        .background(cardBackground)
    }

    private func nutritionRow(
        icon: String,
        iconColor: Color,
        title: String,
        value: Binding<String>,
        unit: String,
        field: Field,
        keyboardType: UIKeyboardType
    ) -> some View {
        HStack(spacing: 14) {
            Circle()
                .fill(iconColor.opacity(0.15))
                .frame(width: 40, height: 40)
                .overlay(
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(iconColor)
                )

            Text(title)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)

            Spacer()

            HStack(spacing: 6) {
                TextField("0", text: value)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .keyboardType(keyboardType)
                    .multilineTextAlignment(.trailing)
                    .focused($focusedField, equals: field)
                    .frame(width: 70)
                    .tint(accentColor)

                Text(unit)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .frame(width: 30, alignment: .leading)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(uiColor: .tertiarySystemGroupedBackground))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(focusedField == field ? accentColor.opacity(0.5) : Color.clear, lineWidth: 1.5)
                    )
            )
        }
    }

    // MARK: - Helpers

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color(uiColor: .secondarySystemGroupedBackground))
    }

    private func saveMeal() {
        let updatedMeal = Meal(
            id: meal.id,
            title: sanitizedTitle,
            summary: meal.summary,
            totals: NutritionTotals(
                calories: max(Int(calories.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0, 0),
                proteinGrams: max(Double(protein.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0, 0),
                carbGrams: max(Double(carbs.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0, 0),
                fatGrams: max(Double(fat.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0, 0)
            ),
            detectedItems: meal.detectedItems,
            createdAt: meal.createdAt
        )

        onSave(updatedMeal)
        dismiss()
    }

    private var sanitizedTitle: String {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedTitle.isEmpty ? "Meal" : trimmedTitle
    }

    private static func numberString(_ value: Double) -> String {
        if value.rounded() == value {
            return String(Int(value))
        }
        return String(value)
    }
}

// MARK: - Preview

struct MealEditorView_Previews: PreviewProvider {
    static var previews: some View {
        MealEditorView(
            meal: Meal(
                title: "Eggs & Toast",
                summary: "Eggs with toast",
                totals: NutritionTotals(calories: 404, proteinGrams: 24, carbGrams: 28, fatGrams: 18),
                detectedItems: ["Eggs", "Toast"],
                createdAt: .now
            )
        ) { _ in }
    }
}
