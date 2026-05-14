import SwiftUI
import PostHog

struct AssistantView: View {
    @EnvironmentObject var nutritionStore: NutritionStore
    @EnvironmentObject var authManager: AuthManager

    @State private var messages: [ChatMessage] = []
    @State private var inputText: String = ""
    @State private var isProcessing: Bool = false
    @State private var pendingChange: ProposedChange? = nil
    @State private var showError: Bool = false
    @State private var errorMessage: String = ""
    @State private var animatingMessageIds: Set<UUID> = []
    @State private var typingAnimationActive: Bool = false
    @FocusState private var isInputFocused: Bool

    private let coachService: AICoaching = SupabaseCoachService()
    private let accentColor = Color(red: 0.35, green: 0.78, blue: 0.48)

    var body: some View {
        VStack(spacing: 0) {
            if messages.isEmpty && pendingChange == nil {
                welcomeView
            } else {
                chatView
            }

            inputBar
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Coach")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Error", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
        .toolbar {
            if !messages.isEmpty || pendingChange != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        let messagesCleared = messages.count
                        PostHogSDK.shared.capture("coach_conversation_cleared", properties: [
                            "messages_cleared": messagesCleared
                        ])
                        messages = []
                        pendingChange = nil
                        animatingMessageIds.removeAll()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(accentColor)
                    }
                }
            }
        }
        .onAppear {
            PostHogSDK.shared.capture("coach_viewed", properties: [
                "has_existing_conversation": !messages.isEmpty
            ])
        }
    }

    // MARK: - Welcome View

    private var welcomeView: some View {
        ScrollView {
            VStack(spacing: 24) {
                Spacer()
                    .frame(height: 40)

                // Coach avatar
                Circle()
                    .fill(accentColor.opacity(0.15))
                    .frame(width: 80, height: 80)
                    .overlay(
                        Image(systemName: "figure.run")
                            .font(.system(size: 36, weight: .medium))
                            .foregroundStyle(accentColor)
                    )

                VStack(spacing: 8) {
                    Text("Hi, I'm your Coach!")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)

                    Text("I can help you with nutrition advice, adjust your goals, and keep you on track.")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }

                // Suggested prompts
                VStack(spacing: 12) {
                    Text("Try asking:")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.tertiary)

                    VStack(spacing: 10) {
                        suggestedPrompt("How am I doing today?")
                        suggestedPrompt("Should I adjust my protein goal?")
                        suggestedPrompt("What should I eat for dinner?")
                        suggestedPrompt("Help me understand my macros")
                    }
                }
                .padding(.top, 16)

                Spacer()
            }
            .padding(.horizontal, 20)
        }
    }

    private func suggestedPrompt(_ text: String) -> some View {
        Button {
            PostHogSDK.shared.capture("coach_suggested_prompt_tapped", properties: [
                "prompt_text": text
            ])
            inputText = text
            sendMessage()
        } label: {
            HStack {
                Text(text)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)

                Spacer()

                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 20))
                    .foregroundStyle(accentColor)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Chat View

    private var chatView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 16) {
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
                .padding(.bottom, 20)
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
        }
    }

    private func scrollToBottom(proxy: ScrollViewProxy) {
        withAnimation(.easeOut(duration: 0.3)) {
            if isProcessing {
                proxy.scrollTo("typing", anchor: .bottom)
            } else if pendingChange != nil {
                proxy.scrollTo("pending-change", anchor: .bottom)
            } else if let lastMessage = messages.last {
                proxy.scrollTo(lastMessage.id, anchor: .bottom)
            }
        }
    }

    private func chatBubble(for message: ChatMessage) -> some View {
        HStack {
            if message.role == .user {
                Spacer(minLength: 60)
            }

            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 4) {
                Group {
                    if message.role == .assistant && animatingMessageIds.contains(message.id) {
                        TypewriterText(
                            fullText: message.content,
                            onComplete: {
                                animatingMessageIds.remove(message.id)
                            }
                        )
                    } else {
                        Text(message.content)
                    }
                }
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(message.role == .user ? .white : .primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(message.role == .user ? accentColor : Color(uiColor: .secondarySystemGroupedBackground))
                )

                Text(message.timestamp, style: .time)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)
            }

            if message.role == .assistant {
                Spacer(minLength: 60)
            }
        }
    }

    private var typingIndicator: some View {
        HStack {
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(Color.secondary)
                        .frame(width: 8, height: 8)
                        .opacity(0.6)
                        .offset(y: typingAnimationActive ? -2 : 2)
                        .animation(
                            .easeInOut(duration: 0.4)
                                .repeatForever(autoreverses: true)
                                .delay(Double(index) * 0.15),
                            value: typingAnimationActive
                        )
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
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

    // MARK: - Change Confirmation Card

    private func changeConfirmationCard(for change: ProposedChange) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(accentColor)

                Text("Suggested Change")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
            }

            Text(change.description)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)

            // Show what will change
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(change.changes.keys.sorted()), id: \.self) { key in
                    if let value = change.changes[key] {
                        changeRow(key: key, value: value)
                    }
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(uiColor: .tertiarySystemGroupedBackground))
            )

            HStack(spacing: 12) {
                Button {
                    rejectChange()
                } label: {
                    Text("Not now")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color(uiColor: .tertiarySystemGroupedBackground))
                        )
                }

                Button {
                    applyChange(change)
                } label: {
                    Text("Apply")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(accentColor)
                        )
                }
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
    }

    private func changeRow(key: String, value: ChangeValue) -> some View {
        HStack {
            Text(formatKeyName(key))
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)

            Spacer()

            Text(formatValue(value, for: key))
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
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
        VStack(spacing: 0) {
            Divider()

            HStack(spacing: 12) {
                TextField("Ask your coach...", text: $inputText, axis: .vertical)
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)
                    .focused($isInputFocused)
                    .lineLimit(1...5)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(Color(uiColor: .tertiarySystemGroupedBackground))
                    )
                    .tint(accentColor)
                    .disabled(isProcessing)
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
                    .foregroundStyle(.white)
                    .background(
                        Circle()
                            .fill(canSendMessage ? accentColor : accentColor.opacity(0.4))
                    )
                }
                .disabled(!canSendMessage)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(uiColor: .systemGroupedBackground))
        }
    }

    private var canSendMessage: Bool {
        !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isProcessing
    }

    // MARK: - Actions

    private func sendMessage() {
        let messageText = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !messageText.isEmpty else { return }

        // Clear any in-progress typewriter animations
        animatingMessageIds.removeAll()

        let userMessage = ChatMessage(role: .user, content: messageText)
        messages.append(userMessage)
        inputText = ""
        isProcessing = true
        isInputFocused = false

        // Track message sent
        PostHogSDK.shared.capture("coach_message_sent", properties: [
            "message_length": messageText.count,
            "conversation_length": messages.count
        ])

        Task {
            do {
                let context = buildUserContext()
                let request = CoachMessageRequest(
                    userMessage: messageText,
                    conversationHistory: Array(messages.dropLast()),
                    userContext: context
                )

                let response = try await coachService.sendMessage(request)

                await MainActor.run {
                    let assistantMessage = ChatMessage(role: .assistant, content: response.message)
                    animatingMessageIds.insert(assistantMessage.id)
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
                    let errorMsg = ChatMessage(role: .assistant, content: "Sorry, I couldn't process that request. Please try again.")
                    messages.append(errorMsg)
                    isProcessing = false
                    errorMessage = error.localizedDescription
                    showError = true

                    // Track response failed
                    PostHogSDK.shared.capture("coach_response_failed", properties: [
                        "error": error.localizedDescription
                    ])
                }
            }
        }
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
        messages.append(rejectMessage)
        pendingChange = nil
    }
}

// MARK: - TypewriterText

private struct TypewriterText: View {
    let fullText: String
    let onComplete: () -> Void

    @State private var displayedCharacters: Int = 0
    @State private var timer: Timer?

    // Base speed: ~40 chars/sec, adaptive for long messages
    private var charactersPerSecond: Double {
        let length = fullText.count
        if length > 400 {
            return 120 // Very long messages: faster
        } else if length > 200 {
            return 80 // Long messages: medium-fast
        } else {
            return 40 // Normal messages: standard speed
        }
    }

    private var timerInterval: Double {
        1.0 / charactersPerSecond
    }

    var body: some View {
        Text(String(fullText.prefix(displayedCharacters)))
            .onAppear {
                startTyping()
            }
            .onDisappear {
                stopTyping()
            }
    }

    private func startTyping() {
        displayedCharacters = 0
        timer = Timer.scheduledTimer(withTimeInterval: timerInterval, repeats: true) { _ in
            if displayedCharacters < fullText.count {
                displayedCharacters += 1
            } else {
                stopTyping()
                onComplete()
            }
        }
    }

    private func stopTyping() {
        timer?.invalidate()
        timer = nil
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
