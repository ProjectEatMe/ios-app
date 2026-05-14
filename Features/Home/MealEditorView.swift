import SwiftUI
import PostHog

struct MealEditorView: View {
    let meal: Meal
    let onSave: (Meal) -> Void
    let mealEditor: (any AIMealEditing)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var title: String
    @State private var calories: String
    @State private var protein: String
    @State private var carbs: String
    @State private var fat: String
    @State private var chatHistory: [ChatMessage]
    @State private var chatInput: String = ""
    @State private var isAIProcessing: Bool = false
    @FocusState private var focusedField: Field?

    private let accentColor = HomeDashboardStyle.Palette.blue

    private enum Field: Hashable {
        case title, calories, protein, carbs, fat, chatInput
    }

    init(meal: Meal, onSave: @escaping (Meal) -> Void, mealEditor: (any AIMealEditing)? = nil) {
        self.meal = meal
        self.onSave = onSave
        self.mealEditor = mealEditor
        _title = State(initialValue: meal.title)
        _calories = State(initialValue: String(meal.totals.calories))
        _protein = State(initialValue: MealEditorView.numberString(meal.totals.proteinGrams))
        _carbs = State(initialValue: MealEditorView.numberString(meal.totals.carbGrams))
        _fat = State(initialValue: MealEditorView.numberString(meal.totals.fatGrams))
        _chatHistory = State(initialValue: meal.chatHistory)
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    mealNameCard
                    nutritionCard
                    if mealEditor != nil {
                        chatHistoryCard
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .homeDashboardScreenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Edit Meal")
                        .font(.system(size: 17, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                }

                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Cancel")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule(style: .continuous).fill(HomeDashboardStyle.Palette.chrome(for: colorScheme)))
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        saveMeal()
                    } label: {
                        Text("Save")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule(style: .continuous).fill(HomeDashboardStyle.Palette.mint))
                    }
                }

                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        focusedField = nil
                    }
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(accentColor)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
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
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            }

            TextField("Enter meal name", text: $title)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .focused($focusedField, equals: .title)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .homeDashboardField(cornerRadius: 14, isActive: focusedField == .title)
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
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            }

            VStack(spacing: 12) {
                nutritionRow(
                    icon: "flame.fill",
                    iconColor: HomeDashboardStyle.Palette.orange,
                    title: "Calories",
                    value: $calories,
                    unit: "kcal",
                    field: .calories,
                    keyboardType: .numberPad
                )

                nutritionRow(
                    icon: "bolt.fill",
                    iconColor: HomeDashboardStyle.Palette.protein,
                    title: "Protein",
                    value: $protein,
                    unit: "g",
                    field: .protein,
                    keyboardType: .decimalPad
                )

                nutritionRow(
                    icon: "leaf.fill",
                    iconColor: HomeDashboardStyle.Palette.carbs,
                    title: "Carbs",
                    value: $carbs,
                    unit: "g",
                    field: .carbs,
                    keyboardType: .decimalPad
                )

                nutritionRow(
                    icon: "drop.fill",
                    iconColor: HomeDashboardStyle.Palette.fat,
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
                .foregroundStyle(.white.opacity(0.86))

            Spacer()

            HStack(spacing: 6) {
                TextField("0", text: value)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .keyboardType(keyboardType)
                    .multilineTextAlignment(.trailing)
                    .focused($focusedField, equals: field)
                    .frame(width: 70)
                    .tint(accentColor)

                Text(unit)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.52))
                    .frame(width: 30, alignment: .leading)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .homeDashboardField(cornerRadius: 12, isActive: focusedField == field)
        }
    }

    // MARK: - Chat History Card

    private var chatHistoryCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accentColor)

                Text("AI Chat")
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
            }

            if !chatHistory.isEmpty {
                VStack(spacing: 12) {
                    ForEach(chatHistory) { message in
                        chatBubble(for: message)
                    }
                }
            }

            chatInputBar
        }
        .padding(18)
        .background(cardBackground)
    }

    private func chatBubble(for message: ChatMessage) -> some View {
        HStack {
            if message.role == .user {
                Spacer(minLength: 40)
            }

            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 4) {
                Text(message.content)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(message.role == .user ? accentColor : HomeDashboardStyle.Palette.field(for: colorScheme))
                    )

                Text(message.timestamp, style: .time)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.52))
            }

            if message.role == .assistant {
                Spacer(minLength: 40)
            }
        }
    }

    // MARK: - Chat Input Bar

    private var chatInputBar: some View {
        HStack(spacing: 12) {
            TextField("Refine your meal...", text: $chatInput)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .focused($focusedField, equals: .chatInput)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .homeDashboardField(cornerRadius: 20, isActive: focusedField == .chatInput)
                .tint(accentColor)
                .disabled(isAIProcessing)

            Button {
                sendChatMessage()
            } label: {
                Group {
                    if isAIProcessing {
                        ProgressView()
                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                    } else {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .bold))
                    }
                }
                .frame(width: 40, height: 40)
                .foregroundStyle(.white)
                .background(
                    Circle()
                        .fill(canSendMessage ? accentColor : accentColor.opacity(0.4))
                )
            }
            .disabled(!canSendMessage)
        }
    }

    private var canSendMessage: Bool {
        !chatInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isAIProcessing
    }

    private func sendChatMessage() {
        let messageText = chatInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !messageText.isEmpty, let mealEditor else { return }

        // PostHog: Track AI chat refinement
        PostHogSDK.shared.capture("meal_ai_chat_sent")

        let userMessage = ChatMessage(role: .user, content: messageText)
        chatHistory.append(userMessage)
        chatInput = ""
        isAIProcessing = true

        // Build current meal state from form values
        let currentMealState = Meal(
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
            createdAt: meal.createdAt,
            chatHistory: chatHistory
        )

        let request = AIMealEditRequest(
            currentMeal: currentMealState,
            chatHistory: chatHistory.dropLast().map { $0 }, // Exclude the message we just added
            newUserMessage: messageText
        )

        Task {
            do {
                let response = try await mealEditor.editMeal(request)

                await MainActor.run {
                    // Update form fields with new analysis
                    title = response.updatedAnalysis.mealTitle ?? title
                    calories = String(response.updatedAnalysis.totals.calories)
                    protein = MealEditorView.numberString(response.updatedAnalysis.totals.proteinGrams)
                    carbs = MealEditorView.numberString(response.updatedAnalysis.totals.carbGrams)
                    fat = MealEditorView.numberString(response.updatedAnalysis.totals.fatGrams)

                    // Add assistant response to chat
                    let assistantMessage = ChatMessage(role: .assistant, content: response.assistantMessage)
                    chatHistory.append(assistantMessage)
                    isAIProcessing = false
                }
            } catch {
                await MainActor.run {
                    let errorMessage = ChatMessage(role: .assistant, content: "Sorry, I couldn't process that: \(error.localizedDescription)")
                    chatHistory.append(errorMessage)
                    isAIProcessing = false
                }
            }
        }
    }

    // MARK: - Helpers

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(HomeDashboardStyle.Palette.raisedPanel(for: colorScheme))
            .shadow(color: HomeDashboardStyle.Shadow.panel(for: colorScheme), radius: 18, x: 0, y: 10)
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
            )
    }

    private func saveMeal() {
        let updatedMeal = meal.editedCopy(
            title: sanitizedTitle,
            totals: NutritionTotals(
                calories: max(Int(calories.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0, 0),
                proteinGrams: max(Double(protein.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0, 0),
                carbGrams: max(Double(carbs.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0, 0),
                fatGrams: max(Double(fat.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0, 0)
            ),
            chatHistory: chatHistory
        )

        // PostHog: Track meal edit save
        PostHogSDK.shared.capture("meal_edited", properties: [
            "calories": updatedMeal.totals.calories,
            "has_ai_chat": !chatHistory.isEmpty,
        ])

        // Remember corrected meal for future use
        MealMemoryService.shared.remember(
            title: updatedMeal.title,
            calories: updatedMeal.totals.calories,
            proteinGrams: updatedMeal.totals.proteinGrams,
            carbGrams: updatedMeal.totals.carbGrams,
            fatGrams: updatedMeal.totals.fatGrams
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
