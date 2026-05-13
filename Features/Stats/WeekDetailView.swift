import SwiftUI
import PostHog

struct WeekDetailView: View {
    let weekStats: WeekStats
    let mealEditor: any AIMealEditing

    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager
    @State private var dailyStats: [DayStats] = []
    @State private var isLoading = true

    private let accentColor = Color(red: 0.35, green: 0.78, blue: 0.48)
    private let overColor = Color(red: 0.95, green: 0.45, blue: 0.35)

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 24) {
                headerSection
                weeklyChartCard
                dailyBreakdownSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 40)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await loadDailyStats()
        }
        .onAppear {
            let calendar = Calendar.current
            let weeksAgo = calendar.dateComponents([.weekOfYear], from: weekStats.startDate, to: Date()).weekOfYear ?? 0

            PostHogSDK.shared.capture("stats_week_detail_viewed", properties: [
                "is_current_week": weekStats.isCurrentWeek,
                "weeks_ago": weeksAgo
            ])
        }
        .navigationDestination(for: DayStats.self) { dayStats in
            DayDetailView(dayStats: dayStats, mealEditor: mealEditor)
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack {
            Text(weekStats.isCurrentWeek ? "This Week" : "Week \(weekStats.weekNumber)")
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)

            Spacer()

            Text(weekStats.dateRange)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(Color(uiColor: .tertiarySystemGroupedBackground))
                )
        }
    }

    // MARK: - Weekly Chart Card

    private var weeklyChartCard: some View {
        VStack(spacing: 20) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Weekly Calories")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)

                    Text("\(dailyStats.map(\.totals.calories).reduce(0, +))")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                    + Text(" kcal")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text("Daily Avg")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.tertiary)

                    let daysWithData = dailyStats.filter { $0.totals.calories > 0 }.count
                    let avg = daysWithData > 0 ? dailyStats.map(\.totals.calories).reduce(0, +) / daysWithData : 0
                    Text("\(avg) kcal")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }

            // Bar Chart
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(dailyStats) { day in
                    let isOver = day.totals.calories > nutritionStore.goals.calories
                    let isToday = Calendar.current.isDateInToday(day.date)

                    VStack(spacing: 8) {
                        // Bar
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(barColor(isOver: isOver, isToday: isToday))
                            .frame(height: barHeight(for: day.totals.calories, in: dailyStats))
                            .frame(maxWidth: .infinity)
                            .overlay(
                                isOver ?
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .stroke(overColor, lineWidth: 2)
                                    : nil
                            )

                        // Day label with dot indicator for today
                        VStack(spacing: 4) {
                            Text(dayLabel(for: day.date))
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(
                                    isToday ? .primary : .tertiary
                                )

                            Circle()
                                .fill(isToday ? accentColor : .clear)
                                .frame(width: 4, height: 4)
                        }
                    }
                }
            }
            .frame(height: 140)
            .padding(.top, 8)
        }
        .padding(20)
        .background(cardBackground)
    }

    private func dayLabel(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEEE" // Single letter day name
        return formatter.string(from: date)
    }

    private func fullDayName(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE" // Full day name
        return formatter.string(from: date)
    }

    private func barHeight(for calories: Int, in stats: [DayStats]) -> CGFloat {
        let maxCalories = max(stats.map(\.totals.calories).max() ?? 1, nutritionStore.goals.calories)
        guard maxCalories > 0 else { return 10 }
        let ratio = CGFloat(calories) / CGFloat(maxCalories)
        return max(ratio * 100, calories > 0 ? 10 : 4)
    }

    private func barColor(isOver: Bool, isToday: Bool) -> Color {
        if isOver {
            return overColor
        } else if isToday {
            return accentColor
        } else {
            return accentColor.opacity(0.4)
        }
    }

    // MARK: - Daily Breakdown Section

    private var dailyBreakdownSection: some View {
        let stats = visibleDailyStats
        let todayStats = stats.first { Calendar.current.isDateInToday($0.date) }
        let earlierStats = stats.filter { !Calendar.current.isDateInToday($0.date) }

        return VStack(alignment: .leading, spacing: 16) {
            Text("Daily Breakdown")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)

            if isLoading {
                loadingCard
            } else {
                if let todayStats {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Today")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)

                        NavigationLink(value: todayStats) {
                            dayCard(todayStats)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !earlierStats.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(weekStats.isCurrentWeek ? "Earlier This Week" : "Days")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)

                        VStack(spacing: 12) {
                            ForEach(earlierStats) { day in
                                NavigationLink(value: day) {
                                    dayCard(day)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                } else if todayStats == nil {
                    VStack(spacing: 12) {
                        ForEach(stats) { day in
                            NavigationLink(value: day) {
                                dayCard(day)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var visibleDailyStats: [DayStats] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        if weekStats.isCurrentWeek {
            return dailyStats
                .filter { calendar.startOfDay(for: $0.date) <= today }
                .sorted { $0.date > $1.date }
        }

        return dailyStats.sorted { $0.date > $1.date }
    }

    private var loadingCard: some View {
        HStack(spacing: 12) {
            ProgressView()
            Text("Loading stats...")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .background(cardBackground)
    }

    private func dayCard(_ day: DayStats) -> some View {
        let isCaloriesOver = day.totals.calories > nutritionStore.goals.calories
        let caloriesOverAmount = day.totals.calories - nutritionStore.goals.calories
        let isToday = Calendar.current.isDateInToday(day.date)

        return VStack(spacing: 14) {
            // Header row
            HStack {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(fullDayName(for: day.date))
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(.primary)

                        Text(day.shortDate)
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(.tertiary)
                    }

                    if isToday {
                        Text("Today")
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(accentColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(accentColor.opacity(0.15))
                            )
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 4) {
                        Text("\(day.totals.calories)")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(isCaloriesOver ? overColor : .primary)

                        if isCaloriesOver {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(overColor)
                        }
                    }

                    if isCaloriesOver {
                        Text("+\(caloriesOverAmount) over")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(overColor)
                    } else {
                        Text("of \(nutritionStore.goals.calories) kcal")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            // Progress bar
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(isCaloriesOver ? overColor.opacity(0.2) : Color(uiColor: .systemGray5))
                        .frame(height: 8)

                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(progressColor(for: day))
                        .frame(width: progressWidth(for: day, in: geometry.size.width), height: 8)
                }
            }
            .frame(height: 8)

            // Macros row
            HStack(spacing: 0) {
                macroItem(
                    name: "Protein",
                    value: Int(day.totals.proteinGrams.rounded()),
                    goal: Int(nutritionStore.goals.proteinGrams.rounded()),
                    color: Color(red: 0.95, green: 0.62, blue: 0.22)
                )

                Spacer()

                macroItem(
                    name: "Carbs",
                    value: Int(day.totals.carbGrams.rounded()),
                    goal: Int(nutritionStore.goals.carbGrams.rounded()),
                    color: Color(red: 0.35, green: 0.55, blue: 0.95)
                )

                Spacer()

                macroItem(
                    name: "Fat",
                    value: Int(day.totals.fatGrams.rounded()),
                    goal: Int(nutritionStore.goals.fatGrams.rounded()),
                    color: Color(red: 0.85, green: 0.35, blue: 0.45)
                )

                Spacer()

                HStack(spacing: 4) {
                    Image(systemName: "fork.knife")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)

                    Text("\(day.mealCount)")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)

                    Text("meals")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(16)
        .background(cardBackground)
    }

    private func macroItem(name: String, value: Int, goal: Int, color: Color) -> some View {
        let isOver = value > goal
        let overAmount = value - goal

        return HStack(spacing: 6) {
            Circle()
                .fill(isOver ? overColor : color)
                .frame(width: 8, height: 8)

            Text("\(value)")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(isOver ? overColor : .primary)

            if isOver {
                Text("+\(overAmount)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(overColor)
            } else {
                Text("/ \(goal)g")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func progressColor(for day: DayStats) -> Color {
        let progress = Double(day.totals.calories) / Double(nutritionStore.goals.calories)
        if progress > 1.0 {
            return overColor
        } else if progress >= 1.0 {
            return accentColor
        } else if progress >= 0.7 {
            return Color(red: 0.95, green: 0.62, blue: 0.22)
        } else {
            return accentColor.opacity(0.6)
        }
    }

    private func progressWidth(for day: DayStats, in totalWidth: CGFloat) -> CGFloat {
        guard nutritionStore.goals.calories > 0 else { return 0 }
        let progress = min(Double(day.totals.calories) / Double(nutritionStore.goals.calories), 1.0)
        return totalWidth * CGFloat(progress)
    }

    // MARK: - Data Loading

    private func loadDailyStats() async {
        guard let userId = authManager.currentUserId else {
            isLoading = false
            return
        }

        let calendar = Calendar.current

        do {
            let dbMeals = try await DatabaseService.shared.fetchMeals(
                userId: userId,
                startDate: weekStats.startDate,
                endDate: weekStats.endDate
            )
            let persistedMeals = dbMeals.map { Meal(from: $0) }
            let meals = DayStats.mergedMealHistory(
                persistedMeals: persistedMeals,
                localMeals: nutritionStore.meals
            )

            dailyStats = DayStats.dailySeries(
                from: meals,
                startDate: weekStats.startDate,
                dayCount: 7,
                calendar: calendar
            )
        } catch {
            dailyStats = DayStats.dailySeries(
                from: [],
                startDate: weekStats.startDate,
                dayCount: 7,
                calendar: calendar
            )
            print("Failed to load week stats: \(error)")
        }

        isLoading = false
    }

    // MARK: - Helpers

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color(uiColor: .secondarySystemGroupedBackground))
    }
}

// MARK: - Preview

struct WeekDetailView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            WeekDetailView(
                weekStats: WeekStats(
                    weekNumber: 1,
                    startDate: Calendar.current.date(byAdding: .day, value: -6, to: Date())!,
                    endDate: Date(),
                    totalCalories: 12500,
                    totalProtein: 580,
                    totalCarbs: 420,
                    totalFat: 320,
                    daysWithData: 7,
                    totalMeals: 21
                ),
                mealEditor: SupabaseMealService()
            )
        }
        .environmentObject(NutritionStore.preview)
        .environmentObject(AuthManager.shared)
    }
}
