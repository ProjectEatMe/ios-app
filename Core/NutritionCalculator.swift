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

    // MARK: - Minimum Calorie Floors

    private static func minimumCaloriesFloor(for gender: Gender) -> Int {
        switch gender {
        case .male: return 1500
        case .female: return 1200
        case .other: return 1350
        }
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
}
