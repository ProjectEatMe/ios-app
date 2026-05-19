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
    @State private var fiber: String
    @State private var chatHistory: [ChatMessage]
    @State private var chatInput: String = ""
    @State private var isAIProcessing: Bool = false
    @State private var aiEditStatus: AIEditStatus = .idle
    @State private var saveAfterAIProcessing: Bool = false
    @FocusState private var focusedField: Field?

    private let accentColor = HomeDashboardStyle.Palette.blue

    private enum Field: Hashable {
        case title, calories, protein, carbs, fat, fiber, chatInput
    }

    private enum ScrollTarget: Hashable {
        case aiEditCard
    }

    private enum AIEditStatus: Equatable {
        case idle
        case processing
        case applied
        case failed(String)

        var message: String? {
            switch self {
            case .idle:
                return nil
            case .processing:
                return "Updating meal..."
            case .applied:
                return "Updated. Review the values, then tap Save."
            case .failed(let message):
                return message
            }
        }

        var systemImage: String {
            switch self {
            case .idle, .processing:
                return "sparkles"
            case .applied:
                return "checkmark.circle.fill"
            case .failed:
                return "exclamationmark.triangle.fill"
            }
        }

        var tint: Color {
            switch self {
            case .idle, .processing:
                return HomeDashboardStyle.Palette.blue
            case .applied:
                return HomeDashboardStyle.Palette.success
            case .failed:
                return HomeDashboardStyle.Palette.warning
            }
        }

        var isProcessing: Bool {
            if case .processing = self { return true }
            return false
        }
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
        _fiber = State(initialValue: MealEditorView.numberString(meal.totals.fiberGrams))
        _chatHistory = State(initialValue: meal.chatHistory)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scrollProxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        mealNameCard
                        nutritionCard
                        if mealEditor != nil {
                            aiEditCard
                                .id(ScrollTarget.aiEditCard)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: focusedField) { _, newValue in
                    if newValue == .chatInput {
                        alignAIEditCardAboveKeyboard(using: scrollProxy)
                    }
                }
            }
            .homeDashboardScreenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Edit Meal")
                        .font(.system(size: 17, weight: .black, design: .rounded))
                        .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                }

                ToolbarItem(placement: .topBarLeading) {
                    HomeDashboardCloseButton {
                        dismiss()
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        saveMeal()
                    } label: {
                        Text("Save")
                            .font(.system(size: 16, weight: .black, design: .rounded))
                            .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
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
                    .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
            }

            TextField("Enter meal name", text: $title)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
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
                    .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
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

                nutritionRow(
                    icon: "leaf.fill",
                    iconColor: HomeDashboardStyle.Palette.fiber,
                    title: "Fiber",
                    value: $fiber,
                    unit: "g",
                    field: .fiber,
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
                .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))

            Spacer()

            HStack(spacing: 6) {
                TextField("0", text: value)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                    .keyboardType(keyboardType)
                    .multilineTextAlignment(.trailing)
                    .focused($focusedField, equals: field)
                    .frame(width: 70)
                    .tint(accentColor)

                Text(unit)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.tertiaryText(for: colorScheme))
                    .frame(width: 30, alignment: .leading)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .homeDashboardField(cornerRadius: 12, isActive: focusedField == field)
        }
    }

    // MARK: - AI Edit Card

    private var aiEditCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accentColor)

                Text("Edit with AI")
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))

                Spacer(minLength: 12)

                aiEditSendButton
            }

            aiEditStatusRow
            aiEditInputBar
        }
        .padding(18)
        .background(cardBackground)
    }

    @ViewBuilder
    private var aiEditStatusRow: some View {
        if let statusMessage = aiEditStatus.message {
            HStack(spacing: 10) {
                if aiEditStatus.isProcessing {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .frame(width: 16, height: 16)
                } else {
                    Image(systemName: aiEditStatus.systemImage)
                        .font(.system(size: 14, weight: .heavy))
                        .foregroundStyle(aiEditStatus.tint)
                        .frame(width: 16, height: 16)
                }

                Text(statusMessage)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(aiEditStatus.tint.opacity(0.14))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(aiEditStatus.tint.opacity(0.34), lineWidth: 1)
            )
        }
    }

    // MARK: - AI Edit Input Bar

    private var aiEditInputBar: some View {
        TextField("Add a correction...", text: $chatInput, axis: .vertical)
            .font(.system(size: 15, weight: .medium, design: .rounded))
            .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
            .focused($focusedField, equals: .chatInput)
            .lineLimit(1...4)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .homeDashboardField(cornerRadius: 20, isActive: focusedField == .chatInput)
            .tint(accentColor)
            .disabled(isAIProcessing)
            .onSubmit {
                sendAIEdit()
            }
    }

    private var aiEditSendButton: some View {
        Button {
            sendAIEdit()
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
            .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
            .background(
                Circle()
                    .fill(canSendMessage ? accentColor : accentColor.opacity(0.4))
            )
        }
        .disabled(!canSendMessage)
        .accessibilityLabel("Send AI edit")
    }

    private var canSendMessage: Bool {
        !chatInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isAIProcessing
    }

    private func alignAIEditCardAboveKeyboard(using proxy: ScrollViewProxy) {
        scrollAIEditCard(using: proxy, duration: 0.22)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
            scrollAIEditCard(using: proxy, duration: 0.18)
        }
    }

    private func scrollAIEditCard(using proxy: ScrollViewProxy, duration: Double) {
        withAnimation(.easeOut(duration: duration)) {
            proxy.scrollTo(ScrollTarget.aiEditCard, anchor: .bottom)
        }
    }

    private func sendAIEdit() {
        let messageText = chatInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !messageText.isEmpty, let mealEditor else { return }

        PostHogSDK.shared.capture("meal_ai_chat_sent", properties: [
            "surface": "edit_with_ai"
        ])

        let userMessage = ChatMessage(role: .user, content: messageText)
        let previousChatHistory = chatHistory
        chatHistory = previousChatHistory + [userMessage]
        chatInput = ""
        isAIProcessing = true
        saveAfterAIProcessing = false
        aiEditStatus = .processing

        // Build current meal state from form values
        let currentMealState = Meal(
            id: meal.id,
            title: sanitizedTitle,
            summary: meal.summary,
            totals: currentTotals,
            detectedItems: meal.detectedItems,
            createdAt: meal.createdAt,
            chatHistory: previousChatHistory + [userMessage]
        )

        let request = AIMealEditRequest(
            currentMeal: currentMealState,
            chatHistory: previousChatHistory,
            newUserMessage: messageText
        )

        Task {
            do {
                let response = try await mealEditor.editMeal(request)

                await MainActor.run {
                    let assistantMessage = ChatMessage(role: .assistant, content: response.assistantMessage)
                    let updatedChatHistory = previousChatHistory + [userMessage, assistantMessage]
                    let updatedMeal = editedMeal(from: response, chatHistory: updatedChatHistory)

                    applyAIEditResponse(response)
                    chatHistory = updatedChatHistory
                    isAIProcessing = false

                    if saveAfterAIProcessing {
                        saveAfterAIProcessing = false
                        commitMeal(updatedMeal, dismissAfterSave: false)
                    } else {
                        aiEditStatus = .applied
                    }
                }
            } catch {
                await MainActor.run {
                    let errorMessage = "Couldn’t update the meal. Try again."
                    let assistantMessage = ChatMessage(role: .assistant, content: "\(errorMessage) \(error.localizedDescription)")
                    let updatedChatHistory = previousChatHistory + [userMessage, assistantMessage]
                    chatHistory = updatedChatHistory
                    isAIProcessing = false

                    if saveAfterAIProcessing {
                        saveAfterAIProcessing = false
                        commitMeal(editedMeal(chatHistory: updatedChatHistory), dismissAfterSave: false)
                    } else {
                        aiEditStatus = .failed(errorMessage)
                    }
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
        if isAIProcessing {
            saveAfterAIProcessing = true
            dismiss()
            return
        }

        commitMeal(editedMeal(chatHistory: chatHistory), dismissAfterSave: true)
    }

    private func commitMeal(_ updatedMeal: Meal, dismissAfterSave: Bool) {
        // PostHog: Track meal edit save
        PostHogSDK.shared.capture("meal_edited", properties: [
            "calories": updatedMeal.totals.calories,
            "fiber_grams": Int(updatedMeal.totals.fiberGrams),
            "has_ai_chat": !updatedMeal.chatHistory.isEmpty,
            "has_ai_edit_feedback": !updatedMeal.chatHistory.isEmpty,
        ])

        // Remember corrected meal for future use
        MealMemoryService.shared.remember(
            title: updatedMeal.title,
            calories: updatedMeal.totals.calories,
            proteinGrams: updatedMeal.totals.proteinGrams,
            carbGrams: updatedMeal.totals.carbGrams,
            fatGrams: updatedMeal.totals.fatGrams,
            fiberGrams: updatedMeal.totals.fiberGrams
        )

        onSave(updatedMeal)

        if dismissAfterSave {
            dismiss()
        }
    }

    private func editedMeal(chatHistory: [ChatMessage]) -> Meal {
        meal.editedCopy(
            title: sanitizedTitle,
            totals: currentTotals,
            chatHistory: chatHistory
        )
    }

    private func editedMeal(from response: AIMealEditResponse, chatHistory: [ChatMessage]) -> Meal {
        meal.editedCopy(
            title: response.updatedAnalysis.mealTitle ?? sanitizedTitle,
            totals: NutritionTotals(
                calories: response.updatedAnalysis.totals.calories,
                proteinGrams: response.updatedAnalysis.totals.proteinGrams,
                carbGrams: response.updatedAnalysis.totals.carbGrams,
                fatGrams: response.updatedAnalysis.totals.fatGrams,
                fiberGrams: response.updatedAnalysis.totals.fiberGrams
            ),
            chatHistory: chatHistory
        )
    }

    private func applyAIEditResponse(_ response: AIMealEditResponse) {
        title = response.updatedAnalysis.mealTitle ?? title
        calories = String(response.updatedAnalysis.totals.calories)
        protein = MealEditorView.numberString(response.updatedAnalysis.totals.proteinGrams)
        carbs = MealEditorView.numberString(response.updatedAnalysis.totals.carbGrams)
        fat = MealEditorView.numberString(response.updatedAnalysis.totals.fatGrams)
        fiber = MealEditorView.numberString(response.updatedAnalysis.totals.fiberGrams)
    }

    private var currentTotals: NutritionTotals {
        NutritionTotals(
            calories: max(Int(calories.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0, 0),
            proteinGrams: max(Double(protein.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0, 0),
            carbGrams: max(Double(carbs.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0, 0),
            fatGrams: max(Double(fat.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0, 0),
            fiberGrams: max(Double(fiber.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0, 0)
        )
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
                totals: NutritionTotals(calories: 404, proteinGrams: 24, carbGrams: 28, fatGrams: 18, fiberGrams: 4),
                detectedItems: ["Eggs", "Toast"],
                createdAt: .now
            )
        ) { _ in }
    }
}
