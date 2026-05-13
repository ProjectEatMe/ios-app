import SwiftUI
import PostHog

struct ManualMealEntryView: View {
    let onDismiss: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager

    @State private var mealName = ""
    @State private var calories = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fat = ""
    @State private var selectedDate = Date()
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case name, calories, protein, carbs, fat
    }

    private let accentColor = Color(red: 0.35, green: 0.78, blue: 0.48)

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.08, green: 0.08, blue: 0.09)
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 24) {
                        headerCard
                        mealNameCard
                        nutritionCard
                        dateCard
                        logButton
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Manual Entry")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }

                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.5))
                            .padding(8)
                            .background(Circle().fill(.white.opacity(0.1)))
                    }
                }

                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focusedField = nil }
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(accentColor)
                }
            }
            .toolbarBackground(Color(red: 0.08, green: 0.08, blue: 0.09), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .onAppear {
                focusedField = .name
            }
        }
    }

    // MARK: - Header

    private var headerCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.and.pencil")
                .font(.system(size: 40, weight: .medium))
                .foregroundStyle(accentColor)

            Text("Enter meal details")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("Log a meal with your own nutrition info")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.5))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
        .background(cardBackground)
    }

    // MARK: - Meal Name

    private var mealNameCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "fork.knife")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accentColor)

                Text("Meal Name")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
            }

            TextField("e.g., Chicken and rice", text: $mealName)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .focused($focusedField, equals: .name)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(.white.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(.white.opacity(focusedField == .name ? 0.2 : 0.08), lineWidth: 1)
                        )
                )
                .tint(accentColor)
        }
        .padding(18)
        .background(cardBackground)
    }

    // MARK: - Nutrition

    private var nutritionCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accentColor)

                Text("Nutrition")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
            }

            VStack(spacing: 12) {
                manualNutritionRow(icon: "flame.fill", iconColor: Color(red: 0.95, green: 0.45, blue: 0.35), title: "Calories", value: $calories, unit: "kcal", field: .calories, keyboard: .numberPad)
                manualNutritionRow(icon: "bolt.fill", iconColor: Color(red: 0.95, green: 0.62, blue: 0.22), title: "Protein", value: $protein, unit: "g", field: .protein, keyboard: .decimalPad)
                manualNutritionRow(icon: "leaf.fill", iconColor: Color(red: 0.35, green: 0.55, blue: 0.95), title: "Carbs", value: $carbs, unit: "g", field: .carbs, keyboard: .decimalPad)
                manualNutritionRow(icon: "drop.fill", iconColor: Color(red: 0.85, green: 0.35, blue: 0.45), title: "Fat", value: $fat, unit: "g", field: .fat, keyboard: .decimalPad)
            }
        }
        .padding(18)
        .background(cardBackground)
    }

    private func manualNutritionRow(icon: String, iconColor: Color, title: String, value: Binding<String>, unit: String, field: Field, keyboard: UIKeyboardType) -> some View {
        HStack(spacing: 14) {
            Circle()
                .fill(iconColor.opacity(0.2))
                .frame(width: 36, height: 36)
                .overlay(
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(iconColor)
                )

            Text(title)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.8))

            Spacer()

            HStack(spacing: 6) {
                TextField("0", text: value)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .keyboardType(keyboard)
                    .multilineTextAlignment(.trailing)
                    .focused($focusedField, equals: field)
                    .frame(width: 70)
                    .tint(accentColor)

                Text(unit)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.4))
                    .frame(width: 30, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(.white.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(.white.opacity(focusedField == field ? 0.2 : 0.06), lineWidth: 1)
                    )
            )
        }
    }

    // MARK: - Date

    private var dateCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "calendar")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accentColor)

                Text("Date")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
            }

            DatePicker(
                "",
                selection: $selectedDate,
                in: Calendar.current.date(byAdding: .day, value: -30, to: Date())!...Date(),
                displayedComponents: .date
            )
            .datePickerStyle(.compact)
            .labelsHidden()
            .tint(accentColor)
            .colorScheme(.dark)
        }
        .padding(18)
        .background(cardBackground)
    }

    // MARK: - Log Button

    private var canLog: Bool {
        !mealName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && (Int(calories) ?? 0) > 0
    }

    private var logButton: some View {
        Button { logMeal() } label: {
            HStack(spacing: 10) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 16, weight: .semibold))

                Text("Log Meal")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .foregroundStyle(canLog ? .white : .white.opacity(0.4))
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(canLog ? accentColor : accentColor.opacity(0.3))
            )
        }
        .buttonStyle(.plain)
        .disabled(!canLog)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color.white.opacity(0.05))
    }

    // MARK: - Actions

    private func logMeal() {
        let name = mealName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }

        let cal = max(Int(calories) ?? 0, 0)
        let prot = max(Double(protein) ?? 0, 0)
        let carb = max(Double(carbs) ?? 0, 0)
        let f = max(Double(fat) ?? 0, 0)

        let meal = Meal(
            title: name,
            summary: "",
            totals: NutritionTotals(calories: cal, proteinGrams: prot, carbGrams: carb, fatGrams: f),
            detectedItems: [name],
            createdAt: selectedDate
        )

        nutritionStore.meals.insert(meal, at: 0)
        nutritionStore.recalculateTotals()

        if let userId = authManager.currentUserId {
            let mealToSave = meal
            Task {
                do {
                    let dbInsert = mealToSave.toDBMealInsert(userId: userId)
                    _ = try await DatabaseService.shared.insertMealWithId(id: mealToSave.id, meal: dbInsert)
                    await MainActor.run {
                        if let index = nutritionStore.meals.firstIndex(where: { $0.id == mealToSave.id }) {
                            nutritionStore.meals[index].isPersisted = true
                        }
                    }
                } catch {
                    print("Failed to persist manual meal: \(error)")
                }
            }
        }

        // Save to meal memory
        MealMemoryService.shared.remember(
            title: name,
            calories: cal,
            proteinGrams: prot,
            carbGrams: carb,
            fatGrams: f
        )

        PostHogSDK.shared.capture("meal_manual_logged", properties: [
            "calories": cal,
            "protein_grams": Int(prot),
            "carb_grams": Int(carb),
            "fat_grams": Int(f),
        ])

        dismiss()
        onDismiss()
    }
}
