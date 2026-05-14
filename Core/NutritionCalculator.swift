import Foundation

/// Calculates personalized nutrition targets using scientifically-validated formulas
struct NutritionCalculator {

    // MARK: - Input Model

    struct UserProfile {
        let gender: Gender
        let age: Int
        let weightLbs: Int
        let heightFeet: Int
        let heightInches: Int
        let activityLevel: ActivityLevel
        let goalWeightLbs: Int
        let weeklyWeightChangeRate: Double? // nil for maintenance

        var weightKg: Double {
            Double(weightLbs) * 0.453592
        }

        var heightCm: Double {
            let totalInches = Double(heightFeet * 12 + heightInches)
            return totalInches * 2.54
        }

        var goalType: GoalType {
            if goalWeightLbs < weightLbs {
                return .lose
            } else if goalWeightLbs > weightLbs {
                return .gain
            } else {
                return .maintain
            }
        }
    }

    // MARK: - Output Model

    struct CalculatedNutrition {
        let calories: Int
        let proteinGrams: Int
        let carbGrams: Int
        let fatGrams: Int
        let fiberGrams: Int
        let bmr: Int
        let tdee: Int
        let goalType: GoalType
    }

    enum GoalType {
        case lose
        case gain
        case maintain

        var displayName: String {
            switch self {
            case .lose: return "Weight Loss"
            case .gain: return "Weight Gain"
            case .maintain: return "Maintenance"
            }
        }

        var description: String {
            switch self {
            case .lose: return "calorie deficit for fat loss"
            case .gain: return "calorie surplus for muscle gain"
            case .maintain: return "balanced intake to maintain weight"
            }
        }
    }

    // MARK: - Activity Multipliers
    // Using slightly conservative multipliers based on research showing
    // people tend to overestimate activity levels

    private static func activityMultiplier(for level: ActivityLevel) -> Double {
        switch level {
        case .sedentary: return 1.2
        case .light: return 1.35
        case .moderate: return 1.5
        case .active: return 1.65
        case .veryActive: return 1.8
        case .extraActive: return 1.9
        }
    }

    // MARK: - TDEE Calculation

    /// Calculates TDEE (Total Daily Energy Expenditure) for given parameters
    static func calculateTDEE(
        gender: Gender,
        age: Int,
        weightLbs: Int,
        heightFeet: Int,
        heightInches: Int,
        activityLevel: ActivityLevel
    ) -> Int {
        let weightKg = Double(weightLbs) * 0.453592
        let totalInches = Double(heightFeet * 12 + heightInches)
        let heightCm = totalInches * 2.54

        // Mifflin-St Jeor BMR
        let base = (10 * weightKg) + (6.25 * heightCm) - (5 * Double(age))
        let bmr: Double
        switch gender {
        case .male:
            bmr = base + 5
        case .female:
            bmr = base - 161
        case .other:
            bmr = (base + 5 + base - 161) / 2
        }

        let multiplier = activityMultiplier(for: activityLevel)
        return Int(bmr * multiplier)
    }

    /// Result of calculating weekly rate from a calorie goal
    struct CalorieGoalResult {
        let impliedWeeklyRate: Double
        let isContradictory: Bool
        let message: String?
    }

