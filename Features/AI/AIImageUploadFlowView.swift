import SwiftUI
import UIKit

struct CapturedPhoto: Identifiable {
    let id = UUID()
    let image: UIImage
    let sourceType: UIImagePickerController.SourceType
    let sourceNote: String?
}

struct AIImageUploadFlowView: View {
    private enum UploadState {
        case idle
        case uploading
        case failed(String)
    }

    let capturedPhoto: CapturedPhoto
    let uploader: any AIImageUploading
    let onRetake: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var nutritionStore: NutritionStore

    @State private var prompt = ""
    @State private var uploadState = UploadState.idle
    @FocusState private var isTextFieldFocused: Bool

    private let accentColor = Color(red: 0.35, green: 0.78, blue: 0.48)

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.08, green: 0.08, blue: 0.09)
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 24) {
                        imageCard
                        notesCard
                        uploadButton
                        statusSection
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, 40)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Review")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }

                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        onRetake()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 14, weight: .semibold))
                            Text("Retake")
                                .font(.system(size: 15, weight: .medium, design: .rounded))
                        }
                        .foregroundStyle(.white.opacity(0.7))
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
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
                }
            }
            .toolbarBackground(Color(red: 0.08, green: 0.08, blue: 0.09), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
    }

    // MARK: - Image Card

    private var imageCard: some View {
        VStack(spacing: 0) {
            Image(uiImage: capturedPhoto.image)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 320)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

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

            TextField("Add details like portion size, ingredients...", text: $prompt, axis: .vertical)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(2...5)
                .focused($isTextFieldFocused)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(.white.opacity(0.06))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(.white.opacity(isTextFieldFocused ? 0.2 : 0.08), lineWidth: 1)
                        )
                )
                .tint(accentColor)
        }
        .padding(18)
        .background(cardBackground)
    }

    // MARK: - Upload Button

    private var uploadButton: some View {
        Button {
            beginUpload()
        } label: {
            HStack(spacing: 10) {
                if case .uploading = uploadState {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(0.9)
                } else {
                    Image(systemName: uploadButtonIcon)
                        .font(.system(size: 16, weight: .semibold))
                }

                Text(uploadButtonTitle)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .foregroundStyle(.white)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        isUploading
                            ? accentColor.opacity(0.6)
                            : accentColor
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(isUploading)
    }

    // MARK: - Status Section

    @ViewBuilder
    private var statusSection: some View {
        switch uploadState {
        case .idle, .uploading:
            EmptyView()
        case .failed(let message):
            HStack(alignment: .top, spacing: 14) {
                Circle()
                    .fill(Color(red: 0.95, green: 0.35, blue: 0.35).opacity(0.15))
                    .frame(width: 40, height: 40)
                    .overlay(
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color(red: 0.95, green: 0.35, blue: 0.35))
                    )

                VStack(alignment: .leading, spacing: 4) {
                    Text("Upload failed")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)

                    Text(message)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                }

                Spacer()
            }
            .padding(16)
            .background(cardBackground)
        }
    }

    // MARK: - Helpers

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color.white.opacity(0.05))
    }

    private var isUploading: Bool {
        if case .uploading = uploadState {
            return true
        }
        return false
    }

    private var uploadButtonTitle: String {
        switch uploadState {
        case .idle:
            return "Analyze with AI"
        case .uploading:
            return "Analyzing..."
        case .failed:
            return "Try Again"
        }
    }

    private var uploadButtonIcon: String {
        switch uploadState {
        case .idle:
            return "sparkles"
        case .uploading:
            return "sparkles"
        case .failed:
            return "arrow.clockwise"
        }
    }

    private func beginUpload() {
        do {
            guard let imageData = capturedPhoto.image.jpegData(compressionQuality: 0.85) else {
                throw AIImageUploadError.failedToPrepareImageData
            }

            let request = AIImageUploadRequest(
                imageData: imageData,
                mimeType: "image/jpeg",
                fileName: "capture-\(Int(Date().timeIntervalSince1970)).jpg",
                prompt: normalizedValue(prompt),
                modelHint: nil
            )

            let uploader = uploader
            uploadState = .uploading

            Task {
                do {
                    let response = try await uploader.upload(request)
                    logUploadResponse(response, for: request)

                    await MainActor.run {
                        nutritionStore.addMeal(from: response.analysis, createdAt: response.createdAt)
                        dismiss()
                    }
                } catch {
                    await MainActor.run {
                        uploadState = .failed(error.localizedDescription)
                    }
                }
            }
        } catch {
            uploadState = .failed(error.localizedDescription)
        }
    }

    private func normalizedValue(_ value: String) -> String? {
        let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedValue.isEmpty ? nil : trimmedValue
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
