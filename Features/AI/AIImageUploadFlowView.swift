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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Image(uiImage: capturedPhoto.image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                    if let sourceNote = capturedPhoto.sourceNote {
                        Text(sourceNote)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("Notes")
                            .font(.headline)

                        TextField("Add aditional information", text: $prompt, axis: .vertical)
                            .lineLimit(2...4)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color.white.opacity(0.08))
                            )
                    }

                    Button {
                        beginUpload()
                    } label: {
                        HStack {
                            if case .uploading = uploadState {
                                ProgressView()
                                    .tint(.black)
                            }

                            Text(uploadButtonTitle)
                                .fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .foregroundStyle(.black)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(.white)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isUploading)

                    statusSection

                }
                .padding(20)
            }
            .background(Color.black.opacity(0.96).ignoresSafeArea())
            .navigationTitle("Upload")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Retake") {
                        onRetake()
                    }
                }

            }
        }
    }

    @ViewBuilder
    private var statusSection: some View {
        switch uploadState {
        case .idle:
            EmptyView()
        case .uploading:
            EmptyView()
        case .failed(let message):
            VStack(alignment: .leading, spacing: 8) {
                Text("Upload failed")
                    .font(.headline)
                Text(message)
            }
            .font(.footnote)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.red.opacity(0.18))
            )
        }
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
            return "Upload to AI"
        case .uploading:
            return "Uploading..."
        case .failed:
            return "Retry Upload"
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
