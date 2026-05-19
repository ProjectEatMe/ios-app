import SwiftUI
import PostHog

struct OnboardingGoalsView: View {
    @ObservedObject var authManager: AuthManager
    @Environment(\.colorScheme) private var colorScheme

    // Profile info - pre-populated from Apple Sign-In if available
    @State private var firstName: String = ""
    @State private var didInitializeFirstName = false
    @State private var birthday: Date = Calendar.current.date(byAdding: .year, value: -25, to: Date()) ?? Date()
    @State private var gender: Gender?
    @State private var activityLevel: ActivityLevel?
    @State private var weight: Int = 150
    @State private var goalWeight: Int = 150
    @State private var weeklyWeightChangeRate: Double = 1.0
    @State private var heightFeet: Int = 5
    @State private var heightInches: Int = 8
    @State private var isHealthKitEnabled: Bool = false

    private var minimumHealthyWeight: Int {
        NutritionCalculator.HealthyWeightValidator.minimumHealthyWeight(
            heightFeet: heightFeet, heightInches: heightInches, gender: gender
        )
    }

    @State private var currentStep = 0
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var showUnderageAlert = false
    @State private var calculatedNutrition: NutritionCalculator.CalculatedNutrition?

    private var totalSteps: Int {
        goalWeight == weight ? 8 : 9  // +1 for results step, +1 for HealthKit step
    }

