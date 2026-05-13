import SwiftUI
import PostHog

struct TextMealEntryView: View {
    let analyzer: any AITextAnalyzing
    let onDismiss: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager

    @State private var mealDescription = ""
    @State private var isSubmitting = false
    @FocusState private var isTextFieldFocused: Bool

    private let accentColor = Color(red: 0.35, green: 0.78, blue: 0.48)

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.08, green: 0.08, blue: 0.09)
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 24) {
                        headerCard
                        mealInputCard
                        analyzeButton
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Log Meal")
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
                            .background(
                                Circle()
                                    .fill(.white.opacity(0.1))
                            )
                    }
                    .disabled(isSubmitting)
                }
            }
            .toolbarBackground(Color(red: 0.08, green: 0.08, blue: 0.09), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .onAppear {
                PostHogSDK.shared.capture("meal_text_entry_opened")
                isTextFieldFocused = true
            }
        }
    }

    // MARK: - Header Card

    private var headerCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "text.bubble.fill")
                .font(.system(size: 40, weight: .medium))
                .foregroundStyle(accentColor)

            Text("Describe your meal")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("AI will estimate the nutrition based on your description")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.5))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
        .background(cardBackground)
    }

    // MARK: - Meal Input Card

    private var mealInputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "fork.knife")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accentColor)

                Text("What did you eat?")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
            }

            ZStack(alignment: .topLeading) {
                if mealDescription.isEmpty {
                    Text("e.g., Grilled chicken breast with rice and steamed broccoli, about 6oz of chicken...")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.35))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                }

                TextEditor(text: $mealDescription)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(.white)
                    .scrollContentBackground(.hidden)
                    .focused($isTextFieldFocused)
                    .frame(minHeight: 120, maxHeight: 200)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .tint(accentColor)
            }
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.white.opacity(0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(.white.opacity(isTextFieldFocused ? 0.2 : 0.08), lineWidth: 1)
                    )
            )

            Text("Include portion sizes for more accurate estimates")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.35))
        }
        .padding(18)
        .background(cardBackground)
    }

    // MARK: - Analyze Button

    private var analyzeButton: some View {
        Button {
            beginAnalysis()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 16, weight: .semibold))

                Text(isSubmitting ? "Analyzing..." : "Analyze with AI")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .foregroundStyle(canAnalyze ? .white : .white.opacity(0.4))
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(canAnalyze ? accentColor : accentColor.opacity(0.3))
            )
        }
        .buttonStyle(.plain)
        .disabled(!canAnalyze)
    }

    // MARK: - Helpers

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color.white.opacity(0.05))
    }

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

        // Add pending meal immediately
        let mealID = nutritionStore.addPendingMeal(thumbnail: nil)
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
                        createdAt: response.createdAt,
                        initialChatHistory: initialChatHistory,
                        userId: userId
                    )
                    // PostHog: Track successful text meal analysis
                    PostHogSDK.shared.capture("meal_text_analyzed", properties: [
                        "calories": response.analysis.totals.calories,
                        "protein_grams": Int(response.analysis.totals.proteinGrams),
                        "carb_grams": Int(response.analysis.totals.carbGrams),
                        "fat_grams": Int(response.analysis.totals.fatGrams),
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
        return "I detected \(itemsDescription). Total: \(analysis.totals.calories) kcal, \(Int(analysis.totals.proteinGrams))g protein, \(Int(analysis.totals.carbGrams))g carbs, \(Int(analysis.totals.fatGrams))g fat."
    }
}
