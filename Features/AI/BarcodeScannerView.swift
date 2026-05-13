import SwiftUI
import AVFoundation
import PostHog

struct BarcodeScannerView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager

    @State private var scannedBarcode: String?
    @State private var product: OpenFoodFactsProduct?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var servings: Double = 1.0

    private let accentColor = Color(red: 0.35, green: 0.78, blue: 0.48)

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.08, green: 0.08, blue: 0.09)
                    .ignoresSafeArea()

                if let product {
                    productResultView(product)
                } else {
                    scannerView
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(product != nil ? "Scanned Product" : "Scan Barcode")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }

                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        if product != nil {
                            product = nil
                            scannedBarcode = nil
                            errorMessage = nil
                        } else {
                            dismiss()
                        }
                    } label: {
                        if product != nil {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.left")
                                    .font(.system(size: 14, weight: .semibold))
                                Text("Rescan")
                                    .font(.system(size: 15, weight: .medium, design: .rounded))
                            }
                            .foregroundStyle(.white.opacity(0.7))
                        } else {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.5))
                                .padding(8)
                                .background(Circle().fill(.white.opacity(0.1)))
                        }
                    }
                }
            }
            .toolbarBackground(Color(red: 0.08, green: 0.08, blue: 0.09), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
    }

    // MARK: - Scanner View

    private var scannerView: some View {
        VStack(spacing: 24) {
            Spacer()

            BarcodeCameraPreview { barcode in
                guard scannedBarcode == nil, !isLoading else { return }
                scannedBarcode = barcode
                lookupBarcode(barcode)
            }
            .frame(height: 300)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(accentColor.opacity(0.5), lineWidth: 2)
            )
            .padding(.horizontal, 20)

            if isLoading {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(accentColor)
                    Text("Looking up product...")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                }
            } else if let errorMessage {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.orange)

                    Text(errorMessage)
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)

                    Button("Scan Again") {
                        scannedBarcode = nil
                        self.errorMessage = nil
                    }
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(accentColor)
                    .padding(.top, 4)
                }
                .padding(.horizontal, 40)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "barcode.viewfinder")
                        .font(.system(size: 40, weight: .medium))
                        .foregroundStyle(accentColor)

                    Text("Point your camera at a barcode")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }

            Spacer()
        }
    }

    // MARK: - Product Result View

    private func productResultView(_ product: OpenFoodFactsProduct) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 20) {
                productInfoCard(product)
                servingsCard
                nutritionSummaryCard(product)
                logButton(product)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
    }

    private func productInfoCard(_ product: OpenFoodFactsProduct) -> some View {
        VStack(spacing: 12) {
            if let imageUrl = product.imageUrl, let url = URL(string: imageUrl) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFit()
                            .frame(maxHeight: 160)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    default:
                        EmptyView()
                    }
                }
            }

            Text(product.name)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)

            if let brands = product.brands, !brands.isEmpty {
                Text(brands)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.5))
            }

            if let servingSize = product.servingSize, !servingSize.isEmpty {
                Text("Serving: \(servingSize)")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.4))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(cardBackground)
    }

    private var servingsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Number of Servings")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))

                Spacer()

                Text(servings == floor(servings) ? "\(Int(servings))" : String(format: "%.1f", servings))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(accentColor)
            }

            Stepper("", value: $servings, in: 0.5...10, step: 0.5)
                .labelsHidden()
                .tint(accentColor)
        }
        .padding(18)
        .background(cardBackground)
    }

    private func nutritionSummaryCard(_ product: OpenFoodFactsProduct) -> some View {
        let cal = Int(Double(product.calories) * servings)
        let prot = product.proteinGrams * servings
        let carb = product.carbGrams * servings
        let f = product.fatGrams * servings

        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accentColor)

                Text("Nutrition")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
            }

            HStack(spacing: 0) {
                nutrientColumn(value: "\(cal)", label: "kcal", color: Color(red: 0.95, green: 0.45, blue: 0.35))
                nutrientColumn(value: "\(Int(prot.rounded()))", label: "protein", color: Color(red: 0.95, green: 0.62, blue: 0.22))
                nutrientColumn(value: "\(Int(carb.rounded()))", label: "carbs", color: Color(red: 0.35, green: 0.55, blue: 0.95))
                nutrientColumn(value: "\(Int(f.rounded()))", label: "fat", color: Color(red: 0.85, green: 0.35, blue: 0.45))
            }
        }
        .padding(18)
        .background(cardBackground)
    }

    private func nutrientColumn(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text(label)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
    }

    private func logButton(_ product: OpenFoodFactsProduct) -> some View {
        Button {
            logScannedProduct(product)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 16, weight: .semibold))

                Text("Log Meal")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .foregroundStyle(.white)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(accentColor)
            )
        }
        .buttonStyle(.plain)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color.white.opacity(0.05))
    }

    // MARK: - Actions

    private func lookupBarcode(_ barcode: String) {
        isLoading = true
        errorMessage = nil

        Task {
            do {
                let result = try await OpenFoodFactsService.shared.fetchProduct(barcode: barcode)

                // Check meal memory first
                if let remembered = MealMemoryService.shared.recall(barcode: barcode) {
                    await MainActor.run {
                        self.product = OpenFoodFactsProduct(
                            barcode: barcode,
                            name: remembered.title,
                            brands: result.brands,
                            servingSize: result.servingSize,
                            calories: remembered.calories,
                            proteinGrams: remembered.proteinGrams,
                            carbGrams: remembered.carbGrams,
                            fatGrams: remembered.fatGrams,
                            imageUrl: result.imageUrl
                        )
                        isLoading = false
                    }
                } else {
                    await MainActor.run {
                        self.product = result
                        isLoading = false
                    }
                }

                PostHogSDK.shared.capture("barcode_scanned", properties: [
                    "barcode": barcode,
                    "product_found": true,
                    "product_name": result.name,
                ])
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    isLoading = false
                    scannedBarcode = nil
                }

                PostHogSDK.shared.capture("barcode_scan_failed", properties: [
                    "barcode": barcode,
                    "error": error.localizedDescription,
                ])
            }
        }
    }

    private func logScannedProduct(_ product: OpenFoodFactsProduct) {
        let cal = Int(Double(product.calories) * servings)
        let prot = product.proteinGrams * servings
        let carb = product.carbGrams * servings
        let f = product.fatGrams * servings

        let displayName = [product.name, product.brands].compactMap { $0 }.joined(separator: " - ")

        let meal = Meal(
            title: displayName,
            summary: product.servingSize.map { "Serving: \($0)" } ?? "",
            totals: NutritionTotals(
                calories: cal,
                proteinGrams: prot,
                carbGrams: carb,
                fatGrams: f
            ),
            detectedItems: [product.name],
            createdAt: Date()
        )

        nutritionStore.meals.insert(meal, at: 0)
        nutritionStore.recalculateTotals()

        // Persist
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
                    print("Failed to persist barcode meal: \(error)")
                }
            }
        }

        // Save to meal memory
        MealMemoryService.shared.remember(
            title: displayName,
            calories: cal,
            proteinGrams: prot,
            carbGrams: carb,
            fatGrams: f,
            barcode: product.barcode
        )

        PostHogSDK.shared.capture("meal_barcode_logged", properties: [
            "barcode": product.barcode,
            "calories": cal,
            "servings": servings,
        ])

        dismiss()
    }
}

