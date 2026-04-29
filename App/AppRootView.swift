import SwiftUI
import UIKit

private struct CaptureSession: Identifiable {
    let id = UUID()
    let sourceType: UIImagePickerController.SourceType
    let sourceNote: String?
}

private struct UserAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

struct AppRootView: View {
    @StateObject private var nutritionStore = NutritionStore()
    @State private var captureSession: CaptureSession?
    @State private var pendingCapturedPhoto: CapturedPhoto?
    @State private var capturedPhoto: CapturedPhoto?
    @State private var pendingRetakeSession: CaptureSession?
    @State private var userAlert: UserAlert?
    @State private var showTextMealEntry = false

    private let uploader: OpenAIImageUploader = OpenAIImageUploader()

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottomTrailing) {
                MainTabView()
                    .tint(Color("AccentColor"))
                    .environmentObject(nutritionStore)

                FloatingActionMenu(bottomInset: proxy.safeAreaInsets.bottom) { action in
                    handleActionSelection(action)
                }
            }
        }
        .fullScreenCover(item: $captureSession, onDismiss: presentPendingCaptureIfNeeded) { session in
            Group {
                if session.sourceType == .camera {
                    CameraCaptureView { image in
                        completeCapture(with: image, for: session)
                    }
                } else {
                    PhotoLibraryCaptureView { image in
                        completeCapture(with: image, for: session)
                    }
                }
            }
            .ignoresSafeArea()
        }
        .sheet(item: $capturedPhoto, onDismiss: restartRetakeIfNeeded) { photo in
            AIImageUploadFlowView(capturedPhoto: photo, uploader: uploader) {
                pendingRetakeSession = CaptureSession(
                    sourceType: photo.sourceType,
                    sourceNote: photo.sourceNote
                )
                capturedPhoto = nil
            }
            .environmentObject(nutritionStore)
        }
        .alert(item: $userAlert) { alert in
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text("OK"))
            )
        }
        .sheet(isPresented: $showTextMealEntry) {
            TextMealEntryView(analyzer: uploader) {
                // onDismiss callback - nothing extra needed
            }
            .environmentObject(nutritionStore)
        }
    }

    private func handleActionSelection(_ action: FloatingActionMenuAction) {
        switch action {
        case .camera:
            startCameraFlow()
        case .note:
            showTextMealEntry = true
        case .microphone:
            userAlert = UserAlert(
                title: "\(action.accessibilityLabel) not wired yet",
                message: "The \(action.accessibilityLabel.lowercased()) action still needs its own flow."
            )
        }
    }

    private func startCameraFlow() {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            captureSession = CaptureSession(sourceType: .camera, sourceNote: nil)
            return
        }

        if UIImagePickerController.isSourceTypeAvailable(.photoLibrary) {
            captureSession = CaptureSession(
                sourceType: .photoLibrary,
                sourceNote: "Camera is unavailable here, so the app is using your photo library as a development fallback."
            )
            return
        }

        userAlert = UserAlert(
            title: "Camera unavailable",
            message: "This device does not have a usable camera or photo library source."
        )
    }

    private func presentPendingCaptureIfNeeded() {
        guard let pendingCapturedPhoto else {
            return
        }

        capturedPhoto = pendingCapturedPhoto
        self.pendingCapturedPhoto = nil
    }

    private func restartRetakeIfNeeded() {
        guard let pendingRetakeSession else {
            return
        }

        captureSession = pendingRetakeSession
        self.pendingRetakeSession = nil
    }

    private func completeCapture(with image: UIImage?, for session: CaptureSession) {
        if let image {
            pendingCapturedPhoto = CapturedPhoto(
                image: image,
                sourceType: session.sourceType,
                sourceNote: session.sourceNote
            )
        }

        captureSession = nil
    }
}

struct AppRootView_Previews: PreviewProvider {
    static var previews: some View {
        AppRootView()
    }
}
