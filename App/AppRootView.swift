import SwiftUI
import UIKit
import PostHog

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

private struct MealLoggingContext {
    var targetDate: Date
    var source: String
    var showsWeightAction: Bool

    static var today: MealLoggingContext {
        MealLoggingContext(targetDate: Date(), source: "global_add", showsWeightAction: true)
    }

    var normalizedTargetDate: Date {
        Calendar.current.startOfDay(for: targetDate)
    }
}

struct AppRootView: View {
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var nutritionStore = NutritionStore()
    @State private var captureSession: CaptureSession?
    @State private var pendingCapturedPhoto: CapturedPhoto?
    @State private var capturedPhoto: CapturedPhoto?
    @State private var pendingRetakeSession: CaptureSession?
    @State private var userAlert: UserAlert?
    @State private var showTextMealEntry = false
    @State private var showAudioMealEntry = false
    @State private var showWeightEntry = false
    @State private var showBarcodeScanner = false
    @State private var showManualMealEntry = false
    @State private var isLoadingInitialData = false
    @State private var mealLoggingContext = MealLoggingContext.today

    private let uploader = SupabaseMealService()

    @State private var showActionMenu = false

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottomTrailing) {
                MainTabView(
                    onAddTapped: {
                        if showActionMenu {
                            showActionMenu = false
                        } else {
                            presentMealActionMenu(
                                targetDate: Date(),
                                source: "tab_bar_add",
                                showsWeightAction: true
                            )
                        }
                    },
                    onLogMealForDate: { date in
                        presentMealActionMenu(
                            targetDate: date,
                            source: "stats_day_detail",
                            showsWeightAction: false
                        )
                    },
                    onCameraTapped: {
                        mealLoggingContext = MealLoggingContext(targetDate: Date(), source: "log_first_meal_pill", showsWeightAction: true)
                        trackMealEntryMethodSelected("camera")
                        startCameraFlow()
                    }
                )
                .tint(Color("AccentColor"))
                .environmentObject(nutritionStore)

                // Expanding action menu overlay
                AddMealMenuOverlay(
                    isExpanded: $showActionMenu,
                    bottomInset: proxy.safeAreaInsets.bottom,
                    showsWeightAction: mealLoggingContext.showsWeightAction,
                    onCameraTapped: {
                        trackMealEntryMethodSelected("camera")
                        showActionMenu = false
                        startCameraFlow()
                    },
                    onMicrophoneTapped: {
                        trackMealEntryMethodSelected("voice")
                        showActionMenu = false
                        showAudioMealEntry = true
                    },
                    onNoteTapped: {
                        trackMealEntryMethodSelected("text")
                        showActionMenu = false
                        showTextMealEntry = true
                    },
                    onManualTapped: {
                        trackMealEntryMethodSelected("manual")
                        showActionMenu = false
                        showManualMealEntry = true
                    },
                    onScaleTapped: {
                        trackMealEntryMethodSelected("weight")
                        showActionMenu = false
                        showWeightEntry = true
                    }
                )
            }
        }
        .fullScreenCover(item: $captureSession, onDismiss: presentPendingCaptureIfNeeded) { session in
            Group {
                if session.sourceType == .camera {
                    CameraCaptureView(
                        onComplete: { image in
                            completeCapture(with: image, for: session)
                        },
                        onBarcodeTapped: {
                            PostHogSDK.shared.capture("meal_entry_method_selected", properties: ["method": "barcode", "source": "camera_view"])
                            captureSession = nil
                            showBarcodeScanner = true
                        }
                    )
                } else {
                    PhotoLibraryCaptureView { image in
                        completeCapture(with: image, for: session)
                    }
                }
            }
            .ignoresSafeArea()
        }
        .sheet(item: $capturedPhoto, onDismiss: restartRetakeIfNeeded) { photo in
            AIImageUploadFlowView(
                capturedPhoto: photo,
                uploader: uploader,
                initialDate: mealLoggingContext.normalizedTargetDate
            ) {
                pendingRetakeSession = CaptureSession(
                    sourceType: photo.sourceType,
                    sourceNote: photo.sourceNote
                )
                capturedPhoto = nil
            }
            .environmentObject(nutritionStore)
            .environmentObject(authManager)
        }
        .alert(item: $userAlert) { alert in
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text("OK"))
            )
        }
        .sheet(isPresented: $showTextMealEntry) {
            TextMealEntryView(analyzer: uploader, initialDate: mealLoggingContext.normalizedTargetDate) {
                // onDismiss callback - nothing extra needed
            }
            .environmentObject(nutritionStore)
            .environmentObject(authManager)
        }
        .sheet(isPresented: $showAudioMealEntry) {
            AudioMealEntryView(analyzer: uploader, initialDate: mealLoggingContext.normalizedTargetDate) {
                // onDismiss callback - nothing extra needed
            }
            .environmentObject(nutritionStore)
            .environmentObject(authManager)
        }
        .sheet(isPresented: $showBarcodeScanner) {
            BarcodeScannerView(initialDate: mealLoggingContext.normalizedTargetDate)
                .environmentObject(nutritionStore)
                .environmentObject(authManager)
        }
        .sheet(isPresented: $showManualMealEntry) {
            ManualMealEntryView(initialDate: mealLoggingContext.normalizedTargetDate) {
                // onDismiss callback
            }
            .environmentObject(nutritionStore)
            .environmentObject(authManager)
        }
        .sheet(isPresented: $showWeightEntry) {
            WeightEntryView {
                // onDismiss callback - nothing extra needed
            }
            .environmentObject(nutritionStore)
            .environmentObject(authManager)
        }
        .task(id: authManager.currentUserId) {
            await loadInitialData()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task {
                await loadInitialData()
                // Refresh HealthKit data when app becomes active
                if nutritionStore.healthKitEnabled {
                    await nutritionStore.updateActivityAdjustment()
                }
            }
        }
        .onChange(of: showActionMenu) { _, isOpen in
            if isOpen {
                PostHogSDK.shared.capture("meal_add_menu_opened", properties: [
                    "source": mealLoggingContext.source,
                    "target_date": DatabaseDateCoding.string(from: mealLoggingContext.normalizedTargetDate),
                    "shows_weight_action": mealLoggingContext.showsWeightAction
                ])
            }
        }
    }

    private func loadInitialData() async {
        guard let userId = authManager.currentUserId, !isLoadingInitialData else {
            return
        }
        isLoadingInitialData = true
        defer { isLoadingInitialData = false }

        // Preload all data (meals, profile, goals) in parallel for instant UI
        await nutritionStore.loadAllData(userId: userId)
    }

    private func presentMealActionMenu(targetDate: Date, source: String, showsWeightAction: Bool) {
        mealLoggingContext = MealLoggingContext(
            targetDate: targetDate,
            source: source,
            showsWeightAction: showsWeightAction
        )
        showActionMenu = true
    }

    private func trackMealEntryMethodSelected(_ method: String) {
        PostHogSDK.shared.capture("meal_entry_method_selected", properties: [
            "method": method,
            "source": mealLoggingContext.source,
            "target_date": DatabaseDateCoding.string(from: mealLoggingContext.normalizedTargetDate)
        ])
    }

    private func startCameraFlow() {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            PostHogSDK.shared.capture("meal_photo_capture_started", properties: ["source_type": "camera"])
            captureSession = CaptureSession(sourceType: .camera, sourceNote: nil)
            return
        }

        if UIImagePickerController.isSourceTypeAvailable(.photoLibrary) {
            PostHogSDK.shared.capture("meal_photo_capture_started", properties: ["source_type": "photo_library"])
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
            PostHogSDK.shared.capture("meal_photo_captured")
            pendingCapturedPhoto = CapturedPhoto(
                image: image,
                sourceType: session.sourceType,
                sourceNote: session.sourceNote
            )
        } else {
            PostHogSDK.shared.capture("meal_photo_capture_cancelled")
        }

        captureSession = nil
    }
}

struct AppRootView_Previews: PreviewProvider {
    static var previews: some View {
        AppRootView()
    }
}
