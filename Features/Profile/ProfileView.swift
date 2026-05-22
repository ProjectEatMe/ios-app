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
    @Environment(\.colorScheme) private var colorScheme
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

    // Meal time pickers
    @State private var showBreakfastTimePicker = false
    @State private var showLunchTimePicker = false
    @State private var showDinnerTimePicker = false
    @State private var pickerHour: Int = 8
    @State private var pickerMinute: Int = 0
    @State private var pickerIsPM: Bool = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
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
        .scrollContentBackground(.hidden)
        .homeDashboardScreenBackground()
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
                .presentationDetents([.height(410)])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showWeightPicker) {
            weightPickerSheet
                .presentationDetents([.height(410)])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showActivityLevelPicker) {
            activityLevelPickerSheet
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showGoalWeightPicker) {
            goalWeightPickerSheet
                .presentationDetents([.height(410)])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showRateOfChangePicker) {
            rateOfChangePickerSheet
                .presentationDetents([.height(410)])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showAccountSheet) {
            accountManagementSheet
                .presentationDetents([.height(340)])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showFeedbackSheet) {
            feedbackSheet
                .presentationDetents([.height(460)])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showBreakfastTimePicker) {
            mealTimePickerSheet(
                title: "Breakfast",
                hour: $pickerHour,
                minute: $pickerMinute,
                isPM: $pickerIsPM
            ) {
                showBreakfastTimePicker = false
            } done: {
                let newTime = buildTime(hour: pickerHour, minute: pickerMinute, isPM: pickerIsPM)
                notificationService.breakfastTime = newTime
                PostHogSDK.shared.capture("meal_reminder_time_changed", properties: [
                    "meal": "breakfast",
                    "time": notificationService.formattedTime(for: newTime)
                ])
                showBreakfastTimePicker = false
            }
            .onAppear {
                initPickerState(from: notificationService.breakfastTime)
            }
            .presentationDetents([.height(320)])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showLunchTimePicker) {
            mealTimePickerSheet(
                title: "Lunch",
                hour: $pickerHour,
                minute: $pickerMinute,
                isPM: $pickerIsPM
            ) {
                showLunchTimePicker = false
            } done: {
                let newTime = buildTime(hour: pickerHour, minute: pickerMinute, isPM: pickerIsPM)
                notificationService.lunchTime = newTime
                PostHogSDK.shared.capture("meal_reminder_time_changed", properties: [
                    "meal": "lunch",
                    "time": notificationService.formattedTime(for: newTime)
                ])
                showLunchTimePicker = false
            }
            .onAppear {
                initPickerState(from: notificationService.lunchTime)
            }
            .presentationDetents([.height(320)])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showDinnerTimePicker) {
            mealTimePickerSheet(
                title: "Dinner",
                hour: $pickerHour,
                minute: $pickerMinute,
                isPM: $pickerIsPM
            ) {
                showDinnerTimePicker = false
            } done: {
                let newTime = buildTime(hour: pickerHour, minute: pickerMinute, isPM: pickerIsPM)
                notificationService.dinnerTime = newTime
                PostHogSDK.shared.capture("meal_reminder_time_changed", properties: [
                    "meal": "dinner",
                    "time": notificationService.formattedTime(for: newTime)
                ])
                showDinnerTimePicker = false
            }
            .onAppear {
                initPickerState(from: notificationService.dinnerTime)
            }
            .presentationDetents([.height(320)])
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
        profileSheetContainer {
            VStack(spacing: 16) {
                sheetHeader(title: "Height") {
                    showHeightPicker = false
                } done: {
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

                profileSheetPanel {
                    VStack(spacing: 14) {
                        Text("\(tempHeightFeet)'\(tempHeightInches)\"")
                            .font(.system(size: 40, weight: .black, design: .rounded))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)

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
                        .frame(height: 158)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 22)
        }
    }

    // MARK: - Weight Picker Sheet

    private var weightPickerSheet: some View {
        profileSheetContainer {
            VStack(spacing: 16) {
                sheetHeader(title: "Weight") {
                    showWeightPicker = false
                } done: {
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

                profileSheetPanel {
                    VStack(spacing: 14) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(tempWeight)")
                                .font(.system(size: 42, weight: .black, design: .rounded))
                                .foregroundStyle(.primary)

                            Text("lbs")
                                .font(.system(size: 16, weight: .black, design: .rounded))
                                .foregroundStyle(.secondary)
                        }

                        Picker("Weight", selection: $tempWeight) {
                            ForEach(60...400, id: \.self) { lbs in
                                Text("\(lbs) lbs").tag(lbs)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(height: 158)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 22)
        }
    }

    // MARK: - Activity Level Picker Sheet

    private var activityLevelPickerSheet: some View {
        profileSheetContainer {
            VStack(spacing: 16) {
                sheetHeader(title: "Activity Level") {
                    showActivityLevelPicker = false
                } done: {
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

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 10) {
                        ForEach(ActivityLevel.allCases, id: \.self) { level in
                            Button {
                                tempActivityLevel = level
                            } label: {
                                let isSelected = tempActivityLevel == level

                                HStack(spacing: 13) {
                                    Image(systemName: activityIcon(for: level))
                                        .font(.system(size: 17, weight: .semibold))
                                        .foregroundStyle(isSelected ? accentColor : Color.secondary)
                                        .frame(width: 26)

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(level.displayName)
                                            .font(.system(size: 16, weight: .black, design: .rounded))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.78)

                                        Text(level.description.capitalized)
                                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                            .minimumScaleFactor(0.78)
                                    }

                                    Spacer(minLength: 10)

                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 19, weight: .semibold))
                                        .foregroundStyle(isSelected ? accentColor : Color.secondary)
                                }
                                .frame(minHeight: 58)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .homeDashboardField(cornerRadius: 18, isActive: isSelected)
                            }
                            .buttonStyle(HomeDashboardPressButtonStyle())
                        }
                    }
                    .padding(.bottom, 18)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 22)
        }
    }

    // MARK: - Goal Weight Picker Sheet

    private var goalWeightPickerSheet: some View {
        profileSheetContainer {
            VStack(spacing: 16) {
                sheetHeader(title: "Goal Weight") {
                    showGoalWeightPicker = false
                } done: {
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

                profileSheetPanel {
                    VStack(spacing: 14) {
                        VStack(spacing: 3) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("\(tempGoalWeight)")
                                    .font(.system(size: 42, weight: .black, design: .rounded))
                                    .foregroundStyle(.primary)

                                Text("lbs")
                                    .font(.system(size: 16, weight: .black, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }

                            Text(goalWeightDeltaText(for: tempGoalWeight))
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                .foregroundStyle(goalWeightDeltaColor(for: tempGoalWeight))
                                .lineLimit(1)
                                .minimumScaleFactor(0.78)
                        }

                        Picker("Goal Weight", selection: $tempGoalWeight) {
                            ForEach(minimumHealthyWeight...400, id: \.self) { lbs in
                                Text("\(lbs) lbs").tag(lbs)
                            }
                        }
                        .pickerStyle(.wheel)
                        .frame(height: 152)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 22)
        }
    }

    // MARK: - Rate of Change Picker Sheet

    private var rateOfChangePickerSheet: some View {
        let goalWeightLbs = nutritionStore.goalWeightLbs
        let weightDifference = abs(goalWeightLbs - weightLbs)
        let weeksToGoal = tempWeeklyRate > 0 ? Double(weightDifference) / tempWeeklyRate : 0
        let daysToGoal = Int(weeksToGoal * 7)

        return profileSheetContainer {
            VStack(spacing: 16) {
                sheetHeader(title: "Weekly Rate") {
                    showRateOfChangePicker = false
                } done: {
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

                profileSheetPanel {
                    VStack(spacing: 18) {
                        Text(String(format: "%.1f lbs/week", tempWeeklyRate))
                            .font(.system(size: 36, weight: .black, design: .rounded))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)

                        Slider(value: $tempWeeklyRate, in: 0.2...3.0, step: 0.1)
                            .tint(HomeDashboardStyle.Palette.berry)

                        VStack(spacing: 4) {
                            Text("Estimated time to goal")
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                .foregroundStyle(.secondary)

                            Text(timeToGoalText(daysToGoal: daysToGoal))
                                .font(.system(size: 22, weight: .black, design: .rounded))
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.78)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .homeDashboardField(cornerRadius: 15)

                        if tempWeeklyRate > 2.0 {
                            Text("Fast \(goalWeightLbs > weightLbs ? "gain" : "loss") pace")
                                .font(.system(size: 13, weight: .heavy, design: .rounded))
                                .foregroundStyle(HomeDashboardStyle.Palette.orange)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(HomeDashboardStyle.Palette.orange.opacity(0.13))
                                )
                        }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 22)
        }
    }

    // MARK: - Profile Header

    private var profileHeader: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Profile")
                        .font(.system(size: 40, weight: .black, design: .rounded))
                        .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)

                    Text(profileSubtitle)
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                }

                Spacer(minLength: 10)

                profileAvatar
            }

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(displayName.isEmpty ? "User" : displayName)
                            .font(.system(size: 24, weight: .black, design: .rounded))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)

                        Text(weightGoalSummary)
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                    }

                    Spacer(minLength: 8)

                    Text(nutritionStore.activityLevel.isEmpty ? "Setup" : nutritionStore.activityLevel)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule(style: .continuous)
                                .fill(HomeDashboardStyle.Palette.field(for: colorScheme))
                        )
                }

                Rectangle()
                    .fill(HomeDashboardStyle.Palette.softBorder(for: colorScheme))
                    .frame(height: 1)

                HStack(spacing: 0) {
                    profileMetricControl(
                        title: "Age",
                        value: age > 0 ? "\(age)" : "--",
                        unit: "years",
                        isEditing: editingProfileField == .age
                    ) {
                        beginEditingProfile(.age)
                    }

                    metricDivider

                    profileMetricControl(
                        title: "Weight",
                        value: weightLbs > 0 ? "\(weightLbs)" : "--",
                        unit: "lbs"
                    ) {
                        tempWeight = weightLbs > 0 ? weightLbs : tempWeight
                        showWeightPicker = true
                    }

                    metricDivider

                    profileMetricControl(
                        title: "Height",
                        value: heightFeet > 0 || heightInches > 0 ? "\(heightFeet)'\(heightInches)\"" : "--",
                        unit: "profile"
                    ) {
                        tempHeightFeet = heightFeet
                        tempHeightInches = heightInches
                        showHeightPicker = true
                    }
                }
            }
            .padding(16)
            .homeDashboardPanel(fill: HomeDashboardStyle.Palette.raisedPanel(for: colorScheme))
        }
        .frame(maxWidth: .infinity)
    }

    private var profileAvatar: some View {
        ZStack {
            Circle()
                .fill(HomeDashboardStyle.Palette.chrome(for: colorScheme))
                .frame(width: 60, height: 60)
                .overlay(
                    Circle()
                        .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
                )

            Text(String(displayName.first ?? "?").uppercased())
                .font(.system(size: 25, weight: .black, design: .rounded))
                .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
        }
    }

    private var metricDivider: some View {
        Rectangle()
            .fill(HomeDashboardStyle.Palette.softBorder(for: colorScheme))
            .frame(width: 1, height: 56)
    }

    private func profileMetricControl(
        title: String,
        value: String,
        unit: String,
        isEditing: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 11, weight: .heavy, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                Image(systemName: isEditing ? "checkmark.circle.fill" : "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(isEditing ? accentColor : Color.secondary.opacity(0.72))
            }

            if title == "Age", editingProfileField == .age {
                TextField("Age", text: $ageInput)
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundStyle(.primary)
                    .keyboardType(.numberPad)
                    .focused($focusedProfileField, equals: .age)
                    .submitLabel(.done)
                    .onSubmit {
                        commitFocusedProfileField()
                    }
                    .frame(height: 28, alignment: .leading)
            } else {
                Text(value)
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.68)
                    .frame(height: 28, alignment: .leading)
            }

            Text(unit)
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
        .padding(.horizontal, 12)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .accessibilityAddTraits(.isButton)
    }

    // MARK: - Goals Card

    private var goalsCard: some View {
        dashboardSection(
            title: "Daily Goals",
            subtitle: "Tap any target to tune your plan"
        ) {
            VStack(spacing: 12) {
                calorieGoalHero

                VStack(spacing: 0) {
                    goalRow(title: "Protein", field: .protein, unit: "g", color: HomeDashboardStyle.Palette.protein)
                    rowDivider
                    goalRow(title: "Carbs", field: .carbs, unit: "g", color: HomeDashboardStyle.Palette.carbs)
                    rowDivider
                    goalRow(title: "Fat", field: .fat, unit: "g", color: HomeDashboardStyle.Palette.fat)
                    rowDivider
                    goalRow(title: "Fiber", field: .fiber, unit: "g", color: HomeDashboardStyle.Palette.fiber)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .homeDashboardField(cornerRadius: 18)
            }
        }
    }

    private var calorieGoalHero: some View {
        let field = GoalField.calories
        let isEditing = editingGoalField == field

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Calories")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)

                    if isEditing {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            TextField("Calories", text: binding(for: field))
                                .font(.system(size: 36, weight: .black, design: .rounded))
                                .foregroundStyle(HomeDashboardStyle.Palette.orange)
                                .keyboardType(.numberPad)
                                .focused($focusedGoalField, equals: field)
                                .submitLabel(.done)
                                .onSubmit {
                                    commitFocusedGoal()
                                }
                                .frame(minWidth: 86)

                            Text(goalUnit(for: field))
                                .font(.system(size: 15, weight: .black, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(currentValue(for: field))")
                                .font(.system(size: 38, weight: .black, design: .rounded))
                                .foregroundStyle(HomeDashboardStyle.Palette.orange)
                                .lineLimit(1)
                                .minimumScaleFactor(0.72)

                            Text(goalUnit(for: field))
                                .font(.system(size: 15, weight: .black, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Spacer(minLength: 8)

                Text(isEditing ? "Editing" : "Daily")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(isEditing ? accentColor : Color.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        Capsule(style: .continuous)
                            .fill(HomeDashboardStyle.Palette.field(for: colorScheme))
                    )

                Image(systemName: isEditing ? "checkmark.circle.fill" : "chevron.right")
                    .font(.system(size: isEditing ? 16 : 11, weight: .semibold))
                    .foregroundStyle(isEditing ? accentColor : Color.secondary.opacity(0.66))
                    .frame(width: 18)
            }

            Text("Changing calories recalculates the rest of your weight plan.")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .homeDashboardField(cornerRadius: 18, isActive: isEditing)
        .contentShape(Rectangle())
        .onTapGesture {
            beginEditing(field)
        }
    }

    private func goalRow(title: String, field: GoalField, unit: String, color: Color) -> some View {
        let isEditing = editingGoalField == field

        return HStack(spacing: 12) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)

            Text(title)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.78)

            Spacer(minLength: 10)

            if isEditing {
                HStack(spacing: 6) {
                    TextField(title, text: binding(for: field))
                        .font(.system(size: 21, weight: .black, design: .rounded))
                        .foregroundStyle(color)
                        .keyboardType(.numberPad)
                        .focused($focusedGoalField, equals: field)
                        .submitLabel(.done)
                        .onSubmit {
                            commitFocusedGoal()
                        }
                        .multilineTextAlignment(.trailing)
                        .frame(width: 72, alignment: .trailing)

                    Text(unit)
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text("\(currentValue(for: field))")
                        .font(.system(size: 22, weight: .black, design: .rounded))
                        .foregroundStyle(color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.68)

                    Text(unit)
                        .font(.system(size: 12, weight: .black, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }

            Image(systemName: isEditing ? "checkmark.circle.fill" : "chevron.right")
                .font(.system(size: isEditing ? 16 : 11, weight: .semibold))
                .foregroundStyle(isEditing ? accentColor : Color.secondary.opacity(0.66))
                .frame(width: 18)
        }
        .frame(height: 54)
        .contentShape(Rectangle())
        .onTapGesture {
            beginEditing(field)
        }
    }

    // MARK: - Weight Goals Card

    private var weightGoalsCard: some View {
        dashboardSection(
            title: "Weight Goals",
            subtitle: weightGoalSummary
        ) {
            VStack(spacing: 10) {
                activityLevelRow

                goalWeightRow

                // Only show weekly rate if goal weight differs from current weight
                if nutritionStore.goalWeightLbs != nutritionStore.weightLbs {
                    weeklyRateRow
                }
            }
        }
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
        dashboardSection(
            title: "Settings",
            subtitle: "Preferences, reminders, and account"
        ) {
            VStack(spacing: 10) {
                settingsNavigationRow(
                    icon: "envelope.fill",
                    iconColor: HomeDashboardStyle.Palette.carbs,
                    title: "Send Feedback"
                ) {
                    showFeedbackSheet = true
                }

                if HealthKitService.shared.isHealthKitAvailable {
                    settingsToggleRow(
                        icon: "heart.fill",
                        iconColor: HomeDashboardStyle.Palette.red,
                        title: "Apple Health",
                        isOn: healthKitBinding
                    )
                }

                settingsToggleRow(
                    icon: "bell.fill",
                    iconColor: HomeDashboardStyle.Palette.orange,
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

                // Meal time settings (visible when reminders are enabled)
                if notificationService.remindersEnabled {
                    mealTimeNavigationRow(
                        icon: "sun.horizon.fill",
                        iconColor: Color.yellow,
                        title: "Breakfast",
                        time: notificationService.breakfastTime
                    ) {
                        showBreakfastTimePicker = true
                    }

                    mealTimeNavigationRow(
                        icon: "sun.max.fill",
                        iconColor: HomeDashboardStyle.Palette.orange,
                        title: "Lunch",
                        time: notificationService.lunchTime
                    ) {
                        showLunchTimePicker = true
                    }

                    mealTimeNavigationRow(
                        icon: "moon.fill",
                        iconColor: HomeDashboardStyle.Palette.blue,
                        title: "Dinner",
                        time: notificationService.dinnerTime
                    ) {
                        showDinnerTimePicker = true
                    }
                }

                settingsNavigationRow(
                    icon: "person.circle.fill",
                    iconColor: HomeDashboardStyle.Palette.mint,
                    title: "Account"
                ) {
                    showAccountSheet = true
                }
            }
        }
    }

    private var goalWeightRow: some View {
        Button {
            tempGoalWeight = max(
                nutritionStore.goalWeightLbs > 0 ? nutritionStore.goalWeightLbs : weightLbs,
                minimumHealthyWeight
            )
            showGoalWeightPicker = true
        } label: {
            dashboardRow(
                icon: "target",
                iconColor: HomeDashboardStyle.Palette.orange,
                title: "Goal Weight",
                subtitle: goalWeightDeltaText(for: currentGoalWeight),
                value: "\(currentGoalWeight) lbs",
                showsChevron: true
            )
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
    }

    private var weeklyRateRow: some View {
        Button {
            tempWeeklyRate = nutritionStore.weeklyWeightChangeRate
            showRateOfChangePicker = true
        } label: {
            dashboardRow(
                icon: "speedometer",
                iconColor: HomeDashboardStyle.Palette.berry,
                title: "Weekly Rate",
                subtitle: "Plan pace",
                value: String(format: "%.1f lbs/wk", nutritionStore.weeklyWeightChangeRate),
                showsChevron: true
            )
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
    }

    private func settingsToggleRow(icon: String, iconColor: Color, title: String, isOn: Binding<Bool>) -> some View {
        dashboardRowShell(icon: icon, iconColor: iconColor, title: title, subtitle: "Toggle") {
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(accentColor)
        }
    }

    private func settingsNavigationRow(icon: String, iconColor: Color, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            dashboardRow(
                icon: icon,
                iconColor: iconColor,
                title: title,
                subtitle: title == "Account" ? "Security" : "Share a note",
                value: nil,
                showsChevron: true
            )
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
    }

    private func mealTimeNavigationRow(icon: String, iconColor: Color, title: String, time: Date, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            dashboardRow(
                icon: icon,
                iconColor: iconColor,
                title: title,
                subtitle: "Reminder time",
                value: notificationService.formattedTime(for: time),
                showsChevron: true
            )
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
    }

    private func mealTimePickerSheet(
        title: String,
        hour: Binding<Int>,
        minute: Binding<Int>,
        isPM: Binding<Bool>,
        cancel: @escaping () -> Void,
        done: @escaping () -> Void
    ) -> some View {
        profileSheetContainer {
            VStack(spacing: 16) {
                sheetHeader(title: "\(title) Reminder", cancel: cancel, done: done)

                profileSheetPanel {
                    VStack(spacing: 14) {
                        Text(formatPickerTime(hour: hour.wrappedValue, minute: minute.wrappedValue, isPM: isPM.wrappedValue))
                            .font(.system(size: 40, weight: .black, design: .rounded))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)

                        HStack(spacing: 0) {
                            // Hour picker (1-12)
                            Picker("Hour", selection: hour) {
                                ForEach(1...12, id: \.self) { h in
                                    Text("\(h)").tag(h)
                                }
                            }
                            .pickerStyle(.wheel)
                            .frame(maxWidth: .infinity)

                            // Minute picker (15-min increments)
                            Picker("Minute", selection: minute) {
                                ForEach([0, 15, 30, 45], id: \.self) { m in
                                    Text(String(format: "%02d", m)).tag(m)
                                }
                            }
                            .pickerStyle(.wheel)
                            .frame(maxWidth: .infinity)

                            // AM/PM picker
                            Picker("AM/PM", selection: isPM) {
                                Text("AM").tag(false)
                                Text("PM").tag(true)
                            }
                            .pickerStyle(.wheel)
                            .frame(maxWidth: .infinity)
                        }
                        .frame(height: 158)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 22)
        }
    }

    private func formatPickerTime(hour: Int, minute: Int, isPM: Bool) -> String {
        let period = isPM ? "PM" : "AM"
        return String(format: "%d:%02d %@", hour, minute, period)
    }

    private func initPickerState(from date: Date) {
        let calendar = Calendar.current
        let hour24 = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)

        pickerIsPM = hour24 >= 12
        pickerHour = hour24 == 0 ? 12 : (hour24 > 12 ? hour24 - 12 : hour24)
        pickerMinute = (minute / 15) * 15
    }

    private func buildTime(hour: Int, minute: Int, isPM: Bool) -> Date {
        var hour24 = hour
        if isPM {
            hour24 = hour == 12 ? 12 : hour + 12
        } else {
            hour24 = hour == 12 ? 0 : hour
        }
        return Calendar.current.date(from: DateComponents(hour: hour24, minute: minute)) ?? Date()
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
            dashboardRow(
                icon: "figure.walk",
                iconColor: HomeDashboardStyle.Palette.blue,
                title: "Activity Level",
                subtitle: "Daily movement",
                value: nutritionStore.activityLevel.isEmpty ? "Not Set" : nutritionStore.activityLevel,
                showsChevron: true
            )
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
    }

    // MARK: - Account Section

    private var accountSection: some View {
        Text("Version 1.0.0")
            .font(.system(size: 13, weight: .heavy, design: .rounded))
            .foregroundStyle(HomeDashboardStyle.Palette.tertiaryText(for: colorScheme))
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
    }

    // MARK: - Account Management Sheet

    private var accountManagementSheet: some View {
        profileSheetContainer {
            VStack(spacing: 16) {
                sheetTitleBlock(
                    title: "Account",
                    subtitle: "Session and data controls"
                )

                VStack(spacing: 10) {
                    Button {
                        showAccountSheet = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            showSignOutAlert = true
                        }
                    } label: {
                        destructiveActionRow(
                            title: "Log Out",
                            subtitle: "End this session",
                            icon: "rectangle.portrait.and.arrow.right",
                            isLoading: false
                        )
                    }
                    .buttonStyle(HomeDashboardPressButtonStyle())

                    Button {
                        showAccountSheet = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            showDeleteAccountAlert = true
                        }
                    } label: {
                        destructiveActionRow(
                            title: "Delete Account",
                            subtitle: "Remove all app data",
                            icon: "trash.fill",
                            isLoading: isDeletingAccount
                        )
                    }
                    .buttonStyle(HomeDashboardPressButtonStyle())
                    .disabled(isDeletingAccount)
                }
                .padding(.horizontal, 20)

                Spacer(minLength: 0)
            }
            .padding(.top, 18)
            .padding(.bottom, 22)
        }
    }

    // MARK: - Feedback Sheet

    private var feedbackSheet: some View {
        profileSheetContainer {
            VStack(spacing: 16) {
                sheetHeader(
                    title: "Send Feedback",
                    doneTitle: "Send",
                    isDoneDisabled: feedbackText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isSubmittingFeedback
                ) {
                    feedbackText = ""
                    showFeedbackSheet = false
                } done: {
                    submitFeedback()
                }

                profileSheetPanel {
                    VStack(alignment: .leading, spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("What should improve?")
                                .font(.system(size: 17, weight: .black, design: .rounded))
                                .foregroundStyle(.primary)

                            Text("\(feedbackText.trimmingCharacters(in: .whitespacesAndNewlines).count) characters")
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundStyle(.secondary)
                        }

                        ZStack(alignment: .topLeading) {
                            TextEditor(text: $feedbackText)
                                .font(.system(size: 16, weight: .medium, design: .rounded))
                                .focused($isFeedbackFocused)
                                .scrollContentBackground(.hidden)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color.clear)

                            if feedbackText.isEmpty {
                                Text("Tell us what you think...")
                                    .font(.system(size: 16, weight: .medium, design: .rounded))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 16)
                                    .allowsHitTesting(false)
                            }
                        }
                        .frame(height: 186)
                        .homeDashboardField(cornerRadius: 16, isActive: isFeedbackFocused)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 22)
            .onAppear {
                isFeedbackFocused = true
            }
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

    private var accentColor: Color {
        HomeDashboardStyle.Palette.mint
    }

    private var profileSubtitle: String {
        memberSince.isEmpty ? "Nutrition plan and preferences" : memberSince
    }

    private var currentGoalWeight: Int {
        nutritionStore.goalWeightLbs > 0 ? nutritionStore.goalWeightLbs : weightLbs
    }

    private var weightGoalSummary: String {
        goalWeightDeltaText(for: currentGoalWeight)
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(HomeDashboardStyle.Palette.softBorder(for: colorScheme))
            .frame(height: 1)
            .padding(.leading, 0)
    }

    private func dashboardSection<Content: View>(
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 21, weight: .black, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)

                Text(subtitle)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
            }

            content()
        }
        .padding(15)
        .homeDashboardPanel(fill: HomeDashboardStyle.Palette.raisedPanel(for: colorScheme))
    }

    private func dashboardRow(
        icon: String? = nil,
        iconColor: Color,
        title: String,
        subtitle: String? = nil,
        value: String?,
        showsChevron: Bool
    ) -> some View {
        dashboardRowShell(icon: icon, iconColor: iconColor, title: title, subtitle: subtitle) {
            HStack(spacing: 8) {
                if let value {
                    Text(value)
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.66)
                }

                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundStyle(.tertiary)
                }
            }
        }
    }

    private func dashboardRowShell<Trailing: View>(
        icon: String? = nil,
        iconColor: Color,
        title: String,
        subtitle: String? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: 12) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .frame(width: 26)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)

                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.72)
                }
            }

            Spacer(minLength: 8)

            trailing()
        }
        .frame(minHeight: 52)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(HomeDashboardStyle.Palette.field(for: colorScheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
        )
    }

    private func profileSheetContainer<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        ZStack {
            HomeDashboardStyle.Palette.screenGradient(for: colorScheme)
                .ignoresSafeArea()

            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private func profileSheetPanel<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .padding(16)
            .homeDashboardPanel(fill: HomeDashboardStyle.Palette.raisedPanel(for: colorScheme))
    }

    private func sheetHeader(
        title: String,
        doneTitle: String = "Done",
        isDoneDisabled: Bool = false,
        cancel: @escaping () -> Void,
        done: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Button("Cancel", action: cancel)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))
                .frame(width: 86, alignment: .leading)

            Text(title)
                .font(.system(size: 17, weight: .black, design: .rounded))
                .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .frame(maxWidth: .infinity)

            Button(doneTitle, action: done)
                .font(.system(size: 15, weight: .black, design: .rounded))
                .foregroundStyle(isDoneDisabled ? .white.opacity(0.38) : accentColor)
                .disabled(isDoneDisabled)
                .frame(width: 86, alignment: .trailing)
        }
        .frame(minHeight: 44)
        .padding(.horizontal, 4)
    }

    private func sheetTitleBlock(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 24, weight: .black, design: .rounded))
                .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))

            Text(subtitle)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
    }

    private func destructiveActionRow(title: String, subtitle: String, icon: String, isLoading: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(HomeDashboardStyle.Palette.red)
                .frame(width: 26)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .foregroundStyle(HomeDashboardStyle.Palette.red)

                Text(subtitle)
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if isLoading {
                ProgressView()
                    .tint(HomeDashboardStyle.Palette.red)
            } else {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(HomeDashboardStyle.Palette.red.opacity(0.72))
            }
        }
        .frame(minHeight: 52)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(HomeDashboardStyle.Palette.tintedPanel(HomeDashboardStyle.Palette.red, for: colorScheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(HomeDashboardStyle.Palette.red.opacity(0.22), lineWidth: 1)
        )
    }

    private func goalUnit(for field: GoalField) -> String {
        field == .calories ? "kcal" : "g"
    }

    private func goalWeightDeltaText(for targetWeight: Int) -> String {
        guard weightLbs > 0, targetWeight > 0 else {
            return "Set your goal weight"
        }

        if targetWeight == weightLbs {
            return "Maintain current weight"
        }

        let difference = abs(targetWeight - weightLbs)
        let action = targetWeight > weightLbs ? "Gain" : "Lose"
        return "\(action) \(difference) lbs"
    }

    private func goalWeightDeltaColor(for targetWeight: Int) -> Color {
        if targetWeight == weightLbs {
            return accentColor
        }

        return targetWeight > weightLbs ? HomeDashboardStyle.Palette.orange : HomeDashboardStyle.Palette.blue
    }

    private func timeToGoalText(daysToGoal: Int) -> String {
        if daysToGoal <= 0 {
            return "Maintain current weight"
        }

        if daysToGoal < 30 {
            return "\(daysToGoal) days"
        }

        let months = daysToGoal / 30
        let remainingDays = daysToGoal % 30
        if remainingDays == 0 {
            return "\(months) month\(months == 1 ? "" : "s")"
        }

        return "\(months) month\(months == 1 ? "" : "s") \(remainingDays) days"
    }

    private func activityIcon(for level: ActivityLevel) -> String {
        switch level {
        case .sedentary: return "chair.fill"
        case .light: return "figure.walk"
        case .moderate: return "figure.strengthtraining.traditional"
        case .active: return "figure.run"
        case .veryActive: return "figure.highintensity.intervaltraining"
        case .extraActive: return "bolt.heart.fill"
        }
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