    private func stepName(for step: Int) -> String {
        switch step {
        case 0: return "name"
        case 1: return "birthday"
        case 2: return "gender"
        case 3: return "activity_level"
        case 4: return "healthkit"
        case 5: return "body_measurements"
        case 6: return "goal_weight"
        case 7: return goalWeight != weight ? "weight_change_rate" : "nutrition_results"
        default: return "nutrition_results"
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                progressIndicator
                    .padding(.horizontal, 20)
                    .padding(.top, 18)

                TabView(selection: $currentStep) {
                    nameStep.tag(0)
                    birthdayStep.tag(1)
                    genderStep.tag(2)
                    activityLevelStep.tag(3)
                    HealthKitOnboardingStep(
                        isHealthKitEnabled: $isHealthKitEnabled,
                        onAlreadyConnected: {
                            // Auto-advance to next step if already connected
                            withAnimation {
                                currentStep = 5
                            }
                        }
                    ).tag(4)
                    bodyMeasurementsStep.tag(5)
                    goalWeightStep.tag(6)
                    if goalWeight != weight {
                        weightChangeRateStep.tag(7)
                    }
                    nutritionResultsStep.tag(totalSteps - 1)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.easeInOut(duration: 0.3), value: currentStep)

                if let errorMessage {
                    AuthFlowErrorPanel(message: errorMessage)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 10)
                }

                navigationButtons
                    .padding(.horizontal, 20)
                    .padding(.bottom, 30)
            }
            .homeDashboardScreenBackground()
            .toolbar(.hidden, for: .navigationBar)
            .alert("You must be older than 13 to use this app", isPresented: $showUnderageAlert) {
                Button("OK") {
                    resetToOnboardingStart()
                }
            }
            .onChange(of: heightFeet) {
                clampWeightsToMinimum()
            }
            .onChange(of: heightInches) {
                clampWeightsToMinimum()
            }
            .onAppear {
                // Pre-populate first name from Apple Sign-In if available
                if !didInitializeFirstName, let givenName = authManager.appleProvidedGivenName {
                    firstName = givenName
                    didInitializeFirstName = true
                }

                PostHogSDK.shared.capture("onboarding_step_viewed", properties: [
                    "step_number": 0,
                    "step_name": "name",
                    "total_steps": totalSteps
                ])
            }
            .onChange(of: currentStep) { _, newStep in
                PostHogSDK.shared.capture("onboarding_step_viewed", properties: [
                    "step_number": newStep,
                    "step_name": stepName(for: newStep),
                    "total_steps": totalSteps
                ])
            }
        }
    }

    private var progressIndicator: some View {
        HStack(spacing: 8) {
            ForEach(0..<totalSteps, id: \.self) { index in
                Capsule()
                    .fill(index <= currentStep ? Color.white : HomeDashboardStyle.Palette.chrome(for: colorScheme))
                    .frame(height: 5)
                    .shadow(color: index <= currentStep ? HomeDashboardStyle.Palette.blue.opacity(0.24) : .clear, radius: 7, x: 0, y: 3)
            }
        }
    }

    // MARK: - Profile Steps

    private var nameStep: some View {
        AuthFlowStepContainer(
            systemImage: "person.fill",
            title: "What's your name?",
            subtitle: "We'll use this to personalize your experience",
            accent: HomeDashboardStyle.Palette.mint
        ) {
            TextField("First name", text: $firstName)
                .font(.system(size: 24, weight: .black, design: .rounded))
                .multilineTextAlignment(.center)
                .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                .padding(.horizontal, 16)
                .frame(height: 62)
                .homeDashboardField(cornerRadius: HomeDashboardStyle.Radius.control)
                .submitLabel(.done)
                .onSubmit {
                    dismissKeyboard()
                }
        }
        .onTapGesture {
            dismissKeyboard()
        }
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private var birthdayStep: some View {
        AuthFlowStepContainer(
            systemImage: "calendar",
            title: "When's your birthday?",
            subtitle: "This helps us calculate your nutritional needs",
            accent: HomeDashboardStyle.Palette.blue
        ) {
            HStack(spacing: 0) {
                Picker("Month", selection: birthdayMonthBinding) {
                    ForEach(1...12, id: \.self) { month in
                        Text(monthName(for: month)).tag(month)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)

                Picker("Day", selection: birthdayDayBinding) {
                    ForEach(1...daysInSelectedBirthdayMonth, id: \.self) { day in
                        Text("\(day)").tag(day)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)

                Picker("Year", selection: birthdayYearBinding) {
                    ForEach(birthdayYears, id: \.self) { year in
                        Text(verbatim: String(year)).tag(year)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
            }
            .frame(height: 180)
            .homeDashboardField(cornerRadius: HomeDashboardStyle.Radius.card)
        }
    }

    private var genderStep: some View {
        AuthFlowStepContainer(
            systemImage: "person.2.fill",
            title: "What's your gender?",
            subtitle: "This helps us personalize your experience",
            accent: HomeDashboardStyle.Palette.carbs
        ) {
            VStack(spacing: 12) {
                genderButton(title: "Male", value: .male)
                genderButton(title: "Female", value: .female)
                genderButton(title: "Other", value: .other)
            }
        }
    }

    private func genderButton(title: String, value: Gender) -> some View {
        Button {
            gender = value
        } label: {
            AuthFlowChoiceRow(
                title: title,
                subtitle: nil,
                systemImage: genderIcon(for: value),
                color: HomeDashboardStyle.Palette.carbs,
                isSelected: gender == value
            )
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
    }

    private var activityLevelStep: some View {
        AuthFlowStepContainer(
            systemImage: "figure.run",
            title: "How active are you?",
            subtitle: "This helps us estimate your daily calorie needs",
            accent: HomeDashboardStyle.Palette.orange
        ) {
            VStack(spacing: 8) {
                ForEach(ActivityLevel.allCases, id: \.self) { level in
                    activityLevelButton(level: level)
                }
            }
        }
    }

    private func activityLevelButton(level: ActivityLevel) -> some View {
        Button {
            activityLevel = level
        } label: {
            AuthFlowChoiceRow(
                title: level.displayName,
                subtitle: level.description,
                systemImage: activityIcon(for: level),
                color: HomeDashboardStyle.Palette.orange,
                isSelected: activityLevel == level
            )
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
    }

    private var bodyMeasurementsStep: some View {
        AuthFlowStepContainer(
            systemImage: "figure.stand",
            title: "Height and Weight",
            subtitle: "Used to personalize your calorie recommendations",
            accent: HomeDashboardStyle.Palette.mint
        ) {
            HStack(spacing: 10) {
                // Height Pickers
                VStack(spacing: 4) {
                    Text("Height")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 0) {
                        Picker("Feet", selection: $heightFeet) {
                            ForEach(3...8, id: \.self) { feet in
                                Text("\(feet)'").tag(feet)
                            }
                        }
                        .pickerStyle(.wheel)

                        Picker("Inches", selection: $heightInches) {
                            ForEach(0...11, id: \.self) { inches in
                                Text("\(inches)\"").tag(inches)
                            }
                        }
                        .pickerStyle(.wheel)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .homeDashboardField(cornerRadius: HomeDashboardStyle.Radius.card)

                // Weight Picker
                VStack(spacing: 4) {
                    Text("Weight")
                        .font(.system(size: 13, weight: .black, design: .rounded))
                        .foregroundStyle(.secondary)

                    Picker("Weight", selection: $weight) {
                        ForEach(60...400, id: \.self) { lbs in
                            Text("\(lbs) lbs").tag(lbs)
                        }
                    }
                    .pickerStyle(.wheel)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .homeDashboardField(cornerRadius: HomeDashboardStyle.Radius.card)
            }
            .frame(height: 180)
        }
    }

    private var goalWeightStep: some View {
        AuthFlowStepContainer(
            systemImage: "target",
            title: "Goal Weight",
            subtitle: "What weight are you working towards?",
            accent: HomeDashboardStyle.Palette.orange
        ) {
            Picker("Goal Weight", selection: $goalWeight) {
                ForEach(minimumHealthyWeight...400, id: \.self) { lbs in
                    Text("\(lbs) lbs").tag(lbs)
                }
            }
            .pickerStyle(.wheel)
            .frame(height: 150)
            .homeDashboardField(cornerRadius: HomeDashboardStyle.Radius.card)

            // Show gain/lose message
            if goalWeight != weight {
                let difference = abs(goalWeight - weight)
                let action = goalWeight > weight ? "gain" : "lose"
                HomeDashboardStatusPill(
                    text: "You want to \(action) \(difference) lbs",
                    systemImage: goalWeight > weight ? "arrow.up.right" : "arrow.down.right",
                    color: goalWeight > weight ? HomeDashboardStyle.Palette.orange : HomeDashboardStyle.Palette.blue
                )
            } else {
                HomeDashboardStatusPill(
                    text: "Maintain current weight",
                    systemImage: "equal",
                    color: HomeDashboardStyle.Palette.mint
                )
            }
        }
    }

    private var weightChangeRateStep: some View {
        let weightDifference = abs(goalWeight - weight)
        let weeksToGoal = Double(weightDifference) / weeklyWeightChangeRate
        let daysToGoal = Int(weeksToGoal * 7)
        let endDate = Calendar.current.date(byAdding: .day, value: daysToGoal, to: Date()) ?? Date()
        let accent = goalWeight > weight ? HomeDashboardStyle.Palette.orange : HomeDashboardStyle.Palette.blue

        return AuthFlowStepContainer(
            systemImage: "speedometer",
            title: "How fast?",
            subtitle: "Choose your weekly \(goalWeight > weight ? "gain" : "loss") rate",
            accent: accent
        ) {
            VStack(spacing: 16) {
                Text(String(format: "%.1f lbs/week", weeklyWeightChangeRate))
                    .font(.system(size: 38, weight: .black, design: .rounded))
                    .foregroundStyle(accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.74)

                Slider(value: $weeklyWeightChangeRate, in: 0.2...3.0, step: 0.1)
                    .tint(accent)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 10)

            // Time estimate box
            VStack(spacing: 8) {
                Text("You will reach your goal in")
                    .font(.system(size: 13, weight: .heavy, design: .rounded))
                    .foregroundStyle(.secondary)

                if daysToGoal < 30 {
                    Text("\(daysToGoal) days")
                        .font(.system(size: 26, weight: .black, design: .rounded))
                        .foregroundStyle(.primary)
                } else {
                    let months = daysToGoal / 30
                    let remainingDays = daysToGoal % 30
                    if remainingDays == 0 {
                        Text("\(months) month\(months == 1 ? "" : "s")")
                            .font(.system(size: 26, weight: .black, design: .rounded))
                            .foregroundStyle(.primary)
                    } else {
                        Text("\(months) month\(months == 1 ? "" : "s") \(remainingDays) days")
                            .font(.system(size: 26, weight: .black, design: .rounded))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                }

                Text(endDate, format: .dateTime.month().day().year(.twoDigits))
                    .font(.system(size: 14, weight: .black, design: .rounded))
                    .foregroundStyle(accent)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 14)
            .padding(.vertical, 16)
            .homeDashboardField(cornerRadius: HomeDashboardStyle.Radius.card)

            // Warning for fast weight change
            if weeklyWeightChangeRate > 2.0 {
                HomeDashboardStatusPill(
                    text: "Fast \(goalWeight > weight ? "gain" : "loss") can affect how you feel",
                    systemImage: "exclamationmark.triangle.fill",
                    color: HomeDashboardStyle.Palette.orange
                )
            }
        }
    }

    private var nutritionResultsStep: some View {
        AuthFlowStepContainer(
            systemImage: "chart.pie.fill",
            title: "Your Daily Targets",
            subtitle: calculatedNutrition.map { "Based on your \($0.goalType.displayName.lowercased()) goal" } ?? "Calculating your targets",
            accent: HomeDashboardStyle.Palette.mint
        ) {
            if let nutrition = calculatedNutrition {
                // Calorie display
                VStack(spacing: 4) {
                    Text("\(nutrition.calories)")
                        .font(.system(size: 56, weight: .black, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("calories per day")
                        .font(.system(size: 14, weight: .black, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .homeDashboardField(cornerRadius: HomeDashboardStyle.Radius.card)

                // Macro boxes
                HStack(spacing: 8) {
                    macroBox(
                        title: "Protein",
                        grams: nutrition.proteinGrams,
                        color: HomeDashboardStyle.Palette.protein
                    )
                    macroBox(
                        title: "Carbs",
                        grams: nutrition.carbGrams,
                        color: HomeDashboardStyle.Palette.carbs
                    )
                    macroBox(
                        title: "Fat",
                        grams: nutrition.fatGrams,
                        color: HomeDashboardStyle.Palette.fat
                    )
                    macroBox(
                        title: "Fiber",
                        grams: nutrition.fiberGrams,
                        color: HomeDashboardStyle.Palette.fiber
                    )
                }

                // Goal explanation
                VStack(spacing: 4) {
                    Text("This gives you a \(nutrition.goalType.description)")
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    if nutrition.goalType != .maintain {
                        let deficit = abs(nutrition.tdee - nutrition.calories)
                        Text("\(deficit) cal \(nutrition.goalType == .lose ? "deficit" : "surplus") from your \(nutrition.tdee) cal TDEE")
                            .font(.system(size: 12, weight: .heavy, design: .rounded))
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.top, 4)

                Text("You can adjust these targets later in Settings")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(.tertiary)
            } else {
                ProgressView()
                    .padding()
            }
        }
        .onAppear {
            calculateNutrition()
        }
    }

    private func macroBox(title: String, grams: Int, color: Color) -> some View {
        AuthFlowMetricCard(value: "\(grams)g", title: title, color: color)
    }

    private func calculateNutrition() {
        guard let gender = gender, let activityLevel = activityLevel else { return }

        let ageInYears = Calendar.current.dateComponents([.year], from: birthday, to: Date()).year ?? 25

        let profile = NutritionCalculator.UserProfile(
            gender: gender,
            age: ageInYears,
            weightLbs: weight,
            heightFeet: heightFeet,
            heightInches: heightInches,
            activityLevel: activityLevel,
            goalWeightLbs: goalWeight,
            weeklyWeightChangeRate: goalWeight != weight ? weeklyWeightChangeRate : nil
        )

        calculatedNutrition = NutritionCalculator.calculate(for: profile)
    }

    private var canProceed: Bool {
        switch currentStep {
        case 0:
            return !firstName.trimmingCharacters(in: .whitespaces).isEmpty
        case 2:
            return gender != nil
        case 3:
            return activityLevel != nil
        case 4:
            return true  // HealthKit step - can always proceed (optional)
        default:
            return true
        }
    }

    private var navigationButtons: some View {
        HStack(spacing: 16) {
            if currentStep > 0 {
                AuthFlowSecondaryButton(title: "Back", systemImage: "chevron.left") {
                    withAnimation {
                        currentStep -= 1
                    }
                }
            }

            AuthFlowPrimaryButton(
                title: currentStep < totalSteps - 1 ? "Next" : "Get Started",
                systemImage: currentStep < totalSteps - 1 ? "arrow.right" : "checkmark",
                isLoading: isLoading,
                isEnabled: canProceed
            ) {
                dismissKeyboard()

                if currentStep == 1, ageInYears < 13 {
                    showUnderageAlert = true
                    return
                }

                // Sync goal weight with current weight when entering goal weight step
                if currentStep == 5 {
                    goalWeight = weight
                }

                if currentStep < totalSteps - 1 {
                    withAnimation {
                        currentStep += 1
                    }
                } else {
                    Task {
                        await saveProfileAndGoals()
                    }
                }
            }
        }
    }

    private func saveProfileAndGoals() async {
        guard let userId = authManager.currentUserId else {
            errorMessage = "Unable to save. Please try again."
            return
        }

        isLoading = true
        errorMessage = nil

        do {
            // Calculate age from birthday
            let ageInYears = Calendar.current.dateComponents([.year], from: birthday, to: Date()).year ?? 25
            guard ageInYears >= 13 else {
                showUnderageAlert = true
                isLoading = false
                return
            }

            // Save profile
            let profile = DBProfile(
                id: userId,
                email: authManager.currentEmail,
                phone: nil,
                displayName: firstName.trimmingCharacters(in: .whitespaces),
                gender: gender,
                activityLevel: activityLevel,
                age: ageInYears,
                weightLbs: weight,
                goalWeightLbs: goalWeight,
                weeklyWeightChangeRate: goalWeight != weight ? weeklyWeightChangeRate : nil,
                heightFeet: heightFeet,
                heightInches: heightInches,
                unitsPreference: nil,
                healthKitEnabled: isHealthKitEnabled,
                createdAt: nil,
                updatedAt: nil
            )

            try await DatabaseService.shared.upsertProfile(profile)

            // Save nutrition goals if calculated
            if let nutrition = calculatedNutrition {
                let nutritionGoals = DBNutritionGoals(
                    userId: userId,
                    calories: nutrition.calories,
                    proteinGrams: Double(nutrition.proteinGrams),
                    carbGrams: Double(nutrition.carbGrams),
                    fatGrams: Double(nutrition.fatGrams),
                    fiberGrams: Double(nutrition.fiberGrams),
                    updatedAt: nil
                )

                try await DatabaseService.shared.upsertGoals(nutritionGoals)
            }

            // PostHog: Track onboarding completion with goal type
            PostHogSDK.shared.capture("onboarding_completed", properties: [
                "goal_type": calculatedNutrition?.goalType.displayName ?? "unknown",
                "daily_calories": calculatedNutrition?.calories ?? 0,
                "healthkit_enabled": isHealthKitEnabled
            ])

            // PostHog: Set user properties for segmentation
            PostHogSDK.shared.identify(userId.uuidString, userProperties: [
                "$set": [
                    "goal_type": calculatedNutrition?.goalType.displayName ?? "unknown",
                    "calorie_goal": calculatedNutrition?.calories ?? 0,
                    "activity_level": activityLevel?.displayName ?? "unknown",
                    "has_weight_goal": goalWeight != weight,
                    "healthkit_enabled": isHealthKitEnabled
                ]
            ])

            authManager.completeOnboarding()
        } catch {
            errorMessage = onboardingSaveMessage(for: error)
            print("Save error: \(error)")
        }

        isLoading = false
    }

    private func onboardingSaveMessage(for error: Error) -> String {
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            return "The network connection was interrupted. Please try again."
        }

        return "Failed to save. Please try again."
    }

    private var ageInYears: Int {
        Calendar.current.dateComponents([.year], from: birthday, to: Date()).year ?? 0
    }

    private var birthdayYearBinding: Binding<Int> {
        Binding(
            get: { Calendar.current.component(.year, from: birthday) },
            set: { updateBirthday(year: $0) }
        )
    }

    private var birthdayMonthBinding: Binding<Int> {
        Binding(
            get: { Calendar.current.component(.month, from: birthday) },
            set: { updateBirthday(month: $0) }
        )
    }

    private var birthdayDayBinding: Binding<Int> {
        Binding(
            get: { Calendar.current.component(.day, from: birthday) },
            set: { updateBirthday(day: $0) }
        )
    }

    private var birthdayYears: [Int] {
        let currentYear = Calendar.current.component(.year, from: Date())
        return Array(stride(from: currentYear - 120, through: currentYear, by: 1))
    }

    private var daysInSelectedBirthdayMonth: Int {
        daysInMonth(
            year: Calendar.current.component(.year, from: birthday),
            month: Calendar.current.component(.month, from: birthday)
        )
    }

    private func updateBirthday(year: Int? = nil, month: Int? = nil, day: Int? = nil) {
        let calendar = Calendar.current
        let currentYear = calendar.component(.year, from: Date())
        let selectedYear = min(max(year ?? calendar.component(.year, from: birthday), currentYear - 120), currentYear)
        let selectedMonth = month ?? calendar.component(.month, from: birthday)
        let selectedDay = min(day ?? calendar.component(.day, from: birthday), daysInMonth(year: selectedYear, month: selectedMonth))

        var components = DateComponents()
        components.year = selectedYear
        components.month = selectedMonth
        components.day = selectedDay

        if let date = calendar.date(from: components) {
            birthday = min(date, Date())
        }
    }

    private func daysInMonth(year: Int, month: Int) -> Int {
        let calendar = Calendar.current
        var components = DateComponents()
        components.year = year
        components.month = month

        guard let date = calendar.date(from: components),
              let range = calendar.range(of: .day, in: .month, for: date) else {
            return 31
        }

        return range.count
    }

    private func monthName(for month: Int) -> String {
        Calendar.current.monthSymbols[month - 1]
    }

    private func genderIcon(for gender: Gender) -> String {
        switch gender {
        case .male:
            return "person.fill"
        case .female:
            return "person.fill"
        case .other:
            return "sparkles"
        }
    }

    private func activityIcon(for level: ActivityLevel) -> String {
        switch level {
        case .sedentary:
            return "chair.lounge.fill"
        case .light:
            return "figure.walk"
        case .moderate:
            return "figure.run"
        case .active:
            return "flame.fill"
        case .veryActive:
            return "bolt.fill"
        case .extraActive:
            return "bolt.heart.fill"
        }
    }

    private func resetToOnboardingStart() {
        firstName = ""
        birthday = Calendar.current.date(byAdding: .year, value: -25, to: Date()) ?? Date()
        gender = nil
        activityLevel = nil
        calculatedNutrition = nil
        errorMessage = nil

        withAnimation {
            currentStep = 0
        }
    }

    private func clampWeightsToMinimum() {
        let minimum = minimumHealthyWeight
        if goalWeight < minimum { goalWeight = minimum }
    }
}

struct AuthFlowStepContainer<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme

    let systemImage: String
    let title: String
    let subtitle: String
    let accent: Color
    @ViewBuilder let content: Content

    init(
        systemImage: String,
        title: String,
        subtitle: String,
        accent: Color,
        @ViewBuilder content: () -> Content
    ) {
        self.systemImage = systemImage
        self.title = title
        self.subtitle = subtitle
        self.accent = accent
        self.content = content()
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                VStack(spacing: 13) {
                    HomeDashboardIconBadge(
                        systemName: systemImage,
                        color: accent,
                        size: 66,
                        symbolSize: 25
                    )

                    VStack(spacing: 6) {
                        Text(title)
                            .font(.system(size: 28, weight: .black, design: .rounded))
                            .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.78)

                        Text(subtitle)
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                            .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))
                            .multilineTextAlignment(.center)
                            .lineLimit(3)
                            .minimumScaleFactor(0.82)
                    }
                }

                VStack(spacing: 16) {
                    content
                }
                .padding(18)
                .homeDashboardPanel(fill: HomeDashboardStyle.Palette.raisedPanel(for: colorScheme))
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, 26)
            .frame(maxWidth: .infinity)
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }
}

struct AuthFlowChoiceRow: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let subtitle: String?
    let systemImage: String
    let color: Color
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(color.opacity(0.14))
                )

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.76)
                }
            }

            Spacer(minLength: 10)

            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 19, weight: .black))
                .foregroundStyle(isSelected ? color : Color.primary.opacity(0.28))
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.control, style: .continuous)
                .fill(
                    isSelected
                        ? HomeDashboardStyle.Palette.tintedPanel(color, for: colorScheme)
                        : HomeDashboardStyle.Palette.field(for: colorScheme)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.control, style: .continuous)
                .stroke(
                    isSelected ? color.opacity(0.54) : HomeDashboardStyle.Palette.softBorder(for: colorScheme),
                    lineWidth: 1
                )
        )
    }
}

