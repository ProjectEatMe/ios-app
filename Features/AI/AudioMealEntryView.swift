import SwiftUI
import Speech
import AVFoundation
import PostHog

struct AudioMealEntryView: View {
    let analyzer: any AITextAnalyzing
    let onDismiss: () -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager

    @StateObject private var speechRecognizer = SpeechRecognizer()
    @State private var transcribedText = ""
    @State private var permissionDenied = false
    @State private var showPermissionAlert = false
    @State private var recordingStartTime: Date?

    /// Computed property that reflects the actual recording state
    private var isRecording: Bool {
        speechRecognizer.recordingState == .recording
    }

    /// Whether the mic button should be disabled during state transitions
    private var isTransitioning: Bool {
        speechRecognizer.recordingState == .preparing || speechRecognizer.recordingState == .stopping
    }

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
                PostHogSDK.shared.capture("meal_voice_entry_opened")
                checkPermissions()
            }
            .onDisappear {
                stopRecordingIfNeeded()
                speechRecognizer.removeInterruptionObserver()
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
            .disabled(permissionDenied || isTransitioning)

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
            recordingStartTime = Date()
            PostHogSDK.shared.capture("meal_voice_recording_started")
        } catch {
            speechRecognizer.errorMessage = error.localizedDescription
        }
    }

    private func stopRecording() {
        let durationSeconds: Double
        if let startTime = recordingStartTime {
            durationSeconds = Date().timeIntervalSince(startTime)
        } else {
            durationSeconds = 0
        }
        PostHogSDK.shared.capture("meal_voice_recording_stopped", properties: [
            "duration_seconds": Int(durationSeconds)
        ])
        recordingStartTime = nil
        speechRecognizer.stopRecording()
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
                    // PostHog: Track successful voice meal analysis
                    PostHogSDK.shared.capture("meal_voice_analyzed", properties: [
                        "calories": response.analysis.totals.calories,
                        "protein_grams": Int(response.analysis.totals.proteinGrams),
                        "carb_grams": Int(response.analysis.totals.carbGrams),
                        "fat_grams": Int(response.analysis.totals.fatGrams),
                        "items_detected": response.analysis.items.count,
                    ])
                }
            } catch {
                await MainActor.run {
                    // PostHog: Track failed voice meal analysis
                    PostHogSDK.shared.capture("meal_voice_analysis_failed", properties: [
                        "error": error.localizedDescription,
                    ])
                    AnalyticsService.trackError(category: .aiAnalysis, error: error, context: [
                        "analysis_type": "voice"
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

// MARK: - Speech Recognizer

/// Recording state machine to prevent race conditions from rapid start/stop
enum RecordingState: Equatable {
    case idle
    case preparing
    case recording
    case stopping
}

@MainActor
final class SpeechRecognizer: ObservableObject {
    @Published var transcribedText = ""
    @Published var audioLevel: Float = 0.0
    @Published var errorMessage: String?
    @Published private(set) var recordingState: RecordingState = .idle

    // Audio engine components - accessed only from main actor after setup
    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let speechRecognizer: SFSpeechRecognizer?

    // Observer for audio session interruptions
    private var interruptionObserver: NSObjectProtocol?

    init() {
        speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        setupInterruptionHandling()
    }

    private func setupInterruptionHandling() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            // Extract values before entering the Task to avoid Sendable issues
            let userInfo = notification.userInfo
            let typeValue = userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt

            Task { @MainActor in
                guard let self else { return }

                // Check if this is an interruption beginning
                guard let typeValue,
                      let type = AVAudioSession.InterruptionType(rawValue: typeValue) else {
                    return
                }

                if type == .began {
                    self.stopRecording()
                }
            }
        }
    }

    func removeInterruptionObserver() {
        if let observer = interruptionObserver {
            NotificationCenter.default.removeObserver(observer)
            interruptionObserver = nil
        }
    }

    func startRecording() throws {
        // Prevent starting if not in idle state
        guard recordingState == .idle else {
            return
        }

        recordingState = .preparing

        // Check if speech recognizer is available
        guard let speechRecognizer = speechRecognizer, speechRecognizer.isAvailable else {
            recordingState = .idle
            throw SpeechRecognizerError.recognizerUnavailable
        }

        // Defensive cleanup: remove any existing tap and stop engine
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil

        // Cancel any existing task
        recognitionTask?.cancel()
        recognitionTask = nil

        // Configure audio session
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
            try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            recordingState = .idle
            throw SpeechRecognizerError.audioSessionConfigurationFailed(error)
        }

        audioEngine = AVAudioEngine()
        guard let audioEngine = audioEngine else {
            recordingState = .idle
            throw SpeechRecognizerError.audioEngineUnavailable
        }

        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let recognitionRequest = recognitionRequest else {
            recordingState = .idle
            throw SpeechRecognizerError.requestUnavailable
        }

        recognitionRequest.shouldReportPartialResults = true
        if #available(iOS 16, *) {
            recognitionRequest.addsPunctuation = true
        }

        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)

        // Validate audio format thoroughly
        guard recordingFormat.sampleRate > 0,
              recordingFormat.channelCount > 0,
              recordingFormat.commonFormat != .otherFormat else {
            recordingState = .idle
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

            // Update audio level on main actor using Task instead of MainActor.assumeIsolated
            Task { @MainActor in
                self?.audioLevel = level
            }
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            // Clean up on failure
            inputNode.removeTap(onBus: 0)
            self.audioEngine = nil
            recordingState = .idle
            throw SpeechRecognizerError.audioEngineUnavailable
        }

        recordingState = .recording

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

            // Use Task instead of MainActor.assumeIsolated
            Task { @MainActor in
                guard let self else { return }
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

    func stopRecording() {
        // Prevent multiple stop calls or stopping when not recording
        guard recordingState == .recording || recordingState == .preparing else {
            return
        }

        recordingState = .stopping

        // Stop audio engine and remove tap
        audioEngine?.stop()
        audioEngine?.inputNode.removeTap(onBus: 0)

        // End recognition
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()

        // Clean up references
        audioEngine = nil
        recognitionRequest = nil
        recognitionTask = nil
        audioLevel = 0.0

        // Deactivate audio session
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

        recordingState = .idle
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
    case audioSessionConfigurationFailed(Error)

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
        case .audioSessionConfigurationFailed(let underlyingError):
            return "Failed to configure audio session: \(underlyingError.localizedDescription)"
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