    /// Given a calorie goal, calculates the implied weekly weight change rate
    /// Returns information about whether this contradicts the user's weight goal
    static func calculateImpliedWeeklyRate(
        targetCalories: Int,
        tdee: Int,
        currentWeight: Int,
        goalWeight: Int
    ) -> CalorieGoalResult {
        let calorieDifference = targetCalories - tdee
        let impliedWeeklyRate = abs(Double(calorieDifference)) / 500.0

        // Determine what direction the calories imply
        let caloriesImplyGain = calorieDifference > 0
        let caloriesImplyLoss = calorieDifference < 0
        let caloriesImplyMaintain = calorieDifference == 0

        // Determine what the user's goal is
        let goalIsGain = goalWeight > currentWeight
        let goalIsLoss = goalWeight < currentWeight
        let goalIsMaintain = goalWeight == currentWeight

        // Check for contradictions
        if goalIsGain && caloriesImplyLoss {
            return CalorieGoalResult(
                impliedWeeklyRate: impliedWeeklyRate,
                isContradictory: true,
                message: "This calorie goal would cause weight loss, not gain. Consider lowering your goal weight or increasing calories."
            )
        }

        if goalIsGain && caloriesImplyMaintain {
            return CalorieGoalResult(
                impliedWeeklyRate: 0,
                isContradictory: true,
                message: "This calorie goal equals your maintenance calories. You won't gain weight. Increase calories or set goal weight to maintain."
            )
        }

        if goalIsLoss && caloriesImplyGain {
            return CalorieGoalResult(
                impliedWeeklyRate: impliedWeeklyRate,
                isContradictory: true,
                message: "This calorie goal would cause weight gain, not loss. Consider raising your goal weight or decreasing calories."
            )
        }

        if goalIsLoss && caloriesImplyMaintain {
            return CalorieGoalResult(
                impliedWeeklyRate: 0,
                isContradictory: true,
                message: "This calorie goal equals your maintenance calories. You won't lose weight. Decrease calories or set goal weight to maintain."
            )
        }

        if goalIsMaintain && !caloriesImplyMaintain {
            let direction = caloriesImplyGain ? "gain" : "lose"
            let rateFormatted = String(format: "%.1f", impliedWeeklyRate)
            return CalorieGoalResult(
                impliedWeeklyRate: impliedWeeklyRate,
                isContradictory: true,
                message: "This calorie goal will cause you to \(direction) about \(rateFormatted) lbs/week. Update your goal weight if you want to \(direction) weight."
            )
        }

        // No contradiction - calories align with goal
        return CalorieGoalResult(
            impliedWeeklyRate: min(impliedWeeklyRate, 3.0), // Cap at 3 lbs/week
            isContradictory: false,
            message: nil
        )
    }

    // MARK: - Calculation

    /// Calculate personalized nutrition targets using Mifflin-St Jeor equation
    static func calculate(for profile: UserProfile) -> CalculatedNutrition {
        // Step 1: Calculate BMR using Mifflin-St Jeor equation
        let bmr = calculateBMR(for: profile)

        // Step 2: Calculate TDEE
        let multiplier = activityMultiplier(for: profile.activityLevel)
        let tdee = Int(Double(bmr) * multiplier)

        // Step 3: Adjust calories based on goal
        var adjustedCalories = tdee
        let goalType = profile.goalType

        if goalType != .maintain, let rate = profile.weeklyWeightChangeRate {
            // 1 lb = 3500 calories, so daily adjustment = rate * 500
            let dailyAdjustment = Int(rate * 500)

            if goalType == .lose {
                adjustedCalories = tdee - dailyAdjustment
            } else {
                adjustedCalories = tdee + dailyAdjustment
            }
        }

        // Step 4: Apply safety floors
        let minimumCalories = minimumCaloriesFloor(for: profile.gender)
        adjustedCalories = max(adjustedCalories, minimumCalories)

        // Step 5: Calculate macros
        let macros = calculateMacros(
            calories: adjustedCalories,
            weightLbs: profile.weightLbs,
            goalType: goalType
        )

        return CalculatedNutrition(
            calories: adjustedCalories,
            proteinGrams: macros.protein,
            carbGrams: macros.carbs,
            fatGrams: macros.fat,
            fiberGrams: recommendedFiberGrams(forCalories: adjustedCalories),
            bmr: bmr,
            tdee: tdee,
            goalType: goalType
        )
    }

    // MARK: - BMR Calculation (Mifflin-St Jeor)

