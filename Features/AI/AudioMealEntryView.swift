import SwiftUI
import Speech
import AVFoundation

struct AudioMealEntryView: View {
    let analyzer: any AITextAnalyzing
    let onDismiss: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager

    @StateObject private var speechRecognizer = SpeechRecognizer()
    @State private var isRecording = false
    @State private var transcribedText = ""
    @State private var permissionDenied = false
    @State private var showPermissionAlert = false

    private let accentColor = Color(red: 0.95, green: 0.62, blue: 0.22) // Orange accent for mic

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.08, green: 0.08, blue: 0.09)
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 24) {
                        headerCard
                        recordingCard
                        if !transcribedText.isEmpty {
                            transcriptionCard
                        }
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
                    Text("Voice Log")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }

                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        stopRecordingIfNeeded()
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
                }
            }
            .toolbarBackground(Color(red: 0.08, green: 0.08, blue: 0.09), for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .onAppear {
                checkPermissions()
            }
            .onDisappear {
                stopRecordingIfNeeded()
            }
            .onChange(of: speechRecognizer.transcribedText) { _, newValue in
                transcribedText = newValue
            }
            .alert("Microphone Access Required", isPresented: $showPermissionAlert) {
                Button("Open Settings") {
                    if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(settingsURL)
                    }
                }
                Button("Cancel", role: .cancel) {
                    dismiss()
                    onDismiss()
                }
            } message: {
                Text("Please enable microphone and speech recognition access in Settings to use voice input.")
            }
        }
    }

    // MARK: - Header Card

    private var headerCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "mic.fill")
                .font(.system(size: 40, weight: .medium))
                .foregroundStyle(accentColor)

            Text("Describe your meal")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("Tap the microphone and speak naturally")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.5))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
        .background(cardBackground)
    }

    // MARK: - Recording Card

    private var recordingCard: some View {
        VStack(spacing: 20) {
            // Microphone button with animation
            Button {
                toggleRecording()
            } label: {
                ZStack {
                    // Outer pulsing ring when recording
                    if isRecording {
                        Circle()
                            .stroke(accentColor.opacity(0.3), lineWidth: 3)
                            .frame(width: 100, height: 100)
                            .scaleEffect(isRecording ? 1.3 : 1.0)
                            .opacity(isRecording ? 0 : 1)
                            .animation(
                                .easeInOut(duration: 1.0).repeatForever(autoreverses: false),
                                value: isRecording
                            )
                    }

                    // Main button
                    Circle()
                        .fill(isRecording ? Color.red : accentColor)
                        .frame(width: 80, height: 80)
                        .shadow(color: (isRecording ? Color.red : accentColor).opacity(0.4), radius: 12, x: 0, y: 4)

                    Image(systemName: isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
            .buttonStyle(.plain)
            .disabled(permissionDenied)

            // Status text
            Text(statusText)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.6))

            // Audio level indicator when recording
            if isRecording {
                AudioLevelView(level: speechRecognizer.audioLevel)
                    .frame(height: 40)
                    .padding(.horizontal, 20)
            }

            // Error message
            if let errorMessage = speechRecognizer.errorMessage {
                Text(errorMessage)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.red.opacity(0.8))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 20)
        .background(cardBackground)
    }

    // MARK: - Transcription Card

    private var transcriptionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "text.quote")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(accentColor)

                Text("Transcription")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))

                Spacer()

                Button {
                    transcribedText = ""
                    speechRecognizer.resetTranscription()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.5))
                        .padding(6)
                        .background(Circle().fill(.white.opacity(0.1)))
                }
            }

            Text(transcribedText)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.85))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(.white.opacity(0.06))
                )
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

                Text("Analyze with AI")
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

    private var statusText: String {
        if permissionDenied {
            return "Microphone access denied"
        } else if isRecording {
            return "Listening..."
        } else if transcribedText.isEmpty {
            return "Tap to start recording"
        } else {
            return "Tap to record more"
        }
    }

    private var canAnalyze: Bool {
        !transcribedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isRecording
    }

    private func checkPermissions() {
        Task {
            let micStatus = await checkMicrophonePermission()
            let speechStatus = await checkSpeechPermission()

            await MainActor.run {
                if !micStatus || !speechStatus {
                    permissionDenied = true
                    showPermissionAlert = true
                }
            }
        }
    }

    private func checkMicrophonePermission() async -> Bool {
        let status = AVAudioApplication.shared.recordPermission
        switch status {
        case .granted:
            return true
        case .denied:
            return false
        case .undetermined:
            return await withCheckedContinuation { continuation in
                AVAudioApplication.requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
        @unknown default:
            return false
        }
    }

    private func checkSpeechPermission() async -> Bool {
        let status = SFSpeechRecognizer.authorizationStatus()
        switch status {
        case .authorized:
            return true
        case .denied, .restricted:
            return false
        case .notDetermined:
            return await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { status in
                    continuation.resume(returning: status == .authorized)
                }
            }
        @unknown default:
            return false
        }
    }

    private func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    private func startRecording() {
        speechRecognizer.errorMessage = nil
        do {
            try speechRecognizer.startRecording()
            isRecording = true
        } catch {
            speechRecognizer.errorMessage = error.localizedDescription
        }
    }

    private func stopRecording() {
        speechRecognizer.stopRecording()
        isRecording = false
    }

    private func stopRecordingIfNeeded() {
        if isRecording {
            stopRecording()
        }
    }

    private func beginAnalysis() {
        let description = transcribedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !description.isEmpty else { return }

        let request = AITextAnalysisRequest(
            mealDescription: description,
            modelHint: nil
        )

        // Add pending meal immediately
        let mealID = nutritionStore.addPendingMeal(thumbnail: nil)

        // Dismiss the view right away
        dismiss()
        onDismiss()

        // Continue analysis in background
        let analyzer = analyzer
        Task {
            do {
                let response = try await analyzer.analyze(request)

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
                        userId: authManager.currentUserId
                    )
                }
            } catch {
                await MainActor.run {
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

// MARK: - Speech Recognizer

@MainActor
final class SpeechRecognizer: ObservableObject {
    @Published var transcribedText = ""
    @Published var audioLevel: Float = 0.0
    @Published var errorMessage: String?

    // These must be nonisolated(unsafe) for audio thread access
    private nonisolated(unsafe) var audioEngine: AVAudioEngine?
    private nonisolated(unsafe) var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private nonisolated(unsafe) var recognitionTask: SFSpeechRecognitionTask?
    private nonisolated(unsafe) let speechRecognizer: SFSpeechRecognizer?

    init() {
        speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    }

    func startRecording() throws {
        // Check if speech recognizer is available
        guard let speechRecognizer = speechRecognizer, speechRecognizer.isAvailable else {
            throw SpeechRecognizerError.recognizerUnavailable
        }

        // Cancel any existing task
        recognitionTask?.cancel()
        recognitionTask = nil

        // Configure audio session
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
        try audioSession.setActive(true, options: .notifyOthersOnDeactivation)

        audioEngine = AVAudioEngine()
        guard let audioEngine = audioEngine else {
            throw SpeechRecognizerError.audioEngineUnavailable
        }

        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest = recognitionRequest else {
            throw SpeechRecognizerError.requestUnavailable
        }

        recognitionRequest.shouldReportPartialResults = true
        if #available(iOS 16, *) {
            recognitionRequest.addsPunctuation = true
        }

        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)

        guard recordingFormat.sampleRate > 0 else {
            throw SpeechRecognizerError.invalidAudioFormat
        }

        // Capture recognitionRequest locally to avoid accessing self from audio thread
        let request = recognitionRequest
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
            request.append(buffer)

            // Calculate audio level on background thread
            guard let channelData = buffer.floatChannelData?[0] else { return }
            let frameLength = Int(buffer.frameLength)
            guard frameLength > 0 else { return }

            var sum: Float = 0
            for i in 0..<frameLength {
                sum += abs(channelData[i])
            }
            let average = sum / Float(frameLength)
            let level = min(1.0, average * 10)

            // Update audio level on main actor
            DispatchQueue.main.async {
                guard let self else { return }
                MainActor.assumeIsolated {
                    self.audioLevel = level
                }
            }
        }

        audioEngine.prepare()
        try audioEngine.start()

        recognitionTask = speechRecognizer.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            // Extract values before crossing isolation boundary
            let transcription = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let errorDescription: String? = {
                guard let error = error else { return nil }
                let nsError = error as NSError
                // Don't treat cancellation as an error
                if nsError.domain == "kAFAssistantErrorDomain" && nsError.code == 216 {
                    return nil
                }
                return error.localizedDescription
            }()
            let shouldStop = error != nil || isFinal

            DispatchQueue.main.async {
                guard let self else { return }
                MainActor.assumeIsolated {
                    if let transcription {
                        self.transcribedText = transcription
                    }
                    if let errorDescription {
                        self.errorMessage = errorDescription
                    }
                    if shouldStop {
                        self.stopRecording()
                    }
                }
            }
        }
    }

    func stopRecording() {
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()

        audioEngine = nil
        recognitionRequest = nil
        recognitionTask = nil
        audioLevel = 0.0

        // Deactivate audio session
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func resetTranscription() {
        transcribedText = ""
        errorMessage = nil
    }
}

