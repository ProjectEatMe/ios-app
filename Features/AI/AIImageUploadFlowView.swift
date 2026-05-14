import SwiftUI
import UIKit
import PostHog

struct CapturedPhoto: Identifiable {
    let id = UUID()
    let image: UIImage
    let sourceType: UIImagePickerController.SourceType
    let sourceNote: String?
}

struct AIImageUploadFlowView: View {
    let capturedPhoto: CapturedPhoto
    let uploader: any AIImageUploading
    let onRetake: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager

    @State private var prompt = ""
    @State private var selectedDate = Date()
    @State private var isSubmitting = false
    @FocusState private var isTextFieldFocused: Bool

    private let accentColor = HomeDashboardStyle.Palette.blue

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    imageCard
                    notesCard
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
                    Text("Review Photo")
                        .font(.system(size: 17, weight: .black, design: .rounded))
                        .foregroundStyle(.white)
                }

                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        onRetake()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 14, weight: .heavy))
                            Text("Retake")
                                .font(.system(size: 15, weight: .black, design: .rounded))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule(style: .continuous).fill(HomeDashboardStyle.Palette.chrome(for: colorScheme)))
                    }
                    .disabled(isSubmitting)
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        PostHogSDK.shared.capture("meal_photo_review_dismissed")
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(HomeDashboardStyle.Palette.chrome(for: colorScheme)))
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
            .safeAreaInset(edge: .bottom) {
                stickyUploadBar
            }
        }
    }

    // MARK: - Image Card

    private var imageCard: some View {
        VStack(spacing: 0) {
            Image(uiImage: capturedPhoto.image)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 300)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
                )
                .shadow(color: HomeDashboardStyle.Shadow.panel(for: colorScheme), radius: 18, x: 0, y: 10)

            if let sourceNote = capturedPhoto.sourceNote {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 12, weight: .medium))

                    Text(sourceNote)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                }
                .foregroundStyle(.white.opacity(0.5))
                .padding(.top, 12)
            }
        }
    }

    // MARK: - Notes Card

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "note.text")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accentColor)

                Text("Notes")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))

                Spacer()

                Text("Optional")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.35))
            }

            ZStack(alignment: .topLeading) {
                if prompt.isEmpty {
                    Text("Add details like portion size, ingredients...")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.52))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                }

                TextEditor(text: $prompt)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(.white)
                    .scrollContentBackground(.hidden)
                    .focused($isTextFieldFocused)
                    .frame(minHeight: 44, maxHeight: 100)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .tint(accentColor)
            }
            .homeDashboardField(cornerRadius: 16, isActive: isTextFieldFocused)
        }
        .padding(18)
        .background(cardBackground)
    }

    // MARK: - Date Card

    private var dateCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "calendar")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accentColor)

                Text("Date")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))

                Spacer()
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

    // MARK: - Upload Button

    private var stickyUploadBar: some View {
        VStack(spacing: 0) {
            uploadButton
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 10)
        }
    }

    private var uploadButton: some View {
        Button {
            beginBackgroundUpload()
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
            .foregroundStyle(.white)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(accentColor)
            )
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
        .disabled(isSubmitting)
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

    private func beginBackgroundUpload() {
        guard !isSubmitting else { return }
        guard let imageData = MealPhotoUploadPreparer.jpegData(for: capturedPhoto.image) else {
            return
        }
        isSubmitting = true

        let request = AIImageUploadRequest(
            imageData: imageData,
            mimeType: "image/jpeg",
            fileName: "capture-\(Int(Date().timeIntervalSince1970)).jpg",
            prompt: normalizedValue(prompt),
            modelHint: nil
        )

        // Add pending meal immediately and get its ID
        let mealID = nutritionStore.addPendingMeal(thumbnail: capturedPhoto.image, date: selectedDate)
        let userId = authManager.currentUserId

        // Dismiss the view right away
        dismiss()

        // Continue upload in background
        let uploader = uploader
        let userPrompt = normalizedValue(prompt)
        Task {
            do {
                let response = try await uploader.upload(request)
                logUploadResponse(response, for: request)

                // Build initial chat history
                let userMessage = ChatMessage(
                    role: .user,
                    content: userPrompt ?? "Photo uploaded",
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
                    // Remember this meal for future lookups
                    let mealTitle = response.analysis.mealTitle ?? response.analysis.items.map(\.name).joined(separator: ", ")
                    MealMemoryService.shared.remember(
                        title: mealTitle,
                        calories: response.analysis.totals.calories,
                        proteinGrams: response.analysis.totals.proteinGrams,
                        carbGrams: response.analysis.totals.carbGrams,
                        fatGrams: response.analysis.totals.fatGrams
                    )

                    // PostHog: Track successful photo meal analysis
                    PostHogSDK.shared.capture("meal_photo_analyzed", properties: [
                        "calories": response.analysis.totals.calories,
                        "protein_grams": Int(response.analysis.totals.proteinGrams),
                        "carb_grams": Int(response.analysis.totals.carbGrams),
                        "fat_grams": Int(response.analysis.totals.fatGrams),
                        "has_user_prompt": userPrompt != nil,
                        "items_detected": response.analysis.items.count,
                    ])
                }
            } catch {
                AIAnalysisDebugLogger.logFailure(
                    source: "photo",
                    error: error,
                    context: [
                        "fileName": request.fileName,
                        "mimeType": request.mimeType,
                        "uploadedByteCount": String(request.imageData.count),
                        "hasUserPrompt": String(userPrompt != nil)
                    ]
                )
                await MainActor.run {
                    // PostHog: Track failed photo meal analysis
                    PostHogSDK.shared.capture("meal_photo_analysis_failed", properties: [
                        "error": error.localizedDescription,
                    ])
                    AnalyticsService.trackError(category: .aiAnalysis, error: error, context: [
                        "analysis_type": "photo"
                    ])
                    nutritionStore.failPendingMeal(id: mealID, error: error.localizedDescription)
                }
            }
        }
    }

    private func normalizedValue(_ value: String) -> String? {
        let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedValue.isEmpty ? nil : trimmedValue
    }

    private func buildAssistantSummary(from analysis: MealAnalysis) -> String {
        let itemsList = analysis.items.map { "\($0.name) (\($0.calories) kcal)" }
        let itemsDescription = itemsList.isEmpty ? "your meal" : itemsList.joined(separator: ", ")
        return "I detected \(itemsDescription). Total: \(analysis.totals.calories) kcal, \(Int(analysis.totals.proteinGrams))g protein, \(Int(analysis.totals.carbGrams))g carbs, \(Int(analysis.totals.fatGrams))g fat."
    }

    private func logUploadResponse(_ response: AIImageUploadResponse, for request: AIImageUploadRequest) {
        print(
            """
            [AIImageUpload] Completed upload
            requestID: \(response.requestID)
            status: \(response.statusMessage)
            model: \(response.modelName)
            endpoint: \(response.endpointSummary)
            bytes: \(response.uploadedByteCount)
            prompt: \(request.prompt ?? "<none>")
            createdAt: \(response.createdAt)
            mealTitle: \(response.analysis.mealTitle ?? "<none>")
            totals: kcal=\(response.analysis.totals.calories), protein=\(response.analysis.totals.proteinGrams), carbs=\(response.analysis.totals.carbGrams), fat=\(response.analysis.totals.fatGrams)
            responseText:
            \(response.responseText ?? "<none>")
            """
        )
    }
}