    private static func calculateBMR(for profile: UserProfile) -> Int {
        let weight = profile.weightKg
        let height = profile.heightCm
        let age = Double(profile.age)

        // Base calculation: (10 × weight_kg) + (6.25 × height_cm) - (5 × age)
        let base = (10 * weight) + (6.25 * height) - (5 * age)

        switch profile.gender {
        case .male:
            // Men: BMR = base + 5
            return Int(base + 5)
        case .female:
            // Women: BMR = base - 161
            return Int(base - 161)
        case .other:
            // Other: Average of male and female
            let maleBMR = base + 5
            let femaleBMR = base - 161
            return Int((maleBMR + femaleBMR) / 2)
        }
    }

    /// Calculates BMR (Basal Metabolic Rate) using Mifflin-St Jeor equation.
    /// This is the minimum energy your body needs at rest.
    /// Public method for use by HealthKitService to calculate activity adjustments.
    static func calculateBMRPublic(
        gender: Gender,
        age: Int,
        weightLbs: Int,
        heightFeet: Int,
        heightInches: Int
    ) -> Int {
        let weightKg = Double(weightLbs) * 0.453592
        let totalInches = Double(heightFeet * 12 + heightInches)
        let heightCm = totalInches * 2.54

        // Base calculation: (10 × weight_kg) + (6.25 × height_cm) - (5 × age)
        let base = (10 * weightKg) + (6.25 * heightCm) - (5 * Double(age))

        switch gender {
        case .male:
            return Int(base + 5)
        case .female:
            return Int(base - 161)
        case .other:
            let maleBMR = base + 5
            let femaleBMR = base - 161
            return Int((maleBMR + femaleBMR) / 2)
        }
    }

    // MARK: - Minimum Calorie Floors

    /// Returns an absolute minimum safe daily calorie intake for a given gender.
    /// This is a fallback when we can't calculate BMR.
    static func minimumCaloriesFloor(for gender: Gender) -> Int {
        switch gender {
        case .male: return 1500
        case .female: return 1200
        case .other: return 1350
        }
    }

    /// Calculates the minimum safe daily calorie intake based on BMR.
    /// You should never eat below your BMR as it's the energy your body needs just to function at rest.
    /// Takes into account gender, age, weight, and height for a personalized minimum.
    static func minimumSafeCalories(
        gender: Gender,
        age: Int,
        weightLbs: Int,
        heightFeet: Int,
        heightInches: Int
    ) -> Int {
        let weightKg = Double(weightLbs) * 0.453592
        let totalInches = Double(heightFeet * 12 + heightInches)
        let heightCm = totalInches * 2.54

        // Mifflin-St Jeor BMR calculation
        let base = (10 * weightKg) + (6.25 * heightCm) - (5 * Double(age))
        let bmr: Int
        switch gender {
        case .male:
            bmr = Int(base + 5)
        case .female:
            bmr = Int(base - 161)
        case .other:
            bmr = Int((base + 5 + base - 161) / 2)
        }

        // BMR is the absolute minimum - but we also enforce the gender-based floor
        // in case of edge cases (very small/young people)
        let absoluteFloor = minimumCaloriesFloor(for: gender)
        return max(bmr, absoluteFloor)
    }

    // MARK: - Healthy Weight Validation

    struct HealthyWeightValidator {
        /// Minimum healthy BMI thresholds by gender
        /// Men typically have higher muscle mass, so a slightly higher threshold is appropriate
        static func minimumHealthyBMI(for gender: Gender?) -> Double {
            switch gender {
            case .male: return 19.0
            case .female: return 18.5
            case .other, .none: return 18.5
            }
        }

        /// Calculate minimum healthy weight for given height and gender
        static func minimumHealthyWeight(heightFeet: Int, heightInches: Int, gender: Gender?) -> Int {
            let totalInches = heightFeet * 12 + heightInches
            guard totalInches > 0 else { return 80 }
            let bmi = minimumHealthyBMI(for: gender)
            let exactWeight = (bmi * pow(Double(totalInches), 2)) / 703.0
            return Int(ceil(exactWeight)) // Round up for safety
        }
    }

    // MARK: - Macro Calculation

