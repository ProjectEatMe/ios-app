import SwiftUI
import PostHog

struct ManualMealEntryView: View {
    let onDismiss: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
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

    private let accentColor = HomeDashboardStyle.Palette.berry

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    headerCard
                    mealNameCard
                    nutritionCard
                    dateCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 100)
            }
            .scrollDismissesKeyboard(.interactively)
            .homeDashboardScreenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Manual Entry")
                        .font(.system(size: 17, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                }

                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                        onDismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(HomeDashboardStyle.Palette.chrome(for: colorScheme)))
                    }
                }

                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focusedField = nil }
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(accentColor)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom) {
                stickyLogBar
            }
            .onAppear {
                focusedField = .name
            }
        }
    }

    // MARK: - Header

    private var headerCard: some View {
        HStack(spacing: 12) {
            HomeDashboardIconBadge(
                systemName: "square.and.pencil",
                color: accentColor,
                size: 46,
                symbolSize: 18
            )

            VStack(alignment: .leading, spacing: 3) {
                Text("Manual nutrition")
                    .font(.system(size: 26, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)

                Text("Enter exact numbers")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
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
                .homeDashboardField(cornerRadius: 14, isActive: focusedField == .name)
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
                manualNutritionRow(icon: "flame.fill", iconColor: HomeDashboardStyle.Palette.orange, title: "Calories", value: $calories, unit: "kcal", field: .calories, keyboard: .numberPad)
                manualNutritionRow(icon: "bolt.fill", iconColor: HomeDashboardStyle.Palette.protein, title: "Protein", value: $protein, unit: "g", field: .protein, keyboard: .decimalPad)
                manualNutritionRow(icon: "leaf.fill", iconColor: HomeDashboardStyle.Palette.carbs, title: "Carbs", value: $carbs, unit: "g", field: .carbs, keyboard: .decimalPad)
                manualNutritionRow(icon: "drop.fill", iconColor: HomeDashboardStyle.Palette.fat, title: "Fat", value: $fat, unit: "g", field: .fat, keyboard: .decimalPad)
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
            .homeDashboardField(cornerRadius: 12, isActive: focusedField == field)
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
                    .font(.system(size: 16, weight: .heavy))

                Text("Log Meal")
                    .font(.system(size: 18, weight: .black, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .foregroundStyle(canLog ? .white : .white.opacity(0.55))
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(canLog ? accentColor : HomeDashboardStyle.Palette.chrome(for: colorScheme))
            )
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
        .disabled(!canLog)
    }

    private var stickyLogBar: some View {
        VStack(spacing: 0) {
            logButton
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 10)
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(HomeDashboardStyle.Palette.raisedPanel(for: colorScheme))
            .shadow(color: HomeDashboardStyle.Shadow.panel(for: colorScheme), radius: 18, x: 0, y: 10)
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
            )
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
