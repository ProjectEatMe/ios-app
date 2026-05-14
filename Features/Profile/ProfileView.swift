import SwiftUI
import PostHog

private enum GoalField: Hashable {
    case calories
    case protein
    case carbs
    case fat
    case fiber
}

private enum ProfileField: Hashable {
    case age
    case weight
    case heightFeet
    case heightInches
}

struct ProfileView: View {
    @EnvironmentObject private var nutritionStore: NutritionStore
    @ObservedObject private var authManager = AuthManager.shared
    @ObservedObject private var notificationService = NotificationService.shared
    @State private var showSignOutAlert = false
    @State private var showDeleteAccountAlert = false
    @State private var isDeletingAccount = false
    @State private var caloriesInput = ""
    @State private var proteinInput = ""
    @State private var carbsInput = ""
    @State private var fatInput = ""
    @State private var fiberInput = ""
    @State private var editingGoalField: GoalField?
    @FocusState private var focusedGoalField: GoalField?

    // Profile data - reads from cached NutritionStore values
    private var displayName: String { nutritionStore.displayName }
    private var memberSince: String { nutritionStore.memberSince }
    private var age: Int { nutritionStore.age }
    private var weightLbs: Int { nutritionStore.weightLbs }
    private var heightFeet: Int { nutritionStore.heightFeet }
    private var heightInches: Int { nutritionStore.heightInches }

    // Profile editing
    @State private var ageInput = ""
    @State private var weightInput = ""
    @State private var heightFeetInput = ""
    @State private var heightInchesInput = ""
    @State private var editingProfileField: ProfileField?
    @FocusState private var focusedProfileField: ProfileField?

    // Height picker
    @State private var showHeightPicker = false
    @State private var tempHeightFeet: Int = 5
    @State private var tempHeightInches: Int = 9

    // Weight picker
    @State private var showWeightPicker = false
    @State private var tempWeight: Int = 150

    // Activity level picker
    @State private var showActivityLevelPicker = false
    @State private var tempActivityLevel: ActivityLevel = .moderate

    // Goal weight picker
    @State private var showGoalWeightPicker = false
    @State private var tempGoalWeight: Int = 150

    private var minimumHealthyWeight: Int {
        NutritionCalculator.HealthyWeightValidator.minimumHealthyWeight(
            heightFeet: nutritionStore.heightFeet,
            heightInches: nutritionStore.heightInches,
            gender: Gender(rawValue: nutritionStore.gender)
        )
    }

    // Weekly rate picker
    @State private var showRateOfChangePicker = false
    @State private var tempWeeklyRate: Double = 1.0

    // Account management sheet
    @State private var showAccountSheet = false

    // Feedback sheet
    @State private var showFeedbackSheet = false
    @State private var feedbackText = ""
    @State private var isSubmittingFeedback = false
    @FocusState private var isFeedbackFocused: Bool

