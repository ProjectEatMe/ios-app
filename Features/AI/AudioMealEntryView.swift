import SwiftUI
import Speech
@preconcurrency import AVFoundation
import PostHog

private enum VoiceInputPermissionState: Equatable {
    case checking
    case authorized
    case denied
}

struct AudioMealEntryView: View {
    let analyzer: any AITextAnalyzing
    let onDismiss: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager

    @StateObject private var speechRecognizer = SpeechRecognizer()
    @State private var transcribedText = ""
    @State private var transcriptPrefix = ""
    @State private var selectedDate = Date()
    @State private var permissionState: VoiceInputPermissionState = .checking
    @State private var showPermissionAlert = false
    @State private var recordingStartTime: Date?
    @State private var isSubmitting = false
    @FocusState private var isTranscriptFocused: Bool

    /// Computed property that reflects the actual recording state
    private var isRecording: Bool {
        speechRecognizer.recordingState == .recording
    }

    /// Whether the mic button should be disabled during state transitions
    private var isTransitioning: Bool {
        speechRecognizer.recordingState.isTransitioning
    }

    private let accentColor = HomeDashboardStyle.Palette.orange

    init(analyzer: any AITextAnalyzing, initialDate: Date = Date(), onDismiss: @escaping () -> Void) {
        self.analyzer = analyzer
        self.onDismiss = onDismiss
        _selectedDate = State(initialValue: MealEntryDateSelection.clampedNormalized(initialDate))
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    transcriptSection
                    MealEntryDateCard(selectedDate: $selectedDate, accentColor: accentColor)
                    microphoneStage
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
                .padding(.bottom, 112)
            }
            .scrollDismissesKeyboard(.interactively)
            .homeDashboardScreenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Voice Log")
                        .font(.system(size: 17, weight: .black, design: .rounded))
                        .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                }

                ToolbarItem(placement: .topBarLeading) {
                    HomeDashboardCloseButton {
                        stopRecordingIfNeeded()
                        dismiss()
                        onDismiss()
                    }
                    .disabled(isSubmitting)
                }

                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        isTranscriptFocused = false
                    }
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(accentColor)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .bottom) {
                stickyAnalyzeBar
            }
            .onAppear {
                PostHogSDK.shared.capture("meal_voice_entry_opened")
                checkPermissions()
            }
            .onDisappear {
                stopRecordingIfNeeded()
                speechRecognizer.removeInterruptionObserver()
            }
            .onChange(of: speechRecognizer.transcribedText) { _, newValue in
                mergeSpeechTranscript(newValue)
            }
            .alert("Voice Access Required", isPresented: $showPermissionAlert) {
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

    // MARK: - Transcript

    private var transcriptSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("Transcription")
                    .font(.system(size: 14, weight: .black, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))

                Spacer()

                if !transcribedText.isEmpty {
                    Button {
                        resetTranscript()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(HomeDashboardStyle.Palette.chrome(for: colorScheme)))
                    }
                    .buttonStyle(HomeDashboardPressButtonStyle())
                }
            }

            transcriptEditor
        }
    }

    private var transcriptEditor: some View {
        ZStack(alignment: .topLeading) {
            if transcribedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("Say what you ate. The transcript will appear here.")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.tertiaryText(for: colorScheme))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 16)
            }

            TextEditor(text: $transcribedText)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                .scrollContentBackground(.hidden)
                .focused($isTranscriptFocused)
                .frame(minHeight: 150, maxHeight: 190)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .tint(accentColor)
                .disabled(isRecording || isSubmitting)
        }
        .homeDashboardField(cornerRadius: 20, isActive: isTranscriptFocused)
    }

    // MARK: - Microphone

    private var microphoneStage: some View {
        VStack(spacing: 18) {
            micButton

            VStack(spacing: 8) {
                Text(statusText)
                    .font(.system(size: 18, weight: .black, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                    .multilineTextAlignment(.center)

                Text(supportingStatusText)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 18)

            if isRecording {
                AudioLevelView(level: speechRecognizer.audioLevel)
                    .frame(height: 42)
                    .padding(.top, 2)
                    .padding(.horizontal, 18)
            }

            if let errorMessage = speechRecognizer.errorMessage {
                Text(errorMessage)
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private var micButton: some View {
        Button {
            Task {
                await toggleRecording()
            }
        } label: {
            ZStack {
                Circle()
                    .fill(activeMicColor.opacity(colorScheme == .dark ? 0.20 : 0.24))
                    .frame(width: 178, height: 178)

                Circle()
                    .fill(HomeDashboardStyle.Palette.raisedPanel(for: colorScheme))
                    .frame(width: 146, height: 146)

                if isRecording {
                    Circle()
                        .stroke(activeMicColor.opacity(0.36), lineWidth: 4)
                        .frame(width: 142, height: 142)
                        .scaleEffect(1.12)
                }

                Circle()
                    .fill(activeMicColor)
                    .frame(width: 118, height: 118)
                    .shadow(color: activeMicColor.opacity(0.42), radius: 24, x: 0, y: 12)

                if isTransitioning {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(1.25)
                } else {
                    Image(systemName: isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 44, weight: .heavy))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 188, height: 188)
            .contentShape(Circle())
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
        .disabled(isRecording ? isTransitioning : permissionState != .authorized || isTransitioning)
        .accessibilityLabel(isRecording ? "Stop recording" : "Start recording")
    }

    // MARK: - Analyze Button

    private var stickyAnalyzeBar: some View {
        VStack(spacing: 0) {
            analyzeButton
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 10)
        }
    }

    private var analyzeButton: some View {
        Button {
            beginAnalysis()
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
            .foregroundStyle(canAnalyze ? .white : HomeDashboardStyle.Palette.tertiaryText(for: colorScheme))
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(canAnalyze ? accentColor : HomeDashboardStyle.Palette.chrome(for: colorScheme))
            )
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
        .disabled(!canAnalyze)
    }

    // MARK: - Helpers

    private var statusText: String {
        if permissionState == .checking {
            return "Checking voice access..."
        } else if permissionState == .denied {
            return "Voice access denied"
        }

        switch speechRecognizer.recordingState {
        case .preparing:
            return "Getting ready..."
        case .recording:
            return "Listening..."
        case .stopping:
            return "Saving transcript..."
        case .idle:
            return transcribedText.isEmpty ? "Tap to start recording" : "Tap to add more"
        }
    }

    private var supportingStatusText: String {
        if permissionState == .denied {
            return "Enable microphone and speech recognition to use voice log."
        } else if isRecording {
            return "Tap the button again when you are done."
        } else if transcribedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Describe your meal naturally."
        } else {
            return "Review the transcript, then analyze it."
        }
    }

    private var activeMicColor: Color {
        if permissionState == .denied {
            return HomeDashboardStyle.Palette.red
        }

        return isRecording ? HomeDashboardStyle.Palette.red : accentColor
    }

    private var canAnalyze: Bool {
        !isSubmitting
        && !transcribedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        && !speechRecognizer.recordingState.isActive
    }

    private func mergeSpeechTranscript(_ newValue: String) {
        let candidate = mergedSpeechTranscript(from: newValue)
        let current = transcribedText.trimmingCharacters(in: .whitespacesAndNewlines)

        if shouldPreserveCurrentTranscript(current: current, candidate: candidate) {
            return
        }

        transcribedText = candidate
    }

    private func mergedSpeechTranscript(from newValue: String) -> String {
        let spokenText = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = transcriptPrefix.trimmingCharacters(in: .whitespacesAndNewlines)

        if spokenText.isEmpty {
            return prefix
        } else if prefix.isEmpty {
            return spokenText
        } else {
            return "\(prefix) \(spokenText)"
        }
    }

    private func shouldPreserveCurrentTranscript(current: String, candidate: String) -> Bool {
        guard speechRecognizer.recordingState == .stopping, !current.isEmpty else {
            return false
        }

        guard !candidate.isEmpty else {
            return true
        }

        let currentWords = transcriptTokens(current)
        let candidateWords = transcriptTokens(candidate)

        if candidateWords.count < currentWords.count {
            return currentWords.starts(with: candidateWords)
        }

        guard candidateWords.count == currentWords.count,
              candidateWords.count > 1,
              candidateWords.dropLast() == currentWords.dropLast(),
              let candidateLastWord = candidateWords.last,
              let currentLastWord = currentWords.last else {
            return false
        }

        return currentLastWord.hasPrefix(candidateLastWord)
            && candidateLastWord.count < currentLastWord.count
    }

    private func transcriptTokens(_ text: String) -> [String] {
        text
            .lowercased()
            .split { character in
                !character.isLetter && !character.isNumber
            }
            .map(String.init)
    }

    private func resetTranscript() {
        transcribedText = ""
        transcriptPrefix = ""
        speechRecognizer.resetTranscription()
    }

    private func checkPermissions() {
        Task {
            await refreshPermissions(showAlertOnFailure: true)
        }
    }

    @MainActor
    @discardableResult
    private func refreshPermissions(showAlertOnFailure: Bool) async -> Bool {
        permissionState = .checking
        let micStatus = await checkMicrophonePermission()
        let speechStatus = await checkSpeechPermission()
        let isAuthorized = micStatus && speechStatus

        permissionState = isAuthorized ? .authorized : .denied
        if !isAuthorized && showAlertOnFailure {
            showPermissionAlert = true
        }

        return isAuthorized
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

    @MainActor
    private func toggleRecording() async {
        if isRecording {
            stopRecording()
        } else {
            let hasPermission: Bool
            if permissionState == .authorized {
                hasPermission = true
            } else {
                hasPermission = await refreshPermissions(showAlertOnFailure: true)
            }
            guard hasPermission else {
                return
            }
            await startRecording()
        }
    }

    private func startRecording() async {
        speechRecognizer.errorMessage = nil
        transcriptPrefix = transcribedText.trimmingCharacters(in: .whitespacesAndNewlines)
        speechRecognizer.resetTranscription()
        do {
            try await speechRecognizer.startRecording()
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
        if speechRecognizer.recordingState.isActive {
            stopRecording()
        }
    }

    private func beginAnalysis() {
        let description = transcribedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isSubmitting, !description.isEmpty else { return }
        isSubmitting = true

        let request = AITextAnalysisRequest(
            mealDescription: description,
            modelHint: nil
        )

        let targetDate = MealEntryDateSelection.clampedNormalized(selectedDate)

        // Add pending meal immediately
        let mealID = nutritionStore.addPendingMeal(thumbnail: nil, date: targetDate)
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
                    source: "voice",
                    requestID: response.requestID,
                    statusMessage: response.statusMessage,
                    modelName: response.modelName,
                    createdAt: response.createdAt,
                    analysis: response.analysis,
                    responseText: response.responseText,
                    context: [
                        "transcriptionLength": String(description.count)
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
                        createdAt: targetDate,
                        initialChatHistory: initialChatHistory,
                        userId: userId
                    )
                    // PostHog: Track successful voice meal analysis
                    PostHogSDK.shared.capture("meal_voice_analyzed", properties: [
                        "calories": response.analysis.totals.calories,
                        "protein_grams": Int(response.analysis.totals.proteinGrams),
                        "carb_grams": Int(response.analysis.totals.carbGrams),
                        "fat_grams": Int(response.analysis.totals.fatGrams),
                        "fiber_grams": Int(response.analysis.totals.fiberGrams),
                        "items_detected": response.analysis.items.count,
                    ])
                }
            } catch {
                AIAnalysisDebugLogger.logFailure(
                    source: "voice",
                    error: error,
                    context: [
                        "transcriptionLength": String(description.count)
                    ]
                )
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
        return "I detected \(itemsDescription). Total: \(analysis.totals.calories) kcal, \(Int(analysis.totals.proteinGrams))g protein, \(Int(analysis.totals.carbGrams))g carbs, \(Int(analysis.totals.fatGrams))g fat, \(Int(analysis.totals.fiberGrams))g fiber."
    }
}

// MARK: - Speech Recognizer

/// Recording state machine to prevent race conditions from rapid start/stop
enum RecordingState: Equatable {
    case idle
    case preparing
    case recording
    case stopping

    var isActive: Bool {
        self != .idle
    }

    var isTransitioning: Bool {
        self == .preparing || self == .stopping
    }
}

@MainActor
final class SpeechRecognizer: ObservableObject {
    @Published var transcribedText = ""
    @Published var audioLevel: Float = 0.0
    @Published var errorMessage: String?
    @Published private(set) var recordingState: RecordingState = .idle

    private let engine = SpeechRecordingEngine()
    private var activeSessionID: UUID?

    // Observer for audio session interruptions
    private var interruptionObserver: NSObjectProtocol?

    init() {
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

    func startRecording() async throws {
        // Prevent starting if not in idle state
        guard recordingState == .idle else {
            return
        }

        let sessionID = UUID()
        activeSessionID = sessionID
        recordingState = .preparing
        audioLevel = 0.0

        do {
            try await engine.start(
                localeIdentifier: Locale.current.identifier,
                onTranscription: { [weak self] transcription in
                    Task { @MainActor in
                        guard let self, self.activeSessionID == sessionID else { return }
                        self.transcribedText = transcription
                    }
                },
                onAudioLevel: { [weak self] level in
                    Task { @MainActor in
                        guard let self, self.activeSessionID == sessionID else { return }
                        self.audioLevel = level
                    }
                },
                onFinished: { [weak self] errorDescription in
                    Task { @MainActor in
                        guard let self, self.activeSessionID == sessionID else { return }
                        if let errorDescription {
                            self.errorMessage = errorDescription
                        }
                        self.resetState(for: sessionID)
                    }
                }
            )
        } catch {
            resetState(for: sessionID)
            throw error
        }

        if activeSessionID == sessionID {
            recordingState = .recording
        }
    }

    func stopRecording() {
        // Prevent multiple stop calls or stopping when not recording
        guard recordingState.isActive, let sessionID = activeSessionID else {
            return
        }

        recordingState = .stopping
        engine.stop { [weak self] in
            Task { @MainActor in
                self?.resetState(for: sessionID)
            }
        }
    }

    private func resetState(for sessionID: UUID) {
        guard activeSessionID == sessionID else {
            return
        }

        activeSessionID = nil
        audioLevel = 0.0
        recordingState = .idle
    }

    func resetTranscription() {
        transcribedText = ""
        errorMessage = nil
    }
}

private final class SpeechRecordingEngine: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.eatme.voice-log.audio-engine")
    private var audioEngine: AVAudioEngine?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var inputTapInstalled = false
    private var hasActiveSession = false

    func start(
        localeIdentifier: String,
        onTranscription: @escaping @Sendable (String) -> Void,
        onAudioLevel: @escaping @Sendable (Float) -> Void,
        onFinished: @escaping @Sendable (String?) -> Void
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            queue.async { [weak self] in
                guard let self else {
                    continuation.resume(throwing: SpeechRecognizerError.audioEngineUnavailable)
                    return
                }

                do {
                    try self.startOnQueue(
                        localeIdentifier: localeIdentifier,
                        onTranscription: onTranscription,
                        onAudioLevel: onAudioLevel,
                        onFinished: onFinished
                    )
                    continuation.resume()
                } catch {
                    self.resetOnQueue(deactivateAudioSession: true)
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func stop(onStopped: @escaping @Sendable () -> Void) {
        queue.async { [weak self] in
            guard let self else {
                onStopped()
                return
            }

            self.resetOnQueue(deactivateAudioSession: true)
            onStopped()
        }
    }

    private func startOnQueue(
        localeIdentifier: String,
        onTranscription: @escaping @Sendable (String) -> Void,
        onAudioLevel: @escaping @Sendable (Float) -> Void,
        onFinished: @escaping @Sendable (String?) -> Void
    ) throws {
        resetOnQueue(deactivateAudioSession: false)

        guard AVAudioApplication.shared.recordPermission == .granted else {
            throw SpeechRecognizerError.microphonePermissionDenied
        }

        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            throw SpeechRecognizerError.speechRecognitionPermissionDenied
        }

        let localeRecognizer = SFSpeechRecognizer(locale: Locale(identifier: localeIdentifier))
        let fallbackRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        guard let speechRecognizer = localeRecognizer ?? fallbackRecognizer,
              speechRecognizer.isAvailable else {
            throw SpeechRecognizerError.recognizerUnavailable
        }

        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.record, mode: .measurement, options: [.duckOthers])
            try audioSession.setActive(true)
        } catch {
            throw SpeechRecognizerError.audioSessionConfigurationFailed(error)
        }

        let audioEngine = AVAudioEngine()
        let recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        recognitionRequest.shouldReportPartialResults = true
        if #available(iOS 16, *) {
            recognitionRequest.addsPunctuation = true
        }

        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        guard recordingFormat.sampleRate > 0,
              recordingFormat.channelCount > 0,
              recordingFormat.commonFormat != .otherFormat else {
            throw SpeechRecognizerError.invalidAudioFormat
        }

        self.audioEngine = audioEngine
        self.recognitionRequest = recognitionRequest
        self.hasActiveSession = true

        recognitionTask = speechRecognizer.recognitionTask(with: recognitionRequest) { [weak self] result, error in
            let transcription = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let errorDescription = SpeechRecognizer.userFacingErrorDescription(for: error)
            let shouldFinish = error != nil || isFinal

            if let transcription {
                onTranscription(transcription)
            }

            if shouldFinish {
                self?.finishFromRecognitionTask(
                    errorDescription: errorDescription,
                    onFinished: onFinished
                )
            }
        }

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { buffer, _ in
            recognitionRequest.append(buffer)
            onAudioLevel(Self.audioLevel(from: buffer))
        }
        inputTapInstalled = true

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            throw SpeechRecognizerError.audioEngineUnavailable
        }
    }

    private func finishFromRecognitionTask(
        errorDescription: String?,
        onFinished: @escaping @Sendable (String?) -> Void
    ) {
        queue.async { [weak self] in
            guard let self, self.hasActiveSession else {
                return
            }

            self.resetOnQueue(deactivateAudioSession: true, cancelRecognitionTask: false)
            onFinished(errorDescription)
        }
    }

    private func resetOnQueue(
        deactivateAudioSession: Bool,
        cancelRecognitionTask: Bool = true
    ) {
        if inputTapInstalled {
            audioEngine?.inputNode.removeTap(onBus: 0)
            inputTapInstalled = false
        }

        audioEngine?.stop()
        recognitionRequest?.endAudio()
        if cancelRecognitionTask {
            recognitionTask?.cancel()
        }

        audioEngine = nil
        recognitionRequest = nil
        recognitionTask = nil
        hasActiveSession = false

        if deactivateAudioSession {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    private static func audioLevel(from buffer: AVAudioPCMBuffer) -> Float {
        let frameLength = Int(buffer.frameLength)
        let channelCount = max(Int(buffer.format.channelCount), 1)
        guard frameLength > 0 else { return 0 }

        var sampleSum: Float = 0

        switch buffer.format.commonFormat {
        case .pcmFormatFloat32:
            guard let channelData = buffer.floatChannelData else { return 0 }
            for channel in 0..<channelCount {
                let samples = channelData[channel]
                for frame in 0..<frameLength {
                    let sample = samples[frame]
                    sampleSum += sample * sample
                }
            }
        case .pcmFormatInt16:
            guard let channelData = buffer.int16ChannelData else { return 0 }
            for channel in 0..<channelCount {
                let samples = channelData[channel]
                for frame in 0..<frameLength {
                    let sample = Float(samples[frame]) / Float(Int16.max)
                    sampleSum += sample * sample
                }
            }
        case .pcmFormatInt32:
            guard let channelData = buffer.int32ChannelData else { return 0 }
            for channel in 0..<channelCount {
                let samples = channelData[channel]
                for frame in 0..<frameLength {
                    let sample = Float(samples[frame]) / Float(Int32.max)
                    sampleSum += sample * sample
                }
            }
        default:
            return 0
        }

        let sampleCount = Float(frameLength * channelCount)
        let rms = sqrt(sampleSum / sampleCount)
        return min(1.0, max(0.0, rms * 20))
    }
}

enum SpeechRecognizerError: LocalizedError {
    case audioEngineUnavailable
    case requestUnavailable
    case recognizerUnavailable
    case invalidAudioFormat
    case microphonePermissionDenied
    case speechRecognitionPermissionDenied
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
        case .microphonePermissionDenied:
            return "Microphone access is required to record your meal."
        case .speechRecognitionPermissionDenied:
            return "Speech recognition access is required to transcribe your meal."
        case .audioSessionConfigurationFailed(let underlyingError):
            return "Failed to configure audio session: \(underlyingError.localizedDescription)"
        }
    }
}

private extension SpeechRecognizer {
    nonisolated static func userFacingErrorDescription(for error: Error?) -> String? {
        guard let error else { return nil }

        let nsError = error as NSError
        if nsError.domain == "kAFAssistantErrorDomain", nsError.code == 216 {
            return nil
        }
        if nsError.domain == "SFSpeechErrorDomain", nsError.code == 301 {
            return nil
        }

        return error.localizedDescription
    }
}

// MARK: - Audio Level Visualization

struct AudioLevelView: View {
    let level: Float

    @Environment(\.colorScheme) private var colorScheme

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
            return HomeDashboardStyle.Palette.chartTrack(for: colorScheme)
        }
    }
}
