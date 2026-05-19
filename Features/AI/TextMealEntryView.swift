import SwiftUI
import PostHog

struct TextMealEntryView: View {
    let analyzer: any AITextAnalyzing
    let onDismiss: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager

    @State private var mealDescription = ""
    @State private var selectedDate = Date()
    @State private var isSubmitting = false
    @FocusState private var isTextFieldFocused: Bool

    private let accentColor = HomeDashboardStyle.Palette.blue

    init(analyzer: any AITextAnalyzing, initialDate: Date = Date(), onDismiss: @escaping () -> Void) {
        self.analyzer = analyzer
        self.onDismiss = onDismiss
        _selectedDate = State(initialValue: MealEntryDateSelection.clampedNormalized(initialDate))
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    mealInputSection
                    MealEntryDateCard(selectedDate: $selectedDate, accentColor: accentColor)
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .homeDashboardScreenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Describe Meal")
                        .font(.system(size: 17, weight: .black, design: .rounded))
                        .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                }

                ToolbarItem(placement: .topBarLeading) {
                    HomeDashboardCloseButton {
                        dismiss()
                        onDismiss()
                    }
                    .disabled(isSubmitting)
                }

                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        isTextFieldFocused = false
                    }
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(accentColor)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .onAppear {
                PostHogSDK.shared.capture("meal_text_entry_opened")
                isTextFieldFocused = true
            }
        }
    }

    // MARK: - Meal Input

    private var mealInputSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack(alignment: .topLeading) {
                if mealDescription.isEmpty {
                    Text("What did you eat? Add foods and portions...")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(HomeDashboardStyle.Palette.tertiaryText(for: colorScheme))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 16)
                }

                TextEditor(text: $mealDescription)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                    .scrollContentBackground(.hidden)
                    .focused($isTextFieldFocused)
                    .frame(minHeight: 165, maxHeight: 210)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .tint(accentColor)
            }
            .homeDashboardField(cornerRadius: 18, isActive: isTextFieldFocused)

            analyzeButton
        }
    }

    // MARK: - Analyze Button

    private var analyzeButton: some View {
        Button {
            beginAnalysis()
        } label: {
            HStack(spacing: 10) {
                if isSubmitting {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 16, weight: .heavy))
                }

                Text(isSubmitting ? "Analyzing..." : "Analyze with AI")
                    .font(.system(size: 18, weight: .black, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .foregroundStyle(canAnalyze ? .white : .white.opacity(0.55))
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(canAnalyze ? accentColor : HomeDashboardStyle.Palette.chrome(for: colorScheme))
            )
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
        .disabled(!canAnalyze)
    }

    // MARK: - Helpers

    private var canAnalyze: Bool {
        !isSubmitting && !mealDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func beginAnalysis() {
        let description = mealDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isSubmitting, !description.isEmpty else { return }
        isSubmitting = true

        let request = AITextAnalysisRequest(
            mealDescription: description,
            modelHint: nil
        )

        let targetDate = MealEntryDateSelection.clampedNormalized(selectedDate)

        // Add pending meal immediately
        let mealID = nutritionStore.addPendingMeal(thumbnail: nil, date: targetDate)
        let userId = authManager.currentUserId

        // Dismiss the view right away
        dismiss()
        onDismiss()

        // Continue analysis in background
        let analyzer = analyzer
        Task {
            do {
                let response = try await analyzer.analyze(request)
                AIAnalysisDebugLogger.logSuccess(
                    source: "text",
                    requestID: response.requestID,
                    statusMessage: response.statusMessage,
                    modelName: response.modelName,
                    createdAt: response.createdAt,
                    analysis: response.analysis,
                    responseText: response.responseText,
                    context: [
                        "descriptionLength": String(description.count)
                    ]
                )

                // Build initial chat history
                let userMessage = ChatMessage(
                    role: .user,
                    content: description,
                    timestamp: response.createdAt
                )

                let assistantSummary = buildAssistantSummary(from: response.analysis)
                let assistantMessage = ChatMessage(
                    role: .assistant,
                    content: assistantSummary,
                    timestamp: response.createdAt
                )

                let initialChatHistory = [userMessage, assistantMessage]

                await MainActor.run {
                    nutritionStore.completePendingMeal(
                        id: mealID,
                        analysis: response.analysis,
                        createdAt: targetDate,
                        initialChatHistory: initialChatHistory,
                        userId: userId
                    )
                    // PostHog: Track successful text meal analysis
                    PostHogSDK.shared.capture("meal_text_analyzed", properties: [
                        "calories": response.analysis.totals.calories,
                        "protein_grams": Int(response.analysis.totals.proteinGrams),
                        "carb_grams": Int(response.analysis.totals.carbGrams),
                        "fat_grams": Int(response.analysis.totals.fatGrams),
                        "fiber_grams": Int(response.analysis.totals.fiberGrams),
                        "items_detected": response.analysis.items.count,
                    ])
                }
            } catch {
                AIAnalysisDebugLogger.logFailure(
                    source: "text",
                    error: error,
                    context: [
                        "descriptionLength": String(description.count)
                    ]
                )
                await MainActor.run {
                    // PostHog: Track failed text meal analysis
                    PostHogSDK.shared.capture("meal_text_analysis_failed", properties: [
                        "error": error.localizedDescription,
                    ])
                    AnalyticsService.trackError(category: .aiAnalysis, error: error, context: [
                        "analysis_type": "text"
                    ])
                    nutritionStore.failPendingMeal(id: mealID, error: error.localizedDescription)
                }
            }
        }
    }

    private func buildAssistantSummary(from analysis: MealAnalysis) -> String {
        let itemsList = analysis.items.map { "\($0.name) (\($0.calories) kcal)" }
        let itemsDescription = itemsList.isEmpty ? "your meal" : itemsList.joined(separator: ", ")
        return "I detected \(itemsDescription). Total: \(analysis.totals.calories) kcal, \(Int(analysis.totals.proteinGrams))g protein, \(Int(analysis.totals.carbGrams))g carbs, \(Int(analysis.totals.fatGrams))g fat, \(Int(analysis.totals.fiberGrams))g fiber."
    }
}
