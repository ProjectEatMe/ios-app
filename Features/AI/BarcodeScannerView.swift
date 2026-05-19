import SwiftUI
@preconcurrency import AVFoundation
import PostHog

struct BarcodeScannerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager

    @State private var selectedDate = Date()
    @State private var scannedBarcode: String?
    @State private var product: OpenFoodFactsProduct?
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var servings: Double = 1.0
    @State private var servingsText: String = "1"
    @State private var weightGramsText: String = ""
    @FocusState private var servingsFieldFocused: Bool
    @FocusState private var weightFieldFocused: Bool

    private let accentColor = HomeDashboardStyle.Palette.carbs

    init(initialDate: Date = Date()) {
        _selectedDate = State(initialValue: MealEntryDateSelection.clampedNormalized(initialDate))
    }

    var body: some View {
        NavigationStack {
            ZStack {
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
                        .font(.system(size: 17, weight: .black, design: .rounded))
                        .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                }

                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        if product != nil {
                            product = nil
                            scannedBarcode = nil
                            errorMessage = nil
                            servings = 1.0
                            servingsText = "1"
                            weightGramsText = ""
                        } else {
                            dismiss()
                        }
                    } label: {
                        if product != nil {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.left")
                                    .font(.system(size: 14, weight: .heavy))
                                Text("Rescan")
                                    .font(.system(size: 15, weight: .black, design: .rounded))
                            }
                            .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule(style: .continuous).fill(HomeDashboardStyle.Palette.chrome(for: colorScheme)))
                        } else {
                            Image(systemName: "xmark")
                                .font(.system(size: 15, weight: .heavy))
                                .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                                .frame(width: 34, height: 34)
                                .contentShape(Rectangle())
                        }
                    }
                    .buttonStyle(.plain)
                }

                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        servingsFieldFocused = false
                        weightFieldFocused = false
                    }
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(accentColor)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .homeDashboardScreenBackground()
            .safeAreaInset(edge: .bottom) {
                if let product {
                    stickyLogBar(product)
                }
            }
        }
    }

    // MARK: - Scanner View

    private var scannerView: some View {
        VStack(spacing: 18) {
            HStack(spacing: 12) {
                HomeDashboardIconBadge(
                    systemName: "barcode.viewfinder",
                    color: accentColor,
                    size: 46,
                    symbolSize: 18
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text("Scan barcode")
                        .font(.system(size: 26, weight: .black, design: .rounded))
                        .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                        .lineLimit(1)
                        .minimumScaleFactor(0.82)

                    Text("Packaged foods")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)

            BarcodeCameraPreview { barcode in
                guard scannedBarcode == nil, !isLoading else { return }
                scannedBarcode = barcode
                lookupBarcode(barcode)
            }
            .frame(height: 340)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1.5)
            )
            .shadow(color: HomeDashboardStyle.Shadow.panel(for: colorScheme), radius: 18, x: 0, y: 10)
            .padding(.horizontal, 20)

            if isLoading {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(accentColor)
                    Text("Looking up product...")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))
                }
            } else if let errorMessage {
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(HomeDashboardStyle.Palette.orange)

                    Text(errorMessage)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))
                        .multilineTextAlignment(.center)

                    Button("Scan Again") {
                        scannedBarcode = nil
                        self.errorMessage = nil
                    }
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Capsule(style: .continuous).fill(accentColor))
                }
                .padding(.horizontal, 40)
            } else {
                HomeDashboardStatusPill(
                    text: "Point camera at barcode",
                    systemImage: "viewfinder",
                    color: accentColor
                )
            }

            Spacer()
        }
    }

    // MARK: - Product Result View

    private func productResultView(_ product: OpenFoodFactsProduct) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 20) {
                productInfoCard(product)
                servingsCard(product)
                MealEntryDateCard(selectedDate: $selectedDate, accentColor: accentColor)
                nutritionSummaryCard(product)
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 100)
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
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    default:
                        EmptyView()
                    }
                }
            }

            Text(product.name)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                .multilineTextAlignment(.center)

            if let brands = product.brands, !brands.isEmpty {
                Text(brands)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))
            }

            if let servingSize = product.servingSize, !servingSize.isEmpty {
                Text("Serving: \(servingSize)")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.tertiaryText(for: colorScheme))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(cardBackground)
    }

    private func servingsCard(_ product: OpenFoodFactsProduct) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            // Number of Servings
            VStack(alignment: .leading, spacing: 8) {
                Text("Number of Servings")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))

                TextField("1", text: $servingsText)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .homeDashboardField(cornerRadius: 14, isActive: servingsFieldFocused)
                    .focused($servingsFieldFocused)
                    .onChange(of: servingsText) { _, newValue in
                        guard !weightFieldFocused else { return }
                        updateFromServingsText(newValue, servingSizeGrams: product.servingSizeGrams)
                    }
            }

            // Weight in Grams
            VStack(alignment: .leading, spacing: 8) {
                Text("Weight (grams)")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))

                TextField("0", text: $weightGramsText)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .homeDashboardField(cornerRadius: 14, isActive: weightFieldFocused)
                    .focused($weightFieldFocused)
                    .onChange(of: weightGramsText) { _, newValue in
                        guard !servingsFieldFocused else { return }
                        updateFromWeightText(newValue, servingSizeGrams: product.servingSizeGrams)
                    }

                Text("1 serving = \(Int(product.servingSizeGrams))g")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.tertiaryText(for: colorScheme))
            }
        }
        .padding(18)
        .background(cardBackground)
        .onAppear {
            // Initialize weight based on default servings
            let weight = servings * product.servingSizeGrams
            weightGramsText = formatWeight(weight)
        }
    }

    private func updateFromServingsText(_ text: String, servingSizeGrams: Double) {
        let filtered = text.filter { $0.isNumber || $0 == "." }
        if let value = Double(filtered), value > 0 {
            servings = value
            let weight = value * servingSizeGrams
            weightGramsText = formatWeight(weight)
        }
    }

    private func updateFromWeightText(_ text: String, servingSizeGrams: Double) {
        let filtered = text.filter { $0.isNumber || $0 == "." }
        if let weight = Double(filtered), weight > 0, servingSizeGrams > 0 {
            let newServings = weight / servingSizeGrams
            servings = newServings
            servingsText = formatServings(newServings)
        }
    }

    private func formatServings(_ value: Double) -> String {
        if value == floor(value) {
            return "\(Int(value))"
        } else {
            return String(format: "%.2g", value)
        }
    }

    private func formatWeight(_ value: Double) -> String {
        if value == floor(value) {
            return "\(Int(value))"
        } else {
            return String(format: "%.1f", value)
        }
    }

    private func nutritionSummaryCard(_ product: OpenFoodFactsProduct) -> some View {
        // Calculate based on weight: product values are per 100g
        let weightInGrams = servings * product.servingSizeGrams
        let cal = Int(Double(product.calories) * weightInGrams / 100.0)
        let prot = product.proteinGrams * weightInGrams / 100.0
        let carb = product.carbGrams * weightInGrams / 100.0
        let f = product.fatGrams * weightInGrams / 100.0
        let fib = product.fiberGrams * weightInGrams / 100.0

        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accentColor)

                Text("Nutrition")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
            }

            HStack(spacing: 0) {
                nutrientColumn(value: "\(cal)", label: "kcal", color: HomeDashboardStyle.Palette.orange)
                nutrientColumn(value: "\(Int(prot.rounded()))", label: "protein", color: HomeDashboardStyle.Palette.protein)
                nutrientColumn(value: "\(Int(carb.rounded()))", label: "carbs", color: HomeDashboardStyle.Palette.carbs)
                nutrientColumn(value: "\(Int(f.rounded()))", label: "fat", color: HomeDashboardStyle.Palette.fat)
                nutrientColumn(value: "\(Int(fib.rounded()))", label: "fiber", color: HomeDashboardStyle.Palette.fiber)
            }
        }
        .padding(18)
        .background(cardBackground)
    }

    private func nutrientColumn(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))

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
        .buttonStyle(HomeDashboardPressButtonStyle())
    }

    private func stickyLogBar(_ product: OpenFoodFactsProduct) -> some View {
        VStack(spacing: 0) {
            logButton(product)
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 10)
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(HomeDashboardStyle.Palette.raisedPanel(for: colorScheme))
            .shadow(color: HomeDashboardStyle.Shadow.panel(for: colorScheme), radius: 18, x: 0, y: 10)
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
            )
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
                            servingSizeGrams: result.servingSizeGrams,
                            calories: remembered.calories,
                            proteinGrams: remembered.proteinGrams,
                            carbGrams: remembered.carbGrams,
                            fatGrams: remembered.fatGrams,
                            fiberGrams: remembered.fiberGrams,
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
        // Calculate based on weight: product values are per 100g
        let weightInGrams = servings * product.servingSizeGrams
        let cal = Int((Double(product.calories) * weightInGrams / 100.0).rounded())
        let prot = (product.proteinGrams * weightInGrams / 100.0).rounded()
        let carb = (product.carbGrams * weightInGrams / 100.0).rounded()
        let f = (product.fatGrams * weightInGrams / 100.0).rounded()
        let fib = (product.fiberGrams * weightInGrams / 100.0).rounded()

        let displayName = [product.name, product.brands].compactMap { $0 }.joined(separator: " - ")

        let targetDate = MealEntryDateSelection.clampedNormalized(selectedDate)

        let meal = Meal(
            title: displayName,
            summary: product.servingSize.map { "Serving: \($0)" } ?? "",
            totals: NutritionTotals(
                calories: cal,
                proteinGrams: prot,
                carbGrams: carb,
                fatGrams: f,
                fiberGrams: fib
            ),
            detectedItems: [product.name],
            createdAt: targetDate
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
            fiberGrams: fib,
            barcode: product.barcode
        )

        PostHogSDK.shared.capture("meal_barcode_logged", properties: [
            "barcode": product.barcode,
            "calories": cal,
            "fiber_grams": Int(fib),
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

    static func dismantleUIView(_ uiView: BarcodeCameraUIView, coordinator: ()) {
        uiView.stopCamera()
    }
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

    func stopCamera() {
        guard let captureSession else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            if captureSession.isRunning {
                captureSession.stopRunning()
            }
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