    private static func calculateMacros(
        calories: Int,
        weightLbs: Int,
        goalType: GoalType
    ) -> (protein: Int, carbs: Int, fat: Int) {
        let weight = Double(weightLbs)
        let totalCalories = Double(calories)

        // Protein based on body weight and goal
        let proteinPerLb: Double
        switch goalType {
        case .lose, .gain:
            proteinPerLb = 1.0  // 1g per lb body weight
        case .maintain:
            proteinPerLb = 0.8  // 0.8g per lb body weight
        }

        let proteinGrams = Int(weight * proteinPerLb)
        let proteinCalories = Double(proteinGrams * 4)

        // Fat: use percentage of total calories (25-30%) to ensure adequate intake
        // This prevents the issue of too-low fat when calories are high
        let fatPercentage: Double
        switch goalType {
        case .lose:
            fatPercentage = 0.25  // 25% - lower end for cutting
        case .gain:
            fatPercentage = 0.28  // 28% - moderate for bulking
        case .maintain:
            fatPercentage = 0.27  // 27% - balanced
        }

        let fatCalories = totalCalories * fatPercentage
        let fatGrams = Int(fatCalories / 9)

        // Remaining calories go to carbs
        let remainingCalories = max(0, totalCalories - proteinCalories - fatCalories)
        let carbGrams = Int(remainingCalories / 4)

        return (protein: proteinGrams, carbs: carbGrams, fat: fatGrams)
    }

    static func recommendedFiberGrams(forCalories calories: Int) -> Int {
        max(14, Int((Double(calories) * 14 / 1_000).rounded()))
    }

    // MARK: - Macro Redistribution

    /// Recalculates macros when calories change, using standard ratios based on weight and goal type
    static func recalculateMacrosForCalories(
        newCalories: Int,
        weightLbs: Int,
        goalType: GoalType
    ) -> (protein: Int, carbs: Int, fat: Int) {
        calculateMacros(calories: newCalories, weightLbs: weightLbs, goalType: goalType)
    }

    /// Redistributes carbs and fat when protein changes, keeping total calories fixed
    /// Splits the remaining calories between carbs and fat proportionally
    static func redistributeForProteinChange(
        newProtein: Int,
        currentCalories: Int,
        currentCarbs: Int,
        currentFat: Int
    ) -> (carbs: Int, fat: Int) {
        let proteinCalories = newProtein * 4
        let remainingCalories = max(0, currentCalories - proteinCalories)

        // Calculate current carb/fat ratio to preserve relative proportions
        let currentCarbCalories = Double(currentCarbs * 4)
        let currentFatCalories = Double(currentFat * 9)
        let currentNonProteinCalories = currentCarbCalories + currentFatCalories

        if currentNonProteinCalories > 0 {
            let carbRatio = currentCarbCalories / currentNonProteinCalories
            let newCarbCalories = Double(remainingCalories) * carbRatio
            let newFatCalories = Double(remainingCalories) * (1 - carbRatio)
            return (carbs: max(0, Int(newCarbCalories / 4)), fat: max(0, Int(newFatCalories / 9)))
        } else {
            // Default to 50/50 split if no existing ratio
            let halfCalories = remainingCalories / 2
            return (carbs: max(0, halfCalories / 4), fat: max(0, halfCalories / 9))
        }
    }

    /// Redistributes carbs when fat changes, keeping calories and protein fixed
    static func redistributeForFatChange(
        newFat: Int,
        currentCalories: Int,
        currentProtein: Int
    ) -> Int {
        let proteinCalories = currentProtein * 4
        let fatCalories = newFat * 9
        let remainingCalories = max(0, currentCalories - proteinCalories - fatCalories)
        return max(0, remainingCalories / 4)
    }

    /// Redistributes fat when carbs change, keeping calories and protein fixed
    static func redistributeForCarbsChange(
        newCarbs: Int,
        currentCalories: Int,
        currentProtein: Int
    ) -> Int {
        let proteinCalories = currentProtein * 4
        let carbCalories = newCarbs * 4
        let remainingCalories = max(0, currentCalories - proteinCalories - carbCalories)
        return max(0, remainingCalories / 9)
    }
}
