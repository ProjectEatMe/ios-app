import Foundation
import HealthKit

@MainActor
final class HealthKitService: ObservableObject {
    static let shared = HealthKitService()

    private let healthStore = HKHealthStore()

    @Published private(set) var isAuthorized = false
    @Published private(set) var todayActiveCalories: Int = 0
    @Published private(set) var todaySteps: Int = 0
    @Published private(set) var todayExerciseMinutes: Int = 0

    private var observerQueries: [HKObserverQuery] = []

    // Key for tracking if user has granted HealthKit permission
    private let healthKitAuthorizedKey = "healthkit_authorized"

    private init() {
        // Load persisted authorization state
        isAuthorized = UserDefaults.standard.bool(forKey: healthKitAuthorizedKey)
    }

    // MARK: - Availability

    var isHealthKitAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    // MARK: - Authorization

    func requestAuthorization() async -> Bool {
        guard isHealthKitAvailable else {
            return false
        }

        let typesToRead: Set<HKObjectType> = [
            HKObjectType.quantityType(forIdentifier: .activeEnergyBurned)!,
            HKObjectType.quantityType(forIdentifier: .stepCount)!,
            HKObjectType.quantityType(forIdentifier: .appleExerciseTime)!
        ]

        do {
            try await healthStore.requestAuthorization(toShare: [], read: typesToRead)
            // After requesting, try to verify by fetching data
            let granted = await verifyReadAccess()
            isAuthorized = granted
            UserDefaults.standard.set(granted, forKey: healthKitAuthorizedKey)
            return granted
        } catch {
            print("HealthKit authorization error: \(error)")
            return false
        }
    }

    /// Verify we have read access by attempting to fetch data
    /// Returns true if we can successfully query HealthKit
    private func verifyReadAccess() async -> Bool {
        guard isHealthKitAvailable,
              let type = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) else {
            return false
        }

        // Try to execute a simple query - if authorized, it will succeed
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: type,
                quantitySamplePredicate: nil,
                options: .cumulativeSum
            ) { _, result, error in
                // If error is nil, we have access (even if result is nil/zero)
                // A permission error would be returned as an error
                continuation.resume(returning: error == nil)
            }
            healthStore.execute(query)
        }
    }

    // MARK: - Fetch Today's Data

    func fetchTodayData() async {
        guard isHealthKitAvailable else { return }

        async let calories = fetchTodayActiveCalories()
        async let steps = fetchTodaySteps()
        async let exercise = fetchTodayExerciseMinutes()

        let (caloriesResult, stepsResult, exerciseResult) = await (calories, steps, exercise)

        todayActiveCalories = caloriesResult
        todaySteps = stepsResult
        todayExerciseMinutes = exerciseResult
    }

    private func fetchTodayActiveCalories() async -> Int {
        guard let type = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) else {
            return 0
        }

        let (startOfDay, endOfDay) = todayDateRange()
        let predicate = HKQuery.predicateForSamples(withStart: startOfDay, end: endOfDay)

        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: type,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, result, error in
                guard let sum = result?.sumQuantity(), error == nil else {
                    continuation.resume(returning: 0)
                    return
                }
                let calories = Int(sum.doubleValue(for: .kilocalorie()))
                continuation.resume(returning: calories)
            }
            healthStore.execute(query)
        }
    }

    private func fetchTodaySteps() async -> Int {
        guard let type = HKQuantityType.quantityType(forIdentifier: .stepCount) else {
            return 0
        }

        let (startOfDay, endOfDay) = todayDateRange()
        let predicate = HKQuery.predicateForSamples(withStart: startOfDay, end: endOfDay)

        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: type,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, result, error in
                guard let sum = result?.sumQuantity(), error == nil else {
                    continuation.resume(returning: 0)
                    return
                }
                let steps = Int(sum.doubleValue(for: .count()))
                continuation.resume(returning: steps)
            }
            healthStore.execute(query)
        }
    }

    private func fetchTodayExerciseMinutes() async -> Int {
        guard let type = HKQuantityType.quantityType(forIdentifier: .appleExerciseTime) else {
            return 0
        }

        let (startOfDay, endOfDay) = todayDateRange()
        let predicate = HKQuery.predicateForSamples(withStart: startOfDay, end: endOfDay)

        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: type,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, result, error in
                guard let sum = result?.sumQuantity(), error == nil else {
                    continuation.resume(returning: 0)
                    return
                }
                let minutes = Int(sum.doubleValue(for: .minute()))
                continuation.resume(returning: minutes)
            }
            healthStore.execute(query)
        }
    }

    // MARK: - Activity Adjustment Calculation

    /// Calculates the calorie adjustment based on actual vs expected activity.
    /// Positive = more active than expected (bonus calories)
    /// Negative = less active than expected (deficit)
    func calculateActivityAdjustment(
        activityLevel: ActivityLevel,
        bmr: Int
    ) -> Int {
        // Expected active calories based on activity level multiplier
        // TDEE = BMR * multiplier, so active calories = TDEE - BMR = BMR * (multiplier - 1)
        let expectedActiveCalories = expectedDailyActiveCalories(activityLevel: activityLevel, bmr: bmr)

        // Actual active calories burned today
        let actualActiveCalories = todayActiveCalories

        // Adjustment is the difference
        // Cap adjustments to prevent extreme swings
        let rawAdjustment = actualActiveCalories - expectedActiveCalories
        let cappedAdjustment = max(-300, min(500, rawAdjustment))

        return cappedAdjustment
    }

    private func expectedDailyActiveCalories(activityLevel: ActivityLevel, bmr: Int) -> Int {
        let multiplier: Double
        switch activityLevel {
        case .sedentary:
            multiplier = 1.2
        case .light:
            multiplier = 1.35
        case .moderate:
            multiplier = 1.5
        case .active:
            multiplier = 1.65
        case .veryActive:
            multiplier = 1.8
        case .extraActive:
            multiplier = 1.9
        }

        // Active calories = TDEE - BMR = BMR * (multiplier - 1)
        // But we need to prorate for time of day
        let tdee = Double(bmr) * multiplier
        let expectedDaily = Int(tdee - Double(bmr))

        // Prorate based on time of day (linear for simplicity)
        let now = Date()
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: now)
        let hoursPassed = calendar.dateComponents([.hour], from: startOfDay, to: now).hour ?? 0
        let dayProgress = Double(hoursPassed) / 24.0

        return Int(Double(expectedDaily) * dayProgress)
    }

    // MARK: - Real-time Observation

    func startObservingChanges() {
        guard isHealthKitAvailable else { return }

        let types: [HKQuantityTypeIdentifier] = [
            .activeEnergyBurned,
            .stepCount,
            .appleExerciseTime
        ]

        for identifier in types {
            guard let type = HKQuantityType.quantityType(forIdentifier: identifier) else { continue }

            let query = HKObserverQuery(sampleType: type, predicate: nil) { [weak self] _, completionHandler, error in
                guard error == nil else {
                    completionHandler()
                    return
                }

                Task { @MainActor [weak self] in
                    await self?.fetchTodayData()
                }

                completionHandler()
            }

            healthStore.execute(query)
            observerQueries.append(query)
        }
    }

    func stopObservingChanges() {
        for query in observerQueries {
            healthStore.stop(query)
        }
        observerQueries.removeAll()
    }

    // MARK: - Helpers

    private func todayDateRange() -> (start: Date, end: Date) {
        let calendar = Calendar.current
        let now = Date()
        let startOfDay = calendar.startOfDay(for: now)
        let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay) ?? now
        return (startOfDay, endOfDay)
    }
}