struct AuthFlowPrimaryButton: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let systemImage: String
    var isLoading = false
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .tint(.white)
                } else {
                    Text(title)
                    Image(systemName: systemImage)
                        .font(.system(size: 13, weight: .black))
                }
            }
            .font(.system(size: 16, weight: .black, design: .rounded))
            .foregroundStyle(isEnabled ? .white : HomeDashboardStyle.Palette.tertiaryText(for: colorScheme))
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(
                RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.control, style: .continuous)
                    .fill(isEnabled ? HomeDashboardStyle.Palette.primaryDeep : HomeDashboardStyle.Palette.chrome(for: colorScheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.control, style: .continuous)
                    .stroke(
                        isEnabled
                            ? .white.opacity(0.28)
                            : HomeDashboardStyle.Palette.softBorder(for: colorScheme),
                        lineWidth: 1
                    )
            )
            .shadow(color: isEnabled ? HomeDashboardStyle.Palette.primaryDeep.opacity(0.22) : .clear, radius: 14, x: 0, y: 8)
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
        .disabled(!isEnabled || isLoading)
    }
}

struct AuthFlowSecondaryButton: View {
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .black))

                Text(title)
            }
            .font(.system(size: 15, weight: .black, design: .rounded))
            .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(
                RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.control, style: .continuous)
                    .fill(HomeDashboardStyle.Palette.chrome(for: colorScheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.control, style: .continuous)
                    .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
            )
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
    }
}