// MARK: - AVFoundation Barcode Camera

struct BarcodeCameraPreview: UIViewRepresentable {
    let onBarcodeDetected: (String) -> Void

    func makeUIView(context: Context) -> BarcodeCameraUIView {
        let view = BarcodeCameraUIView()
        view.onBarcodeDetected = onBarcodeDetected
        return view
    }

    func updateUIView(_ uiView: BarcodeCameraUIView, context: Context) {}
}

class BarcodeCameraUIView: UIView {
    var onBarcodeDetected: ((String) -> Void)?
    private var captureSession: AVCaptureSession?
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var hasDetected = false
    private let metadataDelegate = BarcodeMetadataDelegate()

    override func layoutSubviews() {
        super.layoutSubviews()
        previewLayer?.frame = bounds
        if captureSession == nil { setupCamera() }
    }

    private func setupCamera() {
        let session = AVCaptureSession()

        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device) else { return }

        if session.canAddInput(input) { session.addInput(input) }

        let output = AVCaptureMetadataOutput()
        if session.canAddOutput(output) {
            session.addOutput(output)
            metadataDelegate.onDetected = { [weak self] barcode in
                guard let self, !self.hasDetected else { return }
                self.hasDetected = true
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                self.onBarcodeDetected?(barcode)
            }
            output.setMetadataObjectsDelegate(metadataDelegate, queue: .main)
            output.metadataObjectTypes = [.ean8, .ean13, .upce, .code128, .code39, .code93, .itf14]
        }

        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = bounds
        layer.addSublayer(preview)

        self.captureSession = session
        self.previewLayer = preview

        DispatchQueue.global(qos: .userInitiated).async {
            session.startRunning()
        }
    }
}

class BarcodeMetadataDelegate: NSObject, AVCaptureMetadataOutputObjectsDelegate {
    var onDetected: ((String) -> Void)?

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard let metadata = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let barcode = metadata.stringValue else { return }
        onDetected?(barcode)
    }
}
