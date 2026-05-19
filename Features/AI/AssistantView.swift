import SwiftUI
import UIKit
import PostHog

private struct CoachPromptItem: Identifiable {
    let id: String
    let title: String
    let prompt: String
    let systemImage: String
    let color: Color
}

struct AssistantView: View {
    @EnvironmentObject var nutritionStore: NutritionStore
    @EnvironmentObject var authManager: AuthManager
    @Environment(\.colorScheme) private var colorScheme

    @State private var messages: [ChatMessage] = []
    @State private var inputText: String = ""
    @State private var isProcessing: Bool = false
    @State private var pendingChange: ProposedChange? = nil
    @State private var showError: Bool = false
    @State private var errorMessage: String = ""
    @State private var typingAnimationActive: Bool = false
    @State private var didWarmCoachScreen: Bool = false
    @State private var animatingMessageId: UUID? = nil
    @State private var keyboardLift: CGFloat = 0
    @State private var keyboardAnimationDuration: Double = 0.25
    @FocusState private var isInputFocused: Bool

    private let coachService: AICoaching = SupabaseCoachService()
    private let accentColor = HomeDashboardStyle.Palette.mint

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                HomeDashboardStyle.Palette.screenGradient(for: colorScheme)
                    .ignoresSafeArea()

                Group {
                    if messages.isEmpty && pendingChange == nil {
                        welcomeView
                    } else {
                        chatView
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                inputBar
                    .padding(.bottom, keyboardLift)
                    .animation(
                        .easeOut(duration: keyboardAnimationDuration),
                        value: keyboardLift
                    )
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { notification in
                updateKeyboardLift(
                    from: notification,
                    bottomSafeArea: proxy.safeAreaInsets.bottom,
                    containerBottom: proxy.frame(in: .global).maxY
                )
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { notification in
                updateKeyboardLift(
                    from: notification,
                    bottomSafeArea: proxy.safeAreaInsets.bottom,
                    containerBottom: proxy.frame(in: .global).maxY
                )
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .alert("Error", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
        .onAppear {
            prepareCoachScreenAfterAppear()
        }
    }

    // MARK: - Welcome View

    private var welcomeView: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                coachHeader(compact: false)
                promptSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded {
            dismissKeyboard()
        })
    }

    private var promptSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ask next")
                .font(.system(size: 20, weight: .black, design: .rounded))
                .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))