    // Goal contradiction alert
    @State private var showGoalContradictionAlert = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 24) {
                profileHeader
                goalsCard
                weightGoalsCard
                settingsCard
                accountSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 120)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .toolbar(.hidden, for: .navigationBar)
        .onTapGesture {
            // Dismiss keyboard when tapping outside
            focusedGoalField = nil
            focusedProfileField = nil
        }
        .onAppear {
            PostHogSDK.shared.capture("profile_viewed")
            syncGoalInputs()
            syncProfileInputs()
        }
        .onChange(of: nutritionStore.isProfileLoaded) {
            syncProfileInputs()
        }
        .onChange(of: nutritionStore.goals) {
            syncGoalInputs()
        }
        .onChange(of: focusedGoalField) { _, newValue in
            if newValue == nil, let editingGoalField {
                finishEditing(field: editingGoalField)
            }
        }
        .onChange(of: focusedProfileField) { _, newValue in
            if newValue == nil, let editingProfileField {
                finishEditingProfile(field: editingProfileField)
            }
        }
        .sheet(isPresented: $showHeightPicker) {
            heightPickerSheet
                .presentationDetents([.height(280)])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showWeightPicker) {
            weightPickerSheet
                .presentationDetents([.height(280)])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showActivityLevelPicker) {
            activityLevelPickerSheet
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showGoalWeightPicker) {
            goalWeightPickerSheet
                .presentationDetents([.height(320)])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showRateOfChangePicker) {
            rateOfChangePickerSheet
                .presentationDetents([.height(380)])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showAccountSheet) {
            accountManagementSheet
                .presentationDetents([.height(280)])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showFeedbackSheet) {
            feedbackSheet
                .presentationDetents([.height(340)])
                .presentationDragIndicator(.visible)
        }
        .alert("Log Out", isPresented: $showSignOutAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Log Out", role: .destructive) {
                Task {
                    try? await authManager.signOut()
                }
            }
        } message: {
            Text("Are you sure you want to log out?")
        }
        .alert("Delete Account", isPresented: $showDeleteAccountAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                Task {
                    isDeletingAccount = true
                    do {
                        try await authManager.deleteAccount()
                    } catch {
                        print("Failed to delete account: \(error)")
                    }
                    isDeletingAccount = false
                }
            }
        } message: {
            Text("This will permanently delete your account and all your data including meals, photos, and goals. This action cannot be undone.")
        }
        .alert("Goal Conflict", isPresented: $showGoalContradictionAlert) {
            Button("OK", role: .cancel) {
                nutritionStore.goalContradictionMessage = nil
            }
        } message: {
            Text(nutritionStore.goalContradictionMessage ?? "Your calorie goal conflicts with your weight goal.")
        }
        .onChange(of: nutritionStore.goalContradictionMessage) { _, message in
            if message != nil {
                showGoalContradictionAlert = true
            }
        }
    }

    // MARK: - Height Picker Sheet

    private var heightPickerSheet: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") {
                    showHeightPicker = false
                }
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(.secondary)

                Spacer()

                Text("Height")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))

                Spacer()

                Button("Done") {
                    let oldHeightFeet = heightFeet
                    let oldHeightInches = heightInches
                    nutritionStore.updateProfile(age: age, weightLbs: weightLbs, heightFeet: tempHeightFeet, heightInches: tempHeightInches)
                    heightFeetInput = String(tempHeightFeet)
                    heightInchesInput = String(tempHeightInches)
                    showHeightPicker = false
                    if tempHeightFeet != oldHeightFeet || tempHeightInches != oldHeightInches {
                        PostHogSDK.shared.capture("profile_setting_changed", properties: [
                            "setting_name": "height",
                            "old_value": "\(oldHeightFeet)'\(oldHeightInches)\"",
                            "new_value": "\(tempHeightFeet)'\(tempHeightInches)\""
                        ])
                    }
                    Task {
                        await saveProfileToDB()
                    }
                }
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(accentColor)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 8)

            HStack(spacing: 0) {
                Picker("Feet", selection: $tempHeightFeet) {
                    ForEach(3...8, id: \.self) { feet in
                        Text("\(feet) ft")
                            .tag(feet)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)

                Picker("Inches", selection: $tempHeightInches) {
                    ForEach(0...11, id: \.self) { inches in
                        Text("\(inches) in")
                            .tag(inches)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 20)
        }
    }

    // MARK: - Weight Picker Sheet

    private var weightPickerSheet: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") {
                    showWeightPicker = false
                }
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(.secondary)

                Spacer()

                Text("Weight")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))

                Spacer()

                Button("Done") {
                    let oldWeight = weightLbs
                    nutritionStore.updateProfile(age: age, weightLbs: tempWeight, heightFeet: heightFeet, heightInches: heightInches)
                    weightInput = String(tempWeight)
                    showWeightPicker = false
                    if tempWeight != oldWeight {
                        PostHogSDK.shared.capture("profile_setting_changed", properties: [
                            "setting_name": "weight",
                            "old_value": oldWeight,
                            "new_value": tempWeight
                        ])
                    }
                    Task {
                        await saveProfileToDB()
                        // If weight changed, also log it as a weight entry for the chart
                        if tempWeight != oldWeight {
                            await nutritionStore.logWeight(tempWeight, userId: authManager.currentUserId)
                        }
                    }
                }
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(accentColor)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 8)

            Picker("Weight", selection: $tempWeight) {
                ForEach(60...400, id: \.self) { lbs in
                    Text("\(lbs) lbs").tag(lbs)
                }
            }
            .pickerStyle(.wheel)
            .frame(height: 180)
            .padding(.horizontal, 20)
        }
    }

    // MARK: - Activity Level Picker Sheet

    private var activityLevelPickerSheet: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") {
                    showActivityLevelPicker = false
                }
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(.secondary)

                Spacer()

                Text("Activity Level")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))

                Spacer()

                Button("Done") {
                    let oldActivityLevel = nutritionStore.activityLevel
                    nutritionStore.updateActivityLevel(tempActivityLevel.displayName)
                    showActivityLevelPicker = false
                    if tempActivityLevel.displayName != oldActivityLevel {
                        PostHogSDK.shared.capture("profile_setting_changed", properties: [
                            "setting_name": "activity_level",
                            "old_value": oldActivityLevel,
                            "new_value": tempActivityLevel.displayName
                        ])
                    }
                    Task {
                        await saveActivityLevelToDB(tempActivityLevel)
                    }
                }
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(accentColor)
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 24)

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(ActivityLevel.allCases, id: \.self) { level in
                        Button {
                            tempActivityLevel = level
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(level.displayName)
                                        .font(.system(size: 16, weight: .medium, design: .rounded))
                                        .foregroundStyle(.primary)
                                    Text(level.description)
                                        .font(.system(size: 13, weight: .regular, design: .rounded))
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                if tempActivityLevel == level {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(accentColor)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(tempActivityLevel == level ? accentColor.opacity(0.1) : Color(uiColor: .tertiarySystemGroupedBackground))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        }
    }

    // MARK: - Goal Weight Picker Sheet

    private var goalWeightPickerSheet: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") {
                    showGoalWeightPicker = false
                }
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(.secondary)

                Spacer()

                Text("Goal Weight")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))

                Spacer()

                Button("Done") {
                    let oldGoalWeight = nutritionStore.goalWeightLbs
                    nutritionStore.updateGoalWeight(tempGoalWeight)
                    showGoalWeightPicker = false
                    if tempGoalWeight != oldGoalWeight {
                        PostHogSDK.shared.capture("profile_setting_changed", properties: [
                            "setting_name": "goal_weight",
                            "old_value": oldGoalWeight,
                            "new_value": tempGoalWeight
                        ])
                    }
                    Task {
                        await saveGoalWeightToDB()
                    }
                }
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(accentColor)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 8)

            Picker("Goal Weight", selection: $tempGoalWeight) {
                ForEach(minimumHealthyWeight...400, id: \.self) { lbs in
                    Text("\(lbs) lbs").tag(lbs)
                }
            }
            .pickerStyle(.wheel)
            .frame(height: 180)
            .padding(.horizontal, 20)

            // Show gain/lose message
            if tempGoalWeight != weightLbs {
                let difference = abs(tempGoalWeight - weightLbs)
                let action = tempGoalWeight > weightLbs ? "Gain" : "Lose"
                Text("\(action) \(difference) lbs")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(tempGoalWeight > weightLbs ? .green : .blue)
                    .padding(.bottom, 16)
            } else {
                Text("Maintain current weight")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 16)
            }
        }
    }

    // MARK: - Rate of Change Picker Sheet

    private var rateOfChangePickerSheet: some View {
        let goalWeightLbs = nutritionStore.goalWeightLbs
        let weightDifference = abs(goalWeightLbs - weightLbs)
        let weeksToGoal = tempWeeklyRate > 0 ? Double(weightDifference) / tempWeeklyRate : 0
        let daysToGoal = Int(weeksToGoal * 7)

        return VStack(spacing: 16) {
            HStack {
                Button("Cancel") {
                    showRateOfChangePicker = false
                }
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(.secondary)

                Spacer()

                Text("Weekly Rate")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))

                Spacer()

                Button("Done") {
                    let oldWeeklyRate = nutritionStore.weeklyWeightChangeRate
                    nutritionStore.updateWeeklyWeightChangeRate(tempWeeklyRate)
                    showRateOfChangePicker = false
                    if tempWeeklyRate != oldWeeklyRate {
                        PostHogSDK.shared.capture("profile_setting_changed", properties: [
                            "setting_name": "weekly_rate",
                            "old_value": oldWeeklyRate,
                            "new_value": tempWeeklyRate
                        ])
                    }
                    Task {
                        await saveWeeklyRateToDB()
                    }
                }
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(accentColor)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            Text(String(format: "%.1f lbs/week", tempWeeklyRate))
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .foregroundStyle(Color(red: 0.55, green: 0.35, blue: 0.85))

            Slider(value: $tempWeeklyRate, in: 0.2...3.0, step: 0.1)
                .tint(Color(red: 0.55, green: 0.35, blue: 0.85))
                .padding(.horizontal, 32)

            // Time estimate box
            VStack(spacing: 4) {
                Text("You will reach your goal in")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)

                if daysToGoal < 30 {
                    Text("\(daysToGoal) days")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                } else {
                    let months = daysToGoal / 30
                    let remainingDays = daysToGoal % 30
                    if remainingDays == 0 {
                        Text("\(months) month\(months == 1 ? "" : "s")")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                    } else {
                        Text("\(months) month\(months == 1 ? "" : "s") \(remainingDays) days")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color(uiColor: .tertiarySystemGroupedBackground))
            .cornerRadius(12)
            .padding(.horizontal, 20)

            // Warning for fast weight change
            if tempWeeklyRate > 2.0 {
                Text("Fast weight \(goalWeightLbs > weightLbs ? "gain" : "loss") may lead to \(goalWeightLbs > weightLbs ? "excess fat" : "muscle loss")")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()
        }
    }

    // MARK: - Profile Header

    private var profileHeader: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.35, green: 0.78, blue: 0.48), Color(red: 0.28, green: 0.65, blue: 0.40)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 88, height: 88)

                Text(String(displayName.first ?? "?").uppercased())
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }

            Text(displayName.isEmpty ? "User" : displayName)
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)

            HStack(spacing: 16) {
                ageStatItem
                statDivider
                weightStatItem
                statDivider
                heightStatItem
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(uiColor: .tertiarySystemGroupedBackground))
            )
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(cardBackground)
    }

    private func editableStatItem(field: ProfileField, value: Int, label: String, unit: String) -> some View {
        VStack(spacing: 2) {
            if editingProfileField == field {
                TextField("", text: bindingForProfile(field))
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .keyboardType(.numberPad)
                    .focused($focusedProfileField, equals: field)
                    .frame(width: 50)
            } else {
                Text("\(value)\(unit)")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
            }

            Text(label)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            beginEditingProfile(field)
        }
    }

    private var ageStatItem: some View {
        VStack(spacing: 2) {
            Text("\(age)")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)

            Text("Age")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
        }
    }

    private var weightStatItem: some View {
        VStack(spacing: 2) {
            Text("\(weightLbs)")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)

            Text("lbs")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            tempWeight = weightLbs
            showWeightPicker = true
        }
    }

    private var heightStatItem: some View {
        VStack(spacing: 2) {
            Text("\(heightFeet)'\(heightInches)\"")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)

            Text("Height")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            tempHeightFeet = heightFeet
            tempHeightInches = heightInches
            showHeightPicker = true
        }
    }

    private var statDivider: some View {
        Rectangle()
            .fill(Color(uiColor: .separator))
            .frame(width: 1, height: 32)
    }

    // MARK: - Goals Card

    private var goalsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Daily Goals")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)

            VStack(spacing: 12) {
                goalRow(
                    icon: "flame.fill",
                    iconColor: Color(red: 0.95, green: 0.45, blue: 0.35),
                    title: "Calories",
                    field: .calories,
                    unit: "kcal"
                )

                goalRow(
                    icon: "bolt.fill",
                    iconColor: Color(red: 0.95, green: 0.62, blue: 0.22),
                    title: "Protein",
                    field: .protein,
                    unit: "g"
                )

                goalRow(
                    icon: "leaf.fill",
                    iconColor: Color(red: 0.35, green: 0.55, blue: 0.95),
                    title: "Carbs",
                    field: .carbs,
                    unit: "g"
                )

                goalRow(
                    icon: "drop.fill",
                    iconColor: Color(red: 0.85, green: 0.35, blue: 0.45),
                    title: "Fat",
                    field: .fat,
                    unit: "g"
                )

                goalRow(
                    icon: "leaf.fill",
                    iconColor: HomeDashboardStyle.Palette.fiber,
                    title: "Fiber",
                    field: .fiber,
                    unit: "g"
                )
            }
        }
        .padding(20)
        .background(cardBackground)
    }

    private func goalRow(icon: String, iconColor: Color, title: String, field: GoalField, unit: String) -> some View {
        HStack(spacing: 14) {
            Circle()
                .fill(iconColor.opacity(0.15))
                .frame(width: 40, height: 40)
                .overlay(
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(iconColor)
                )

            Text(title)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)

            Spacer()

            if editingGoalField == field {
                HStack(spacing: 6) {
                    TextField(title, text: binding(for: field))
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.trailing)
                        .keyboardType(.numberPad)
                        .focused($focusedGoalField, equals: field)
                        .frame(minWidth: 56)

                    Text(unit)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(.tertiary)
                }
            } else {
                Text(displayValue(for: field, unit: unit))
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(editingGoalField == field ? Color(uiColor: .tertiarySystemGroupedBackground) : .clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            beginEditing(field)
        }
    }

    // MARK: - Weight Goals Card

    private var weightGoalsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Weight Goals")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)

            VStack(spacing: 4) {
                activityLevelRow

                goalWeightRow

                // Only show weekly rate if goal weight differs from current weight
                if nutritionStore.goalWeightLbs != nutritionStore.weightLbs {
                    weeklyRateRow
                }
            }
        }
        .padding(20)
        .background(cardBackground)
    }

    // MARK: - Settings Card

    private var healthKitBinding: Binding<Bool> {
        Binding(
            get: { nutritionStore.healthKitEnabled },
            set: { newValue in
                Task {
                    if newValue {
                        let granted = await HealthKitService.shared.requestAuthorization()
                        if granted {
                            nutritionStore.setHealthKitEnabled(true)
                            PostHogSDK.shared.capture("healthkit_enabled", properties: ["source": "settings"])
                            await saveHealthKitSettingToDB(enabled: true)
                        }
                    } else {
                        nutritionStore.setHealthKitEnabled(false)
                        PostHogSDK.shared.capture("healthkit_disabled")
                        await saveHealthKitSettingToDB(enabled: false)
                    }
                }
            }
        )
    }

    private func saveHealthKitSettingToDB(enabled: Bool) async {
        guard let userId = authManager.currentUserId else { return }

        let profile = DBProfile(
            id: userId,
            email: nil,
            phone: nil,
            displayName: nil,
            gender: nil,
            activityLevel: nil,
            age: nil,
            weightLbs: nil,
            goalWeightLbs: nil,
            weeklyWeightChangeRate: nil,
            heightFeet: nil,
            heightInches: nil,
            unitsPreference: nil,
            healthKitEnabled: enabled,
            createdAt: nil,
            updatedAt: Date()
        )

        do {
            try await DatabaseService.shared.updateProfile(profile)
        } catch {
            print("Failed to save HealthKit setting: \(error)")
        }
    }

    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Settings")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)

            VStack(spacing: 4) {
                if HealthKitService.shared.isHealthKitAvailable {
                    settingsToggleRow(
                        icon: "heart.fill",
                        iconColor: .red,
                        title: "Apple Health",
                        isOn: healthKitBinding
                    )
                }

                settingsToggleRow(
                    icon: "bell.fill",
                    iconColor: Color(red: 0.95, green: 0.35, blue: 0.45),
                    title: "Meal Reminders",
                    isOn: Binding(
                        get: { notificationService.remindersEnabled },
                        set: { newValue in
                            Task {
                                if newValue {
                                    let authorized = await notificationService.requestAuthorization()
                                    if authorized {
                                        notificationService.remindersEnabled = true
                                    }
                                } else {
                                    notificationService.remindersEnabled = false
                                }
                            }
                        }
                    )
                )

                settingsNavigationRow(
                    icon: "person.circle.fill",
                    iconColor: Color(red: 0.55, green: 0.55, blue: 0.6),
                    title: "Account"
                ) {
                    showAccountSheet = true
                }

                settingsNavigationRow(
                    icon: "envelope.fill",
                    iconColor: Color(red: 0.35, green: 0.55, blue: 0.95),
                    title: "Send Feedback"
                ) {
                    showFeedbackSheet = true
                }
            }
        }
        .padding(20)
        .background(cardBackground)
    }

    private var goalWeightRow: some View {
        Button {
            tempGoalWeight = max(
                nutritionStore.goalWeightLbs > 0 ? nutritionStore.goalWeightLbs : weightLbs,
                minimumHealthyWeight
            )
            showGoalWeightPicker = true
        } label: {
            HStack(spacing: 14) {
                Circle()
                    .fill(Color.orange.opacity(0.15))
                    .frame(width: 40, height: 40)
                    .overlay(
                        Image(systemName: "target")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.orange)
                    )

                Text("Goal Weight")
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)

                Spacer()

                let goalWeight = nutritionStore.goalWeightLbs > 0 ? nutritionStore.goalWeightLbs : weightLbs
                Text("\(goalWeight) lbs")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.quaternary)
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }

    private var weeklyRateRow: some View {
        Button {
            tempWeeklyRate = nutritionStore.weeklyWeightChangeRate
            showRateOfChangePicker = true
        } label: {
            HStack(spacing: 14) {
                Circle()
                    .fill(Color(red: 0.55, green: 0.35, blue: 0.85).opacity(0.15))
                    .frame(width: 40, height: 40)
                    .overlay(
                        Image(systemName: "speedometer")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color(red: 0.55, green: 0.35, blue: 0.85))
                    )

                Text("Weekly Rate")
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)

                Spacer()

                Text(String(format: "%.1f lbs/week", nutritionStore.weeklyWeightChangeRate))
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.quaternary)
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }

    private func settingsToggleRow(icon: String, iconColor: Color, title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 14) {
            Circle()
                .fill(iconColor.opacity(0.15))
                .frame(width: 40, height: 40)
                .overlay(
                    Image(systemName: icon)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(iconColor)
                )

            Text(title)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(.primary)

            Spacer()

            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(accentColor)
        }
        .padding(.vertical, 8)
    }

    private func settingsNavigationRow(icon: String, iconColor: Color, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Circle()
                    .fill(iconColor.opacity(0.15))
                    .frame(width: 40, height: 40)
                    .overlay(
                        Image(systemName: icon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(iconColor)
                    )

                Text(title)
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.quaternary)
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }

    private var activityLevelRow: some View {
        Button {
            // Set temp to current value
            if let current = ActivityLevel.allCases.first(where: { $0.displayName == nutritionStore.activityLevel }) {
                tempActivityLevel = current
            } else {
                tempActivityLevel = .moderate
            }
            showActivityLevelPicker = true
        } label: {
            HStack(spacing: 14) {
                Circle()
                    .fill(Color(red: 0.35, green: 0.55, blue: 0.95).opacity(0.15))
                    .frame(width: 40, height: 40)
                    .overlay(
                        Image(systemName: "person.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color(red: 0.35, green: 0.55, blue: 0.95))
                    )

                Text("Activity Level")
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(.primary)

                Spacer()

                Text(nutritionStore.activityLevel.isEmpty ? "Not Set" : nutritionStore.activityLevel)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.quaternary)
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Account Section

    private var accountSection: some View {
        Text("Version 1.0.0")
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .foregroundStyle(.quaternary)
            .padding(.top, 8)
    }

    // MARK: - Account Management Sheet

    private var accountManagementSheet: some View {
        VStack(spacing: 16) {
            Text("Account")
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .padding(.top, 20)

            VStack(spacing: 12) {
                Button {
                    showAccountSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showSignOutAlert = true
                    }
                } label: {
                    HStack {
                        Spacer()

                        Text("Log Out")
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color(red: 0.95, green: 0.35, blue: 0.35))

                        Spacer()
                    }
                    .padding(18)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(red: 0.95, green: 0.35, blue: 0.35).opacity(0.1))
                    )
                }
                .buttonStyle(.plain)

                Button {
                    showAccountSheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                        showDeleteAccountAlert = true
                    }
                } label: {
                    HStack {
                        Spacer()

                        if isDeletingAccount {
                            ProgressView()
                                .tint(Color(red: 0.95, green: 0.35, blue: 0.35))
                        } else {
                            Text("Delete Account")
                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color(red: 0.95, green: 0.35, blue: 0.35))
                        }

                        Spacer()
                    }
                    .padding(18)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(red: 0.95, green: 0.35, blue: 0.35).opacity(0.1))
                    )
                }
                .buttonStyle(.plain)
                .disabled(isDeletingAccount)
            }
            .padding(.horizontal, 20)

            Spacer()
        }
    }

    // MARK: - Feedback Sheet

    private var feedbackSheet: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") {
                    feedbackText = ""
                    showFeedbackSheet = false
                }
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(.secondary)

                Spacer()

                Text("Send Feedback")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))

                Spacer()

                Button("Send") {
                    submitFeedback()
                }
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(accentColor)
                .disabled(feedbackText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSubmittingFeedback)
                .opacity(feedbackText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1.0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 16)

            ZStack(alignment: .topLeading) {
                TextEditor(text: $feedbackText)
                    .font(.system(size: 16, design: .rounded))
                    .focused($isFeedbackFocused)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(uiColor: .tertiarySystemGroupedBackground))
                    )

                if feedbackText.isEmpty {
                    Text("Tell us what you think...")
                        .font(.system(size: 16, design: .rounded))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 16)
                        .allowsHitTesting(false)
                }
            }
            .frame(height: 200)
            .padding(.horizontal, 20)
            .onAppear {
                isFeedbackFocused = true
            }

            Spacer()
        }
    }

    private func submitFeedback() {
        let trimmedFeedback = feedbackText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedFeedback.isEmpty else { return }

        isSubmittingFeedback = true

        PostHogSDK.shared.capture("feedback_submitted", properties: [
            "feedback_text": trimmedFeedback,
            "feedback_length": trimmedFeedback.count
        ])

        feedbackText = ""
        isSubmittingFeedback = false
        showFeedbackSheet = false
    }

    // MARK: - Helpers

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color(uiColor: .secondarySystemGroupedBackground))
    }

    private var accentColor: Color {
        Color(red: 0.35, green: 0.78, blue: 0.48)
    }

    private func binding(for field: GoalField) -> Binding<String> {
        switch field {
        case .calories:
            return $caloriesInput
        case .protein:
            return $proteinInput
        case .carbs:
            return $carbsInput
        case .fat:
            return $fatInput
        case .fiber:
            return $fiberInput
        }
    }

    private func beginEditing(_ field: GoalField) {
        if editingGoalField == field {
            focusedGoalField = field
            return
        }

        if let editingGoalField {
            applyGoalInput(for: editingGoalField)
        }

        // Also commit any profile editing
        if let editingProfileField {
            finishEditingProfile(field: editingProfileField)
            focusedProfileField = nil
        }

        editingGoalField = field
        focusedGoalField = field
    }

    private func commitFocusedGoal() {
        guard let editingGoalField else {
            return
        }

        finishEditing(field: editingGoalField)
        focusedGoalField = nil
    }

    private func finishEditing(field: GoalField) {
        applyGoalInput(for: field)
        editingGoalField = nil
    }

    private func applyGoalInput(for field: GoalField) {
        let sanitizedValue = parsedValue(for: field) ?? currentValue(for: field)

        // Use interdependent update methods - changing one value recalculates the others
        switch field {
        case .calories:
            let success = nutritionStore.updateCaloriesWithRecalculation(sanitizedValue)
            if success {
                // Also save the updated weekly rate to the database
                Task {
                    await saveGoalsToDB()
                    await saveWeeklyRateToDB()
                }
            } else {
                // Contradiction detected - revert to current value
                syncGoalInputs()
            }
            return
        case .protein:
            nutritionStore.updateProteinWithRedistribution(sanitizedValue)
        case .carbs:
            nutritionStore.updateCarbsWithRedistribution(sanitizedValue)
        case .fat:
            nutritionStore.updateFatWithRedistribution(sanitizedValue)
        case .fiber:
            nutritionStore.updateFiberGoal(sanitizedValue)
        }

        // Save to database
        Task {
            await saveGoalsToDB()
        }
    }

    private func parsedValue(for field: GoalField) -> Int? {
        let digitsOnly = binding(for: field).wrappedValue.filter(\.isNumber)
        return Int(digitsOnly)
    }

    private func currentValue(for field: GoalField) -> Int {
        switch field {
        case .calories:
            return nutritionStore.goals.calories
        case .protein:
            return Int(nutritionStore.goals.proteinGrams.rounded())
        case .carbs:
            return Int(nutritionStore.goals.carbGrams.rounded())
        case .fat:
            return Int(nutritionStore.goals.fatGrams.rounded())
        case .fiber:
            return Int(nutritionStore.goals.fiberGrams.rounded())
        }
    }

    private func displayValue(for field: GoalField, unit: String) -> String {
        "\(currentValue(for: field)) \(unit)"
    }

    private func syncGoalInputs() {
        caloriesInput = String(nutritionStore.goals.calories)
        proteinInput = String(Int(nutritionStore.goals.proteinGrams.rounded()))
        carbsInput = String(Int(nutritionStore.goals.carbGrams.rounded()))
        fatInput = String(Int(nutritionStore.goals.fatGrams.rounded()))
        fiberInput = String(Int(nutritionStore.goals.fiberGrams.rounded()))
    }

    // MARK: - Profile Editing

    private func bindingForProfile(_ field: ProfileField) -> Binding<String> {
        switch field {
        case .age:
            return $ageInput
        case .weight:
            return $weightInput
        case .heightFeet:
            return $heightFeetInput
        case .heightInches:
            return $heightInchesInput
        }
    }

    private func syncProfileInputs() {
        ageInput = String(age)
        weightInput = String(weightLbs)
        heightFeetInput = String(heightFeet)
        heightInchesInput = String(heightInches)
    }

    private func beginEditingProfile(_ field: ProfileField) {
        if editingProfileField == field {
            focusedProfileField = field
            return
        }

        if let editingProfileField {
            applyProfileInput(for: editingProfileField)
        }

        // Also commit any goal editing
        if let editingGoalField {
            finishEditing(field: editingGoalField)
            focusedGoalField = nil
        }

        editingProfileField = field
        focusedProfileField = field
    }

    private func commitFocusedProfileField() {
        guard let editingProfileField else {
            return
        }

        finishEditingProfile(field: editingProfileField)
        focusedProfileField = nil
    }

    private func finishEditingProfile(field: ProfileField) {
        applyProfileInput(for: field)
        editingProfileField = nil
    }

    private func applyProfileInput(for field: ProfileField) {
        var newAge = age
        var newWeight = weightLbs
        var newHeightFeet = heightFeet
        var newHeightInches = heightInches
        let oldWeight = weightLbs

        switch field {
        case .age:
            if let value = Int(ageInput.filter(\.isNumber)), value > 0 {
                newAge = value
            }
            ageInput = String(newAge)
        case .weight:
            if let value = Int(weightInput.filter(\.isNumber)), value > 0 {
                newWeight = value
            }
            weightInput = String(newWeight)
        case .heightFeet:
            if let value = Int(heightFeetInput.filter(\.isNumber)), value >= 0 {
                newHeightFeet = min(value, 8)
            }
            heightFeetInput = String(newHeightFeet)
        case .heightInches:
            if let value = Int(heightInchesInput.filter(\.isNumber)), value >= 0 {
                newHeightInches = min(value, 11)
            }
            heightInchesInput = String(newHeightInches)
        }

        // Update cache and save to database
        nutritionStore.updateProfile(age: newAge, weightLbs: newWeight, heightFeet: newHeightFeet, heightInches: newHeightInches)
        Task {
            await saveProfileToDB()
            // If weight changed, also log it as a weight entry for the chart
            if field == .weight && newWeight != oldWeight {
                await nutritionStore.logWeight(newWeight, userId: authManager.currentUserId)
            }
        }
    }

    // MARK: - Database Operations

    private func saveProfileToDB() async {
        guard let userId = authManager.currentUserId else { return }

        // Convert activityLevel string back to enum
        let activityLevelEnum = ActivityLevel.allCases.first { $0.displayName == nutritionStore.activityLevel }

        let profile = DBProfile(
            id: userId,
            email: nil,
            phone: nil,
            displayName: displayName.isEmpty ? nil : displayName,
            gender: nil,
            activityLevel: activityLevelEnum,
            age: age > 0 ? age : nil,
            weightLbs: weightLbs > 0 ? weightLbs : nil,
            goalWeightLbs: nil,
            weeklyWeightChangeRate: nil,
            heightFeet: heightFeet,
            heightInches: heightInches,
            unitsPreference: nil,
            createdAt: nil,
            updatedAt: Date()
        )

        do {
            try await DatabaseService.shared.updateProfile(profile)

            // Recalculate goals based on updated profile data
            if nutritionStore.recalculateGoals() {
                await saveGoalsToDB()
            }
        } catch {
            print("Failed to save profile: \(error)")
        }
    }

    private func saveActivityLevelToDB(_ level: ActivityLevel) async {
        guard let userId = authManager.currentUserId else { return }

        let profile = DBProfile(
            id: userId,
            email: nil,
            phone: nil,
            displayName: nil,
            gender: nil,
            activityLevel: level,
            age: nil,
            weightLbs: nil,
            goalWeightLbs: nil,
            weeklyWeightChangeRate: nil,
            heightFeet: nil,
            heightInches: nil,
            unitsPreference: nil,
            createdAt: nil,
            updatedAt: Date()
        )

        do {
            try await DatabaseService.shared.updateProfile(profile)

            // Recalculate goals based on updated activity level
            if nutritionStore.recalculateGoals() {
                await saveGoalsToDB()
            }
        } catch {
            print("Failed to save activity level: \(error)")
        }
    }

    private func saveGoalWeightToDB() async {
        guard let userId = authManager.currentUserId else { return }

        let profile = DBProfile(
            id: userId,
            email: nil,
            phone: nil,
            displayName: nil,
            gender: nil,
            activityLevel: nil,
            age: nil,
            weightLbs: nil,
            goalWeightLbs: nutritionStore.goalWeightLbs,
            weeklyWeightChangeRate: nil,
            heightFeet: nil,
            heightInches: nil,
            unitsPreference: nil,
            createdAt: nil,
            updatedAt: Date()
        )

        do {
            try await DatabaseService.shared.updateProfile(profile)

            // Recalculate goals based on updated goal weight
            if nutritionStore.recalculateGoals() {
                await saveGoalsToDB()
            }
        } catch {
            print("Failed to save goal weight: \(error)")
        }
    }

    private func saveWeeklyRateToDB() async {
        guard let userId = authManager.currentUserId else { return }

        let profile = DBProfile(
            id: userId,
            email: nil,
            phone: nil,
            displayName: nil,
            gender: nil,
            activityLevel: nil,
            age: nil,
            weightLbs: nil,
            goalWeightLbs: nil,
            weeklyWeightChangeRate: nutritionStore.weeklyWeightChangeRate,
            heightFeet: nil,
            heightInches: nil,
            unitsPreference: nil,
            createdAt: nil,
            updatedAt: Date()
        )

        do {
            try await DatabaseService.shared.updateProfile(profile)

            // Recalculate goals based on updated weekly rate
            if nutritionStore.recalculateGoals() {
                await saveGoalsToDB()
            }
        } catch {
            print("Failed to save weekly rate: \(error)")
        }
    }

    private func saveGoalsToDB() async {
        guard let userId = authManager.currentUserId else { return }

        let dbGoals = DBNutritionGoals(
            userId: userId,
            calories: nutritionStore.goals.calories,
            proteinGrams: nutritionStore.goals.proteinGrams,
            carbGrams: nutritionStore.goals.carbGrams,
            fatGrams: nutritionStore.goals.fatGrams,
            fiberGrams: nutritionStore.goals.fiberGrams,
            updatedAt: Date()
        )

        do {
            try await DatabaseService.shared.updateGoals(dbGoals)
            // PostHog: Track nutrition goals update
            PostHogSDK.shared.capture("goals_updated", properties: [
                "calories": nutritionStore.goals.calories,
                "protein_grams": Int(nutritionStore.goals.proteinGrams),
                "carb_grams": Int(nutritionStore.goals.carbGrams),
                "fat_grams": Int(nutritionStore.goals.fatGrams),
                "fiber_grams": Int(nutritionStore.goals.fiberGrams),
            ])
        } catch {
            print("Failed to save goals: \(error)")
        }
    }
}

// MARK: - Preview

struct ProfileView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            ProfileView()
        }
        .environmentObject(NutritionStore.preview)
    }
}