enum MealPhotoUploadPreparer {
    static let maxUploadByteCount = 1_250_000

    private static let maxPixelDimensions: [CGFloat] = [1_280, 1_024, 896]
    private static let compressionQualities: [CGFloat] = [0.76, 0.68, 0.6, 0.52]

    static func jpegData(for image: UIImage) -> Data? {
        var smallestData: Data?

        for maxPixelDimension in maxPixelDimensions {
            let uploadImage = image.resizedToFit(maxPixelDimension: maxPixelDimension)

            for compressionQuality in compressionQualities {
                guard let data = uploadImage.jpegData(compressionQuality: compressionQuality) else {
                    continue
                }

                if data.count <= maxUploadByteCount {
                    return data
                }

                if smallestData.map({ data.count < $0.count }) ?? true {
                    smallestData = data
                }
            }
        }

        return smallestData
    }
}

private extension UIImage {
    func resizedToFit(maxPixelDimension: CGFloat) -> UIImage {
        let sizeInPixels = pixelSize
        let longestSide = max(sizeInPixels.width, sizeInPixels.height)

        guard longestSide > maxPixelDimension, longestSide > 0 else {
            return self
        }

        let scaleFactor = maxPixelDimension / longestSide
        let targetSize = CGSize(
            width: max(1, (sizeInPixels.width * scaleFactor).rounded()),
            height: max(1, (sizeInPixels.height * scaleFactor).rounded())
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true

        return UIGraphicsImageRenderer(size: targetSize, format: format).image { context in
            let rect = CGRect(origin: .zero, size: targetSize)
            UIColor.white.setFill()
            context.fill(rect)
            draw(in: rect)
        }
    }

    private var pixelSize: CGSize {
        return CGSize(width: size.width * scale, height: size.height * scale)
    }
}
