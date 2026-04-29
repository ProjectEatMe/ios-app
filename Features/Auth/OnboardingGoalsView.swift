import SwiftUI

struct OnboardingGoalsView: View {
    @ObservedObject var authManager: AuthManager

    // Profile info
    @State private var firstName: String = ""
    @State private var age: Double = 25
    @State private var weight: Double = 150
    @State private var heightFeet: Int = 5
    @State private var heightInches: Int = 8

    // Nutrition goals
    @State private var calories: Double = 2000
    @State private var protein: Double = 150
    @State private var carbs: Double = 200
    @State private var fat: Double = 65

    @State private var currentStep = 0
    @State private var isLoading = false
    @State private var errorMessage: String?

    private let totalSteps = 8

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                progressIndicator
                    .padding(.top, 8)

                TabView(selection: $currentStep) {
                    nameStep.tag(0)
                    ageStep.tag(1)
                    weightStep.tag(2)
                    heightStep.tag(3)
                    caloriesStep.tag(4)
                    proteinStep.tag(5)
                    carbsStep.tag(6)
                    fatStep.tag(7)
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

            Spacer()
            Spacer()
        }
    }

    private var ageStep: some View {
        goalStepView(
            icon: "calendar",
            iconColor: .purple,
            title: "How old are you?",
            subtitle: "This helps us calculate your nutritional needs",
            value: $age,
            range: 13...100,
            step: 1,
            unit: "years old"
        )
    }

    private var weightStep: some View {
        goalStepView(
            icon: "scalemass.fill",
            iconColor: .green,
            title: "What's your weight?",
            subtitle: "Used to personalize your calorie recommendations",
            value: $weight,
            range: 80...400,
            step: 1,
            unit: "lbs"
        )
    }

    private var heightStep: some View {
        VStack(spacing: 32) {
            Spacer()

            Image(systemName: "ruler.fill")
                .font(.system(size: 64))
                .foregroundStyle(.blue)

            VStack(spacing: 8) {
                Text("What's your height?")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("This helps us calculate your BMI and calorie needs")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            HStack(spacing: 24) {
                VStack(spacing: 8) {
                    Text("\(heightFeet)")
                        .font(.system(size: 56, weight: .bold, design: .rounded))
                        .foregroundStyle(.blue)
                    Text("feet")
                        .font(.headline)
                        .foregroundStyle(.secondary)

                    Stepper("", value: $heightFeet, in: 3...8)
                        .labelsHidden()
                }

                VStack(spacing: 8) {
                    Text("\(heightInches)")
                        .font(.system(size: 56, weight: .bold, design: .rounded))
                        .foregroundStyle(.blue)
                    Text("inches")
                        .font(.headline)
                        .foregroundStyle(.secondary)

                    Stepper("", value: $heightInches, in: 0...11)
                        .labelsHidden()
                }
            }

            Spacer()
            Spacer()
        }
    }

    // MARK: - Nutrition Steps

    private var caloriesStep: some View {
        goalStepView(
            icon: "flame.fill",
            iconColor: .orange,
            title: "Daily Calories",
            subtitle: "How many calories do you want to consume each day?",
            value: $calories,
            range: 1000...5000,
            step: 50,
            unit: "kcal"
        )
    }

    private var proteinStep: some View {
        goalStepView(
            icon: "p.circle.fill",
            iconColor: .red,
            title: "Protein Goal",
            subtitle: "Protein helps build and repair muscle tissue.",
            value: $protein,
            range: 30...400,
            step: 5,
            unit: "grams"
        )
    }

    private var carbsStep: some View {
        goalStepView(
            icon: "c.circle.fill",
            iconColor: .blue,
            title: "Carbohydrate Goal",
            subtitle: "Carbs are your body's main source of energy.",
            value: $carbs,
            range: 50...500,
            step: 5,
            unit: "grams"
        )
    }

    private var fatStep: some View {
        goalStepView(
            icon: "f.circle.fill",
            iconColor: .yellow,
            title: "Fat Goal",
            subtitle: "Healthy fats support hormone production and nutrient absorption.",
            value: $fat,
            range: 20...200,
            step: 5,
            unit: "grams"
        )
    }

    private func goalStepView(
        icon: String,
        iconColor: Color,
        title: String,
        subtitle: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        unit: String
    ) -> some View {
        VStack(spacing: 32) {
            Spacer()

            Image(systemName: icon)
                .font(.system(size: 64))
                .foregroundStyle(iconColor)

            VStack(spacing: 8) {
                Text(title)
                    .font(.title2)
                    .fontWeight(.bold)

                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }

            VStack(spacing: 16) {
                Text("\(Int(value.wrappedValue))")
                    .font(.system(size: 56, weight: .bold, design: .rounded))
                    .foregroundStyle(iconColor)

                Text(unit)
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 24) {
                Button {
                    if value.wrappedValue - step >= range.lowerBound {
                        value.wrappedValue -= step
                    }
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(iconColor)
                }

                Slider(value: value, in: range, step: step)
                    .tint(iconColor)
                    .frame(maxWidth: 200)

                Button {
                    if value.wrappedValue + step <= range.upperBound {
                        value.wrappedValue += step
                    }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(iconColor)
                }
            }
            .padding(.horizontal, 24)

            Spacer()
            Spacer()
        }
    }

    private var canProceed: Bool {
        if currentStep == 0 {
            return !firstName.trimmingCharacters(in: .whitespaces).isEmpty
        }
        return true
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
            // Save profile
            let profile = DBProfile(
                id: userId,
                email: nil,
                phone: authManager.currentPhone,
                displayName: firstName.trimmingCharacters(in: .whitespaces),
                age: Int(age),
                weightLbs: Int(weight),
                heightFeet: heightFeet,
                heightInches: heightInches,
                createdAt: nil,
                updatedAt: nil
            )

            try await supabase
                .from("profiles")
                .upsert(profile)
                .execute()

            // Save goals
            let goals = DBNutritionGoals(
                userId: userId,
                calories: Int(calories),
                proteinGrams: protein,
                carbGrams: carbs,
                fatGrams: fat,
                updatedAt: nil
            )

            try await supabase
                .from("nutrition_goals")
                .upsert(goals)
                .execute()

            authManager.completeOnboarding()
        } catch {
            errorMessage = "Failed to save. Please try again."
            print("Save error: \(error)")
        }

        isLoading = false
    }
}

#Preview {
    OnboardingGoalsView(authManager: AuthManager.shared)
}