enum SpeechRecognizerError: LocalizedError {
    case audioEngineUnavailable
    case requestUnavailable
    case recognizerUnavailable
    case invalidAudioFormat

    var errorDescription: String? {
        switch self {
        case .audioEngineUnavailable:
            return "Audio engine is not available"
        case .requestUnavailable:
            return "Could not create speech recognition request"
        case .recognizerUnavailable:
            return "Speech recognition is not available on this device"
        case .invalidAudioFormat:
            return "Invalid audio format"
        }
    }
}

// MARK: - Audio Level Visualization

struct AudioLevelView: View {
    let level: Float

    private let barCount = 20

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<barCount, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill(barColor(for: index))
                    .frame(width: 4)
                    .frame(height: barHeight(for: index))
            }
        }
    }

    private func barHeight(for index: Int) -> CGFloat {
        let normalizedIndex = Float(index) / Float(barCount)
        let threshold = normalizedIndex * 0.8

        if level > threshold {
            let intensity = (level - threshold) / (1 - threshold)
            return CGFloat(10 + intensity * 30)
        } else {
            return 10
        }
    }

    private func barColor(for index: Int) -> Color {
        let normalizedIndex = Float(index) / Float(barCount)
        if level > normalizedIndex * 0.8 {
            return Color(red: 0.95, green: 0.62, blue: 0.22)
        } else {
            return Color.white.opacity(0.2)
        }
    }
}
