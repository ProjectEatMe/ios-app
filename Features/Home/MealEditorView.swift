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
            Form {
                Section {
                    labeledField("Meal Name", text: $title)
                }

                Section("Nutrition") {
                    labeledField("Calories", text: $calories, keyboardType: .numberPad)
                    labeledField("Protein (g)", text: $protein, keyboardType: .decimalPad)
                    labeledField("Carbs (g)", text: $carbs, keyboardType: .decimalPad)
                    labeledField("Fat (g)", text: $fat, keyboardType: .decimalPad)
                }
            }
            .navigationTitle("Edit Meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        saveMeal()
                    }
                }
            }
        }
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

    private func labeledField(
        _ label: String,
        text: Binding<String>,
        keyboardType: UIKeyboardType = .default
    ) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .foregroundStyle(.primary)

            Spacer(minLength: 12)

            TextField(label, text: text)
                .keyboardType(keyboardType)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(.secondary)
        }
    }

    private static func numberString(_ value: Double) -> String {
        if value.rounded() == value {
            return String(Int(value))
        }

        return String(value)
    }
}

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
