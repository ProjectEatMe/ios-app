import SwiftUI
import PostHog

struct OnboardingGoalsView: View {
    @ObservedObject var authManager: AuthManager

    // Profile info
    @State private var firstName: String = ""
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
                    .padding(.top, 8)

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
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .padding(.horizontal)
                }

                navigationButtons
                    .padding(.horizontal, 24)
                    .padding(.bottom, 32)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Set Up Your Profile")
            .navigationBarTitleDisplayMode(.inline)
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
                    .fill(index <= currentStep ? Color.accentColor : Color.gray.opacity(0.3))
                    .frame(height: 4)
            }
        }
        .padding(.horizontal, 24)
    }

    // MARK: - Profile Steps

    private var nameStep: some View {
        VStack(spacing: 32) {
            Spacer()

            Image(systemName: "person.fill")
                .font(.system(size: 64))
                .foregroundStyle(Color.accentColor)

            VStack(spacing: 8) {
                Text("What's your name?")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("We'll use this to personalize your experience")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            TextField("First name", text: $firstName)
                .font(.system(size: 24, weight: .medium))
                .multilineTextAlignment(.center)
                .padding()
                .background(Color(.secondarySystemGroupedBackground))
                .cornerRadius(12)
                .padding(.horizontal, 48)
                .submitLabel(.done)
                .onSubmit {
                    dismissKeyboard()
                }

            Spacer()
            Spacer()
        }
        .onTapGesture {
            dismissKeyboard()
        }
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private var birthdayStep: some View {
        VStack(spacing: 32) {
            Spacer()

            Image(systemName: "calendar")
                .font(.system(size: 64))
                .foregroundStyle(.purple)

            VStack(spacing: 8) {
                Text("When's your birthday?")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("This helps us calculate your nutritional needs")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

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

            Spacer()
        }
    }

    private var genderStep: some View {
        VStack(spacing: 32) {
            Spacer()

            Image(systemName: "person.2.fill")
                .font(.system(size: 64))
                .foregroundStyle(.blue)

            VStack(spacing: 8) {
                Text("What's your gender?")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("This helps us personalize your experience")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            VStack(spacing: 12) {
                genderButton(title: "Male", value: .male)
                genderButton(title: "Female", value: .female)
                genderButton(title: "Other", value: .other)
            }
            .padding(.horizontal, 48)

            Spacer()
            Spacer()
        }
    }

    private func genderButton(title: String, value: Gender) -> some View {
        Button {
            gender = value
        } label: {
            Text(title)
                .font(.system(size: 18, weight: .medium))
                .frame(maxWidth: .infinity)
                .padding()
                .background(gender == value ? Color.accentColor : Color(.secondarySystemGroupedBackground))
                .foregroundStyle(gender == value ? .white : .primary)
                .cornerRadius(12)
        }
    }

    private var activityLevelStep: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "figure.run")
                .font(.system(size: 64))
                .foregroundStyle(.orange)

            VStack(spacing: 8) {
                Text("How active are you?")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("This helps us estimate your daily calorie needs")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            VStack(spacing: 8) {
                ForEach(ActivityLevel.allCases, id: \.self) { level in
                    activityLevelButton(level: level)
                }
            }
            .padding(.horizontal, 24)

            Spacer()
        }
    }

    private func activityLevelButton(level: ActivityLevel) -> some View {
        Button {
            activityLevel = level
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(level.displayName)
                        .font(.system(size: 16, weight: .semibold))
                    Text(level.description)
                        .font(.system(size: 12))
                        .foregroundStyle(activityLevel == level ? .white.opacity(0.8) : .secondary)
                }
                Spacer()
                if activityLevel == level {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .bold))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(activityLevel == level ? Color.accentColor : Color(.secondarySystemGroupedBackground))
            .foregroundStyle(activityLevel == level ? .white : .primary)
            .cornerRadius(12)
        }
    }

    private var bodyMeasurementsStep: some View {
        VStack(spacing: 16) {
            Spacer()

            Image(systemName: "figure.stand")
                .font(.system(size: 64))
                .foregroundStyle(.green)

            VStack(spacing: 8) {
                Text("Height and Weight")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("Used to personalize your calorie recommendations")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            HStack(spacing: 0) {
                // Height Pickers
                VStack(spacing: 4) {
                    Text("Height")
                        .font(.headline)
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

                // Weight Picker
                VStack(spacing: 4) {
                    Text("Weight")
                        .font(.headline)
                        .foregroundStyle(.secondary)

                    Picker("Weight", selection: $weight) {
                        ForEach(60...400, id: \.self) { lbs in
                            Text("\(lbs) lbs").tag(lbs)
                        }
                    }
                    .pickerStyle(.wheel)
                }
                .frame(maxWidth: .infinity)
            }
            .frame(height: 180)

            Spacer()
        }
    }

    private var goalWeightStep: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "target")
                .font(.system(size: 64))
                .foregroundStyle(.orange)

            VStack(spacing: 8) {
                Text("Goal Weight")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("What weight are you working towards?")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Picker("Goal Weight", selection: $goalWeight) {
                ForEach(minimumHealthyWeight...400, id: \.self) { lbs in
                    Text("\(lbs) lbs").tag(lbs)
                }
            }
            .pickerStyle(.wheel)
            .frame(height: 150)

            // Show gain/lose message
            if goalWeight != weight {
                let difference = abs(goalWeight - weight)
                let action = goalWeight > weight ? "gain" : "lose"
                Text("You want to \(action) \(difference) lbs")
                    .font(.headline)
                    .foregroundStyle(goalWeight > weight ? .green : .blue)
            } else {
                Text("Maintain current weight")
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
    }

    private var weightChangeRateStep: some View {
        let weightDifference = abs(goalWeight - weight)
        let weeksToGoal = Double(weightDifference) / weeklyWeightChangeRate
        let daysToGoal = Int(weeksToGoal * 7)
        let endDate = Calendar.current.date(byAdding: .day, value: daysToGoal, to: Date()) ?? Date()

        return VStack(spacing: 24) {
            Spacer()

            Image(systemName: "speedometer")
                .font(.system(size: 64))
                .foregroundStyle(.purple)

            VStack(spacing: 8) {
                Text("How fast?")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("Choose your weekly \(goalWeight > weight ? "gain" : "loss") rate")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            VStack(spacing: 16) {
                Text(String(format: "%.1f lbs/week", weeklyWeightChangeRate))
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(.purple)

                Slider(value: $weeklyWeightChangeRate, in: 0.2...3.0, step: 0.1)
                    .tint(.purple)
                    .padding(.horizontal, 32)
            }

            // Time estimate box
            VStack(spacing: 8) {
                Text("You will reach your goal in")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if daysToGoal < 30 {
                    Text("\(daysToGoal) days")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                } else {
                    let months = daysToGoal / 30
                    let remainingDays = daysToGoal % 30
                    if remainingDays == 0 {
                        Text("\(months) month\(months == 1 ? "" : "s")")
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                    } else {
                        Text("\(months) month\(months == 1 ? "" : "s") \(remainingDays) days")
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                    }
                }

                Text(endDate, format: .dateTime.month().day().year(.twoDigits))
                    .font(.headline)
                    .foregroundStyle(.purple)
            }
            .frame(maxWidth: .infinity)
            .padding()
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 32)

            // Warning for fast weight change
            if weeklyWeightChangeRate > 2.0 {
                Text("Fast weight \(goalWeight > weight ? "gain" : "loss") can lead to \(goalWeight > weight ? "excess fat or bloating" : "muscle loss or fatigue")")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            Spacer()
        }
    }

    private var nutritionResultsStep: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "chart.pie.fill")
                .font(.system(size: 64))
                .foregroundStyle(.green)

            VStack(spacing: 8) {
                Text("Your Daily Targets")
                    .font(.title2)
                    .fontWeight(.bold)

                if let nutrition = calculatedNutrition {
                    Text("Based on your \(nutrition.goalType.displayName.lowercased()) goal")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
            }

            if let nutrition = calculatedNutrition {
                // Calorie display
                VStack(spacing: 4) {
                    Text("\(nutrition.calories)")
                        .font(.system(size: 56, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                    Text("calories per day")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)

                // Macro boxes
                HStack(spacing: 12) {
                    macroBox(
                        title: "Protein",
                        grams: nutrition.proteinGrams,
                        color: .blue
                    )
                    macroBox(
                        title: "Carbs",
                        grams: nutrition.carbGrams,
                        color: .orange
                    )
                    macroBox(
                        title: "Fat",
                        grams: nutrition.fatGrams,
                        color: .purple
                    )
                    macroBox(
                        title: "Fiber",
                        grams: nutrition.fiberGrams,
                        color: .green
                    )
                }
                .padding(.horizontal, 24)

                // Goal explanation
                VStack(spacing: 4) {
                    Text("This gives you a \(nutrition.goalType.description)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    if nutrition.goalType != .maintain {
                        let deficit = abs(nutrition.tdee - nutrition.calories)
                        Text("\(deficit) cal \(nutrition.goalType == .lose ? "deficit" : "surplus") from your \(nutrition.tdee) cal TDEE")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 32)
                .padding(.top, 8)

                Text("You can adjust these targets later in Settings")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 4)
            } else {
                ProgressView()
                    .padding()
            }

            Spacer()
        }
        .onAppear {
            calculateNutrition()
        }
    }

    private func macroBox(title: String, grams: Int, color: Color) -> some View {
        VStack(spacing: 4) {
            Text("\(grams)g")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .foregroundStyle(color)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(color.opacity(0.1))
        .cornerRadius(12)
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
                Button {
                    withAnimation {
                        currentStep -= 1
                    }
                } label: {
                    Text("Back")
                        .fontWeight(.medium)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color(.systemBackground))
                        .foregroundStyle(Color.accentColor)
                        .cornerRadius(12)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.accentColor, lineWidth: 1)
                        )
                }
            }

            Button {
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
            } label: {
                Group {
                    if isLoading {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Text(currentStep < totalSteps - 1 ? "Next" : "Get Started")
                            .fontWeight(.semibold)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(canProceed ? Color.accentColor : Color.gray.opacity(0.5))
                .foregroundStyle(.white)
                .cornerRadius(12)
            }
            .disabled(isLoading || !canProceed)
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
                email: nil,
                phone: authManager.currentPhone,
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

            try await supabase
                .from("profiles")
                .upsert(profile)
                .execute()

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

                try await supabase
                    .from("nutrition_goals")
                    .upsert(nutritionGoals)
                    .execute()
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
            errorMessage = "Failed to save. Please try again."
            print("Save error: \(error)")
        }

        isLoading = false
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

#Preview {
    OnboardingGoalsView(authManager: AuthManager.shared)
}