struct AuthFlowErrorPanel: View {
    @Environment(\.colorScheme) private var colorScheme

    let message: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14, weight: .heavy))
                .foregroundStyle(HomeDashboardStyle.Palette.red)

            Text(message)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.control, style: .continuous)
                .fill(HomeDashboardStyle.Palette.tintedPanel(HomeDashboardStyle.Palette.red, for: colorScheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.control, style: .continuous)
                .stroke(HomeDashboardStyle.Palette.red.opacity(0.24), lineWidth: 1)
        )
    }
}

struct AuthFlowPrefixField: View {
    @Environment(\.colorScheme) private var colorScheme

    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 18, weight: .black, design: .rounded))
            .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
            .frame(width: 62, height: 56)
            .homeDashboardField(cornerRadius: HomeDashboardStyle.Radius.control)
    }
}

struct AuthFlowMetricCard: View {
    @Environment(\.colorScheme) private var colorScheme

    let value: String
    let title: String
    let color: Color

    var body: some View {
        VStack(spacing: 5) {
            Text(value)
                .font(.system(size: 20, weight: .black, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            Text(title)
                .font(.system(size: 10, weight: .black, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(HomeDashboardStyle.Palette.tintedPanel(color, for: colorScheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(color.opacity(0.18), lineWidth: 1)
        )
    }
}

#Preview {
    OnboardingGoalsView(authManager: AuthManager.shared)
}