            LazyVGrid(columns: promptGridColumns, spacing: 10) {
                ForEach(coachPrompts) { prompt in
                    suggestedPrompt(prompt)
                }
            }
        }
    }

    private func suggestedPrompt(_ prompt: CoachPromptItem) -> some View {
        Button {
            PostHogSDK.shared.capture("coach_suggested_prompt_tapped", properties: [
                "prompt_text": prompt.prompt
            ])
            inputText = prompt.prompt
            sendMessage()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: prompt.systemImage)
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(prompt.color)
                        .frame(width: 30, height: 30)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(prompt.color.opacity(0.15))
                        )

                    Spacer(minLength: 8)

                    Image(systemName: "arrow.up")
                        .font(.system(size: 12, weight: .black))
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(prompt.title)
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)

                    Text(prompt.prompt)
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.78)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
            .padding(13)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(HomeDashboardStyle.Palette.raisedPanel(for: colorScheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Chat View

    private var chatView: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 16) {
                    coachHeader(compact: true)

                    ForEach(messages) { message in
                        chatBubble(for: message)
                            .id(message.id)
                    }

                    if let change = pendingChange {
                        changeConfirmationCard(for: change)
                            .id("pending-change")
                    }

                    if isProcessing {
                        typingIndicator
                            .id("typing")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 22)
            }
            .onChange(of: messages.count) { _, _ in
                scrollToBottom(proxy: proxy)
            }
            .onChange(of: pendingChange?.id) { _, _ in
                scrollToBottom(proxy: proxy)
            }
            .onChange(of: isProcessing) { _, newValue in
                if newValue {
                    scrollToBottom(proxy: proxy)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture().onEnded {
                dismissKeyboard()
            })
        }
    }

    private func scrollToBottom(proxy: ScrollViewProxy) {
        if isProcessing {
            proxy.scrollTo("typing", anchor: .bottom)
        } else if pendingChange != nil {
            proxy.scrollTo("pending-change", anchor: .bottom)
        } else if let lastMessage = messages.last {
            proxy.scrollTo(lastMessage.id, anchor: .bottom)
        }
    }

    private func chatBubble(for message: ChatMessage) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            if message.role == .user {
                Spacer(minLength: 52)
            }

            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 6) {
                Group {
                    if message.role == .assistant && animatingMessageId == message.id {
                        TypewriterText(
                            fullText: message.content,
                            onComplete: { animatingMessageId = nil }
                        )
                    } else {
                        Text(message.content)
                    }
                }
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(message.role == .user ? .white : .primary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(chatBubbleFill(for: message))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(chatBubbleBorder(for: message), lineWidth: 1)
                )

                Text(message.timestamp, style: .time)
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.tertiaryText(for: colorScheme))
            }
            .frame(maxWidth: 290, alignment: message.role == .user ? .trailing : .leading)

            if message.role == .assistant {
                Spacer(minLength: 52)
            }
        }
    }

    private var typingIndicator: some View {
        HStack {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { index in
                        Circle()
                            .fill(accentColor)
                            .frame(width: 7, height: 7)
                            .opacity(typingAnimationActive ? 0.9 : 0.42)
                            .offset(y: typingAnimationActive ? -2 : 2)
                            .animation(
                                .easeInOut(duration: 0.42)
                                    .repeatForever(autoreverses: true)
                                    .delay(Double(index) * 0.14),
                                value: typingAnimationActive
                            )
                    }
                }

                Text("Coach is thinking...")
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(HomeDashboardStyle.Palette.raisedPanel(for: colorScheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
            )
            .onAppear {
                typingAnimationActive = true
            }
            .onDisappear {
                typingAnimationActive = false
            }

            Spacer()
        }
    }

    private func chatBubbleFill(for message: ChatMessage) -> Color {
        message.role == .user
            ? HomeDashboardStyle.Palette.primary
            : HomeDashboardStyle.Palette.raisedPanel(for: colorScheme)
    }

    private func chatBubbleBorder(for message: ChatMessage) -> Color {
        message.role == .user
            ? .white.opacity(0.22)
            : HomeDashboardStyle.Palette.softBorder(for: colorScheme)
    }

    // MARK: - Change Confirmation Card

    private func changeConfirmationCard(for change: ProposedChange) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: change.type == .updateGoals ? "target" : "person.crop.circle.fill")
                    .font(.system(size: 16, weight: .black))
                    .foregroundStyle(accentColor)
                    .frame(width: 30, height: 30)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(accentColor.opacity(0.16))
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(change.type == .updateGoals ? "Goal adjustment" : "Profile adjustment")
                        .font(.system(size: 16, weight: .black, design: .rounded))
                        .foregroundStyle(.primary)

                    Text("Review before it changes your plan.")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }

            Text(change.description)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 9) {
                ForEach(Array(change.changes.keys.sorted()), id: \.self) { key in
                    if let value = change.changes[key] {
                        changeRow(key: key, value: value)
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(HomeDashboardStyle.Palette.field(for: colorScheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
            )

            HStack(spacing: 10) {
                Button {
                    rejectChange()
                } label: {
                    Text("Not now")
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(.primary.opacity(0.78))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(HomeDashboardStyle.Palette.field(for: colorScheme))
                        )
                }
                .buttonStyle(.plain)

                Button {
                    applyChange(change)
                } label: {
                    Text("Apply")
                        .font(.system(size: 15, weight: .black, design: .rounded))
                        .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(accentColor)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(HomeDashboardStyle.Palette.tintedPanel(accentColor, for: colorScheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
        )
    }

    private func changeRow(key: String, value: ChangeValue) -> some View {
        HStack(spacing: 10) {
            Image(systemName: iconName(forChangeKey: key))
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(color(forChangeKey: key))
                .frame(width: 28, height: 28)
                .background(Circle().fill(color(forChangeKey: key).opacity(0.15)))

            VStack(alignment: .leading, spacing: 2) {
                Text(formatKeyName(key))
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(.secondary)

                Text(formatValue(value, for: key))
                    .font(.system(size: 17, weight: .black, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.76)
            }

            Spacer()
        }
    }

    private func formatKeyName(_ key: String) -> String {
        switch key {
        case "calories": return "Calories"
        case "protein": return "Protein"
        case "carbs": return "Carbs"
        case "fat": return "Fat"
        case "fiber": return "Fiber"
        case "weight": return "Weight"
        case "goalWeight": return "Goal Weight"
        case "activityLevel": return "Activity Level"
        default: return key.capitalized
        }
    }

    private func formatValue(_ value: ChangeValue, for key: String) -> String {
        switch value {
        case .int(let v):
            if key == "calories" {
                return "\(v) kcal"
            } else if ["protein", "carbs", "fat", "fiber"].contains(key) {
                return "\(v)g"
            } else if ["weight", "goalWeight"].contains(key) {
                return "\(v) lbs"
            }
            return "\(v)"
        case .double(let v):
            if ["protein", "carbs", "fat", "fiber"].contains(key) {
                return "\(Int(v.rounded()))g"
            }
            return String(format: "%.1f", v)
        case .string(let v):
            return v.capitalized
        }
    }

    // MARK: - Input Bar

    private var inputBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                TextField("Ask for a plan...", text: $inputText)
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                    .focused($isInputFocused)
                    .submitLabel(.send)
                    .textInputAutocapitalization(.sentences)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .homeDashboardField(cornerRadius: 22, isActive: isInputFocused)
                    .tint(accentColor)
                    .onSubmit {
                        sendMessage()
                    }

                Button {
                    sendMessage()
                } label: {
                    Group {
                        if isProcessing {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        } else {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 16, weight: .bold))
                        }
                    }
                    .frame(width: 40, height: 40)
                    .foregroundStyle(canSendMessage ? .white : HomeDashboardStyle.Palette.tertiaryText(for: colorScheme))
                    .background(
                        Circle()
                            .fill(canSendMessage ? accentColor : HomeDashboardStyle.Palette.chrome(for: colorScheme))
                    )
                    .overlay(
                        Circle()
                            .stroke(
                                canSendMessage
                                    ? .white.opacity(0.34)
                                    : HomeDashboardStyle.Palette.softBorder(for: colorScheme),
                                lineWidth: 1
                            )
                    )
                }
                .disabled(!canSendMessage)
                .buttonStyle(.plain)
                .accessibilityLabel("Send coach message")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private var canSendMessage: Bool {
        !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isProcessing
    }

    private func dismissKeyboard() {
        isInputFocused = false
    }

    private func updateKeyboardLift(
        from notification: Notification,
        bottomSafeArea: CGFloat,
        containerBottom: CGFloat
    ) {
        if let duration = notification.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double {
            keyboardAnimationDuration = duration
        }

        guard notification.name != UIResponder.keyboardWillHideNotification,
              let keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else {
            keyboardLift = 0
            return
        }

        let keyboardOverlap = max(0, containerBottom - keyboardFrame.minY)
        keyboardLift = max(0, keyboardOverlap - bottomSafeArea)
    }

    private func prepareCoachScreenAfterAppear() {
        if didWarmCoachScreen == false {
            didWarmCoachScreen = true
            Task.detached(priority: .utility) {
                await SupabaseCoachService.prewarmPromptTemplate()
            }
        }

        let hasExistingConversation = !messages.isEmpty
        Task.detached(priority: .utility) {
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            PostHogSDK.shared.capture("coach_viewed", properties: [
                "has_existing_conversation": hasExistingConversation
            ])
        }
    }

    // MARK: - Shared Coach UI

    private func coachHeader(compact: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: compact ? 3 : 5) {
                Text(compact ? "Coach" : "AI Coach")
                    .font(.system(size: compact ? 34 : 40, weight: .black, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)

                if compact {
                    Text(coachStatusText)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }
            }

            Spacer()

            if conversationIsActive {
                Button {
                    clearConversation()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(HomeDashboardStyle.Palette.chrome(for: colorScheme)))
                        .overlay(Circle().stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(isProcessing)
                .opacity(isProcessing ? 0.52 : 1)
                .accessibilityLabel("Clear conversation")
            }
        }
    }

    private func iconName(forChangeKey key: String) -> String {
        switch key {
        case "calories": return "flame.fill"
        case "protein": return "bolt.fill"
        case "carbs": return "leaf.fill"
        case "fat": return "drop.fill"
        case "weight", "goalWeight": return "scalemass.fill"
        case "activityLevel": return "figure.run"
        default: return "slider.horizontal.3"
        }
    }

    private func color(forChangeKey key: String) -> Color {
        switch key {
        case "calories": return HomeDashboardStyle.Palette.orange
        case "protein": return HomeDashboardStyle.Palette.protein
        case "carbs": return HomeDashboardStyle.Palette.carbs
        case "fat": return HomeDashboardStyle.Palette.fat
        case "weight", "goalWeight": return HomeDashboardStyle.Palette.blue
        case "activityLevel": return HomeDashboardStyle.Palette.mint
        default: return accentColor
        }
    }

    private func clearConversation() {
        let messagesCleared = messages.count
        PostHogSDK.shared.capture("coach_conversation_cleared", properties: [
            "messages_cleared": messagesCleared
        ])
        messages = []
        pendingChange = nil
    }

    // MARK: - Coach Data

    private var conversationIsActive: Bool {
        !messages.isEmpty || pendingChange != nil
    }

    private var coachStatusText: String {
        "Ready"
    }

    private var coachPrompts: [CoachPromptItem] {
        [
            CoachPromptItem(
                id: "checkin",
                title: "Today check",
                prompt: "How am I doing today?",
                systemImage: "chart.line.uptrend.xyaxis",
                color: HomeDashboardStyle.Palette.mint
            ),
            CoachPromptItem(
                id: "protein",
                title: "Protein tune",
                prompt: "Should I adjust my protein goal?",
                systemImage: "bolt.fill",
                color: HomeDashboardStyle.Palette.protein
            ),
            CoachPromptItem(
                id: "dinner",
                title: "Dinner move",
                prompt: "What should I eat for dinner?",
                systemImage: "fork.knife",
                color: HomeDashboardStyle.Palette.orange
            ),
            CoachPromptItem(
                id: "macros",
                title: "Macro read",
                prompt: "Help me understand my macros",
                systemImage: "chart.pie.fill",
                color: HomeDashboardStyle.Palette.carbs
            )
        ]
    }

    private var promptGridColumns: [GridItem] {
        [
            GridItem(.flexible(), spacing: 10),
            GridItem(.flexible(), spacing: 10)
        ]
    }

    // MARK: - Actions

    private func sendMessage() {
        let messageText = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !messageText.isEmpty, !isProcessing else { return }

        let conversationHistory = messages
        let userMessage = ChatMessage(role: .user, content: messageText)
        messages.append(userMessage)
        inputText = ""
        isProcessing = true

        // Track message sent
        PostHogSDK.shared.capture("coach_message_sent", properties: [
            "message_length": messageText.count,
            "conversation_length": messages.count
        ])

        let request = CoachMessageRequest(
            userMessage: messageText,
            conversationHistory: conversationHistory,
            userContext: buildUserContext()
        )
        let coachService = coachService

        Task.detached(priority: .userInitiated) {
            do {
                let response = try await coachService.sendMessage(request)

                await MainActor.run {
                    let assistantMessage = ChatMessage(role: .assistant, content: response.message)
                    animatingMessageId = assistantMessage.id
                    messages.append(assistantMessage)
                    pendingChange = response.proposedChange
                    isProcessing = false

                    // Track response received
                    PostHogSDK.shared.capture("coach_response_received", properties: [
                        "has_proposed_change": response.proposedChange != nil,
                        "change_type": response.proposedChange?.type.rawValue ?? "none"
                    ])
                }
            } catch {
                await MainActor.run {
                    let errorMsg = ChatMessage(role: .assistant, content: fallbackCoachMessage(for: error))
                    animatingMessageId = errorMsg.id
                    messages.append(errorMsg)
                    isProcessing = false
                    if shouldShowAlert(for: error) {
                        errorMessage = error.localizedDescription
                        showError = true
                    }

                    // Track response failed
                    var properties: [String: Any] = [
                        "error": error.localizedDescription
                    ]
                    if let coachError = error as? CoachServiceError,
                       let diagnostic = coachError.diagnosticSummary {
                        properties["diagnostic"] = diagnostic
                    }
                    PostHogSDK.shared.capture("coach_response_failed", properties: properties)
                }
            }
        }
    }

    private func fallbackCoachMessage(for error: Error) -> String {
        if let coachError = error as? CoachServiceError {
            switch coachError {
            case .emptyMessageContent:
                return "I did not get a complete answer back. Send that again and I will retry it."
            case .apiError:
                return "I could not reach the coach service. Try again in a moment."
            case .missingAPIKey, .missingPromptTemplate, .invalidResponse:
                break
            }
        }

        return "Sorry, I couldn't process that request. Please try again."
    }

    private func shouldShowAlert(for error: Error) -> Bool {
        if error is URLError {
            return false
        }

        if let coachError = error as? CoachServiceError {
            switch coachError {
            case .emptyMessageContent, .apiError:
                return false
            case .missingAPIKey, .missingPromptTemplate, .invalidResponse:
                return true
            }
        }

        return true
    }

    private func buildUserContext() -> CoachUserContext {
        let timeFormatter = DateFormatter()
        timeFormatter.timeStyle = .short

        let todayMeals = nutritionStore.meals.map { meal in
            CoachMealSummary(
                title: meal.title,
                calories: meal.totals.calories,
                protein: meal.totals.proteinGrams,
                carbs: meal.totals.carbGrams,
                fat: meal.totals.fatGrams,
                fiber: meal.totals.fiberGrams,
                time: timeFormatter.string(from: meal.createdAt)
            )
        }

        // Determine goal type
        let goalType: String
        let weightDiff = nutritionStore.goalWeightLbs - nutritionStore.weightLbs
        if weightDiff < -5 {
            goalType = "lose weight"
        } else if weightDiff > 5 {
            goalType = "gain weight"
        } else {
            goalType = "maintain weight"
        }

        return CoachUserContext(
            displayName: nutritionStore.displayName,
            age: nutritionStore.age,
            gender: nutritionStore.gender,
            heightFeet: nutritionStore.heightFeet,
            heightInches: nutritionStore.heightInches,
            weightLbs: nutritionStore.weightLbs,
            goalWeightLbs: nutritionStore.goalWeightLbs,
            activityLevel: nutritionStore.activityLevel,
            goalType: goalType,
            calorieGoal: nutritionStore.goals.calories,
            proteinGoal: nutritionStore.goals.proteinGrams,
            carbGoal: nutritionStore.goals.carbGrams,
            fatGoal: nutritionStore.goals.fatGrams,
            fiberGoal: nutritionStore.goals.fiberGrams,
            todayCalories: nutritionStore.totals.calories,
            todayProtein: nutritionStore.totals.proteinGrams,
            todayCarbs: nutritionStore.totals.carbGrams,
            todayFat: nutritionStore.totals.fatGrams,
            todayFiber: nutritionStore.totals.fiberGrams,
            todayMeals: todayMeals
        )
    }

    private func applyChange(_ change: ProposedChange) {
        // Track change accepted
        PostHogSDK.shared.capture("coach_change_accepted", properties: [
            "change_type": change.type.rawValue,
            "changes_made": Array(change.changes.keys)
        ])

        switch change.type {
        case .updateGoals:
            applyGoalsChange(change.changes)
        case .updateProfile:
            applyProfileChange(change.changes)
        }

        // Add confirmation message
        let confirmMessage = ChatMessage(role: .assistant, content: "Done! I've updated your \(change.type == .updateGoals ? "nutrition goals" : "profile"). Your changes are now active.")
        animatingMessageId = confirmMessage.id
        messages.append(confirmMessage)
        pendingChange = nil
    }

    private func applyGoalsChange(_ changes: [String: ChangeValue]) {
        var updatedGoals = nutritionStore.goals

        if let calories = changes["calories"]?.intValue {
            updatedGoals.calories = calories
        }
        if let protein = changes["protein"]?.doubleValue {
            updatedGoals.proteinGrams = protein
        }
        if let carbs = changes["carbs"]?.doubleValue {
            updatedGoals.carbGrams = carbs
        }
        if let fat = changes["fat"]?.doubleValue {
            updatedGoals.fatGrams = fat
        }
        if let fiber = changes["fiber"]?.doubleValue {
            updatedGoals.fiberGrams = fiber
        }

        nutritionStore.updateGoals(updatedGoals)

        // Sync to database
        if let userId = authManager.currentUserId {
            Task {
                let dbGoals = DBNutritionGoals(
                    userId: userId,
                    calories: updatedGoals.calories,
                    proteinGrams: updatedGoals.proteinGrams,
                    carbGrams: updatedGoals.carbGrams,
                    fatGrams: updatedGoals.fatGrams,
                    fiberGrams: updatedGoals.fiberGrams,
                    updatedAt: nil
                )
                try? await DatabaseService.shared.updateGoals(dbGoals)
            }
        }
    }

    private func applyProfileChange(_ changes: [String: ChangeValue]) {
        var needsDBUpdate = false

        if let weight = changes["weight"]?.intValue {
            nutritionStore.updateWeight(weight)
            needsDBUpdate = true
        }
        if let goalWeight = changes["goalWeight"]?.intValue {
            nutritionStore.updateGoalWeight(goalWeight)
            needsDBUpdate = true
        }
        if let activityLevelStr = changes["activityLevel"]?.stringValue {
            nutritionStore.updateActivityLevel(activityLevelStr)
            needsDBUpdate = true
        }

        // Sync to database
        if needsDBUpdate, let userId = authManager.currentUserId {
            Task {
                if var profile = try? await DatabaseService.shared.fetchProfile(userId: userId) {
                    if let weight = changes["weight"]?.intValue {
                        profile.weightLbs = weight
                    }
                    if let goalWeight = changes["goalWeight"]?.intValue {
                        profile.goalWeightLbs = goalWeight
                    }
                    if let activityLevelStr = changes["activityLevel"]?.stringValue,
                       let activityLevel = ActivityLevel(rawValue: activityLevelStr) {
                        profile.activityLevel = activityLevel
                    }
                    try? await DatabaseService.shared.updateProfile(profile)
                }
            }
        }
    }

    private func rejectChange() {
        // Track change rejected
        if let change = pendingChange {
            PostHogSDK.shared.capture("coach_change_rejected", properties: [
                "change_type": change.type.rawValue
            ])
        }

        let rejectMessage = ChatMessage(role: .assistant, content: "No problem! Let me know if you'd like to make any other adjustments.")
        animatingMessageId = rejectMessage.id
        messages.append(rejectMessage)
        pendingChange = nil
    }
}

// MARK: - Typewriter Text

private struct TypewriterText: View {
    let fullText: String
    var onComplete: (() -> Void)? = nil

    @State private var displayedText: String = ""
    @State private var currentIndex: Int = 0

    private let charactersPerTick: Int = 3
    private let tickInterval: TimeInterval = 0.015

    var body: some View {
        Text(displayedText)
            .onAppear {
                startTyping()
            }
    }

    private func startTyping() {
        displayedText = ""
        currentIndex = 0
        scheduleNextTick()
    }

    private func scheduleNextTick() {
        guard currentIndex < fullText.count else {
            onComplete?()
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + tickInterval) {
            let endIndex = min(currentIndex + charactersPerTick, fullText.count)
            let startIdx = fullText.index(fullText.startIndex, offsetBy: currentIndex)
            let endIdx = fullText.index(fullText.startIndex, offsetBy: endIndex)
            displayedText += String(fullText[startIdx..<endIdx])
            currentIndex = endIndex
            scheduleNextTick()
        }
    }
}

// MARK: - Preview

struct AssistantView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            AssistantView()
                .environmentObject(NutritionStore.preview)
                .environmentObject(AuthManager.shared)
        }
    }
}
