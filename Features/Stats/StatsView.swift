import SwiftUI
import PostHog

struct DayStats: Identifiable, Hashable {
    let date: Date
    let totals: NutritionTotals
    let mealCount: Int

    var id: String {
        DatabaseDateCoding.string(from: date)
    }

    var dayName: String {
        let formatter = DateFormatter()
        if Calendar.current.isDateInToday(date) {
            return "Today"
        } else if Calendar.current.isDateInYesterday(date) {
            return "Yesterday"
        } else {
            formatter.dateFormat = "EEE"
            return formatter.string(from: date)
        }
    }

    var fullDayName: String {
        if Calendar.current.isDateInToday(date) { return "Today" }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE"
        return formatter.string(from: date)
    }

    var weekdayName: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE"
        return formatter.string(from: date)
    }

    var shortDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }

    var longDate: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d"
        return formatter.string(from: date)
    }

    static func dailySeries(from meals: [Meal], startDate: Date, dayCount: Int, calendar: Calendar = .current) -> [DayStats] {
        let startOfRange = calendar.startOfDay(for: startDate)

        return (0..<dayCount).map { dayOffset in
            let date = calendar.date(byAdding: .day, value: dayOffset, to: startOfRange) ?? startOfRange
            return stats(for: date, meals: meals, calendar: calendar)
        }
    }

    static func stats(for date: Date, meals: [Meal], calendar: Calendar = .current) -> DayStats {
        let startOfDay = calendar.startOfDay(for: date)
        let dayMeals = meals.filter { meal in
            !meal.isAnalyzing && !meal.isFailed &&
            calendar.isDate(meal.createdAt, inSameDayAs: startOfDay)
        }

        let totals = dayMeals.reduce(NutritionTotals.zero) { $0 + $1.totals }

        return DayStats(
            date: startOfDay,
            totals: totals,
            mealCount: dayMeals.count
        )
    }

    static func mergedMealHistory(persistedMeals: [Meal], localMeals: [Meal]) -> [Meal] {
        var mealsByID: [UUID: Meal] = [:]

        for meal in persistedMeals where mealsByID[meal.id] == nil {
            mealsByID[meal.id] = meal
        }

        for localMeal in localMeals {
            guard let persistedMeal = mealsByID[localMeal.id] else {
                mealsByID[localMeal.id] = localMeal
                continue
            }

            if localMeal.isAnalyzing || localMeal.isFailed {
                mealsByID[localMeal.id] = localMeal.mergedWithPersistedMeal(persistedMeal)
            } else {
                var mergedMeal = localMeal
                if mergedMeal.thumbnailData == nil {
                    mergedMeal.thumbnailData = persistedMeal.thumbnailData
                }
                if mergedMeal.thumbnailUrl == nil {
                    mergedMeal.thumbnailUrl = persistedMeal.thumbnailUrl
                }
                mergedMeal.isPersisted = localMeal.isPersisted || persistedMeal.isPersisted
                mealsByID[localMeal.id] = mergedMeal
            }
        }

        return mealsByID.values.sorted { lhs, rhs in
            if lhs.createdAt == rhs.createdAt {
                return lhs.id.uuidString < rhs.id.uuidString
            }
            return lhs.createdAt > rhs.createdAt
        }
    }

    // Hashable
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
    static func == (lhs: DayStats, rhs: DayStats) -> Bool { lhs.id == rhs.id }
}

struct WeekStats: Identifiable, Hashable {
    let weekNumber: Int
    let startDate: Date
    let endDate: Date
    let totalCalories: Int
    let totalProtein: Double
    let totalCarbs: Double
    let totalFat: Double
    let totalFiber: Double
    let daysWithData: Int
    let totalMeals: Int

    var id: String {
        "\(DatabaseDateCoding.string(from: startDate))-\(DatabaseDateCoding.string(from: endDate))"
    }

    var avgCalories: Int {
        daysWithData > 0 ? totalCalories / daysWithData : 0
    }

    var avgProtein: Double {
        daysWithData > 0 ? totalProtein / Double(daysWithData) : 0
    }

    var avgCarbs: Double {
        daysWithData > 0 ? totalCarbs / Double(daysWithData) : 0
    }

    var avgFat: Double {
        daysWithData > 0 ? totalFat / Double(daysWithData) : 0
    }

    var avgFiber: Double {
        daysWithData > 0 ? totalFiber / Double(daysWithData) : 0
    }

    var dateRange: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return "\(formatter.string(from: startDate)) - \(formatter.string(from: endDate))"
    }

    var isCurrentWeek: Bool {
        let calendar = Calendar.current
        return calendar.isDate(endDate, inSameDayAs: Date()) ||
               (startDate <= Date() && endDate >= Date())
    }

    // Hashable
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
    static func == (lhs: WeekStats, rhs: WeekStats) -> Bool { lhs.id == rhs.id }
}

struct StatsView: View {
    let mealEditor: any AIMealEditing
    let onLogMealForDate: (Date) -> Void

    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedTab: StatsPeriod = .week
    @State private var persistedStatsMeals: [Meal] = []

    private let accentColor = HomeDashboardStyle.Palette.mint

    private enum StatsPeriod: Int, CaseIterable {
        case week = 0
        case month = 1

        var title: String {
            switch self {
            case .week: return "This Week"
            case .month: return "This Month"
            }
        }
    }

    var body: some View {
        Group {
            switch selectedTab {
            case .week:
                weekView
            case .month:
                monthView
            }
        }
        .animation(.easeInOut(duration: 0.2), value: selectedTab)
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: DayStats.self) { dayStats in
            DayDetailView(dayStats: dayStats, mealEditor: mealEditor, onLogMealForDate: onLogMealForDate)
        }
        .navigationDestination(for: WeekStats.self) { weekStats in
            WeekDetailView(weekStats: weekStats, mealEditor: mealEditor, onLogMealForDate: onLogMealForDate)
        }
        .onAppear {
            trackStatsViewed()
            Task {
                await refreshStatsMeals(for: selectedTab)
            }
        }
        .onChange(of: selectedTab) { oldValue, newValue in
            trackPeriodChanged(from: oldValue, to: newValue)
            Task {
                await refreshStatsMeals(for: newValue)
            }
        }
    }

    // MARK: - Week View

    private var weekView: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 24) {
                headerSection(title: "This Week", subtitle: weekRangeText, showRightArrow: true)
                weeklyChartCard
                weightGraphSection(period: .week)
                dailyBreakdownSection(stats: weeklyStats)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 120)
        }
        .scrollContentBackground(.hidden)
        .homeDashboardScreenBackground()
        .refreshable {
            await refreshStatsMeals(for: .week)
        }
    }

    // MARK: - Month View

    private var monthView: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 24) {
                headerSection(title: "This Month", subtitle: monthRangeText, showLeftArrow: true)
                monthlyChartCard
                weightGraphSection(period: .month)
                weeklyBreakdownSection
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 120)
        }
        .scrollContentBackground(.hidden)
        .homeDashboardScreenBackground()
        .refreshable {
            await refreshStatsMeals(for: .month)
        }
    }

    // MARK: - Header

    private func headerSection(title: String, subtitle: String, showLeftArrow: Bool = false, showRightArrow: Bool = false) -> some View {
        HStack {
            if showLeftArrow {
                Button {
                    withAnimation {
                        selectedTab = .week
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(HomeDashboardStyle.Palette.chrome(for: colorScheme)))
                        .overlay(Circle().stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1))
                }
                .buttonStyle(HomeDashboardPressButtonStyle())
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 36, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)

                Text(subtitle)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))
            }

            Spacer()

            if showRightArrow {
                Button {
                    withAnimation {
                        selectedTab = .month
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(HomeDashboardStyle.Palette.chrome(for: colorScheme)))
                        .overlay(Circle().stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1))
                }
                .buttonStyle(HomeDashboardPressButtonStyle())
            }
        }
    }

    private var weekRangeText: String {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        // Find Sunday of current week (weekday 1 = Sunday)
        let weekday = calendar.component(.weekday, from: today)
        let daysFromSunday = weekday - 1
        guard let sunday = calendar.date(byAdding: .day, value: -daysFromSunday, to: today),
              let saturday = calendar.date(byAdding: .day, value: 6, to: sunday) else {
            return ""
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return "\(formatter.string(from: sunday)) - \(formatter.string(from: saturday))"
    }

    private var monthRangeText: String {
        let calendar = Calendar.current
        let today = Date()
        guard let monthStart = calendar.date(byAdding: .day, value: -29, to: today) else {
            return ""
        }

        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return "\(formatter.string(from: monthStart)) - \(formatter.string(from: today))"
    }

    // MARK: - Weekly Chart

    private var weeklyChartCard: some View {
        VStack(spacing: 20) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Weekly Calories")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(weeklyStats.map(\.totals.calories).reduce(0, +))")
                            .font(.system(size: 34, weight: .black, design: .rounded))
                            .foregroundStyle(.primary)

                        Text("kcal")
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text("Daily Avg")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.tertiary)

                    let daysWithData = weeklyStats.filter { $0.totals.calories > 0 }.count
                    let avg = daysWithData > 0 ? weeklyStats.map(\.totals.calories).reduce(0, +) / daysWithData : 0
                    Text("\(avg) kcal")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }

            // Bar Chart
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(weeklyStats) { day in
                    let isToday = Calendar.current.isDateInToday(day.date)

                    VStack(spacing: 8) {
                        // Bar
                        calorieChartBar(
                            calories: day.totals.calories,
                            goal: nutritionStore.goals.calories,
                            height: barHeight(for: day.totals.calories, in: weeklyStats),
                            baseColor: barColor(isToday: isToday)
                        )
                            .frame(maxWidth: .infinity)

                        // Day label with dot indicator for today
                        VStack(spacing: 4) {
                            Text(dayLetter(for: day.date))
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(
                                    isToday ? .primary : .tertiary
                                )

                            Text(dayNumber(for: day.date))
                                .font(.system(size: 10, weight: .heavy, design: .rounded))
                                .foregroundStyle(isToday ? .secondary : .tertiary)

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

    private func barHeight(for calories: Int, in stats: [DayStats]) -> CGFloat {
        let maxCalories = max(stats.map(\.totals.calories).max() ?? 1, nutritionStore.goals.calories)
        guard maxCalories > 0 else { return 10 }
        let ratio = CGFloat(calories) / CGFloat(maxCalories)
        return max(ratio * 100, calories > 0 ? 10 : 4)
    }

    // MARK: - Weight Graph

    private func weightGraphSection(period: WeightGraphView.WeightGraphPeriod) -> some View {
        WeightGraphView(
            weightEntries: nutritionStore.weightEntries,
            goalWeight: nutritionStore.goalWeightLbs,
            period: period
        )
    }

    // MARK: - Monthly Chart

    private var monthlyChartCard: some View {
        let weeklySummaries = monthlyWeekSummaries

        return VStack(spacing: 20) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Monthly Calories")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(monthlyStats.map(\.totals.calories).reduce(0, +))")
                            .font(.system(size: 34, weight: .black, design: .rounded))
                            .foregroundStyle(.primary)

                        Text("kcal")
                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text("Daily Avg")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.tertiary)

                    let daysWithData = monthlyStats.filter { $0.totals.calories > 0 }.count
                    let avg = daysWithData > 0 ? monthlyStats.map(\.totals.calories).reduce(0, +) / daysWithData : 0
                    Text("\(avg) kcal")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }

            // Bar Chart - Weekly summaries
            HStack(alignment: .bottom, spacing: 12) {
                ForEach(Array(weeklySummaries.enumerated()), id: \.offset) { index, weekData in
                    let isCurrentWeek = index == weeklySummaries.count - 1
                    let weeklyGoal = nutritionStore.goals.calories * max(weekData.days, 1)

                    VStack(spacing: 8) {
                        calorieChartBar(
                            calories: weekData.calories,
                            goal: weeklyGoal,
                            height: monthBarHeight(for: weekData.calories, in: weeklySummaries),
                            baseColor: monthBarColor(isCurrentWeek: isCurrentWeek)
                        )
                            .frame(maxWidth: .infinity)

                        Text("W\(index + 1)")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(isCurrentWeek ? .primary : .tertiary)
                    }
                }
            }
            .frame(height: 140)
            .padding(.top, 8)
        }
        .padding(20)
        .background(cardBackground)
    }

    private func monthBarColor(isCurrentWeek: Bool) -> Color {
        if isCurrentWeek {
            return accentColor
        } else {
            return HomeDashboardStyle.Palette.orange.opacity(0.64)
        }
    }

    private func monthBarHeight(for calories: Int, in weeks: [(calories: Int, days: Int)]) -> CGFloat {
        let maxGoal = weeks
            .map { nutritionStore.goals.calories * max($0.days, 1) }
            .max() ?? nutritionStore.goals.calories * 7
        let maxCalories = max(weeks.map(\.calories).max() ?? 1, maxGoal)
        guard maxCalories > 0 else { return 10 }
        let ratio = CGFloat(calories) / CGFloat(maxCalories)
        return max(ratio * 100, calories > 0 ? 10 : 4)
    }

    private var monthlyWeekSummaries: [(calories: Int, days: Int)] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        // Get 4 weeks of data
        var weeks: [(calories: Int, days: Int)] = []
        for weekIndex in (0..<4).reversed() {
            let weekEnd = calendar.date(byAdding: .day, value: -(weekIndex * 7), to: today)!
            let weekStart = calendar.date(byAdding: .day, value: -6, to: weekEnd)!

            let weekCalories = monthlyStats.filter { day in
                day.date >= weekStart && day.date <= weekEnd
            }.map(\.totals.calories).reduce(0, +)

            weeks.append((calories: weekCalories, days: 7))
        }
        return weeks
    }

    // MARK: - Weekly Breakdown (for Month view)

    private var weeklyBreakdownSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Weekly Breakdown")
                .font(.system(size: 22, weight: .black, design: .rounded))
                .foregroundStyle(.white)

            VStack(spacing: 12) {
                ForEach(weeklyBreakdownStats.reversed()) { week in
                    NavigationLink(value: week) {
                        weekCard(week)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func weekCard(_ week: WeekStats) -> some View {
        let isCaloriesOver = week.avgCalories > nutritionStore.goals.calories
        let caloriesOverAmount = week.avgCalories - nutritionStore.goals.calories

        return VStack(spacing: 14) {
            // Header row
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(week.isCurrentWeek ? "This Week" : "Week \(week.weekNumber)")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)

                    Text(week.dateRange)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    HStack(spacing: 4) {
                        Text("\(week.avgCalories)")
                            .font(.system(size: 20, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                    }

                    if isCaloriesOver {
                        Text("+\(caloriesOverAmount) avg/day")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(overColor)
                    } else {
                        Text("avg kcal/day")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            // Progress bar
            horizontalCalorieProgressBar(
                current: week.avgCalories,
                goal: nutritionStore.goals.calories,
                baseColor: weekProgressColor(for: week)
            )

            // Macros row - showing averages
            HStack(spacing: 0) {
                weekMacroItem(
                    name: "Protein",
                    value: Int(week.avgProtein.rounded()),
                    goal: Int(nutritionStore.goals.proteinGrams.rounded()),
                    color: HomeDashboardStyle.Palette.protein
                )

                Spacer()

                weekMacroItem(
                    name: "Carbs",
                    value: Int(week.avgCarbs.rounded()),
                    goal: Int(nutritionStore.goals.carbGrams.rounded()),
                    color: HomeDashboardStyle.Palette.carbs
                )

                Spacer()

                weekMacroItem(
                    name: "Fat",
                    value: Int(week.avgFat.rounded()),
                    goal: Int(nutritionStore.goals.fatGrams.rounded()),
                    color: HomeDashboardStyle.Palette.fat
                )

                Spacer()

                weekMacroItem(
                    name: "Fiber",
                    value: Int(week.avgFiber.rounded()),
                    goal: Int(nutritionStore.goals.fiberGrams.rounded()),
                    color: HomeDashboardStyle.Palette.fiber
                )

                Spacer()

                HStack(spacing: 4) {
                    Image(systemName: "fork.knife")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.tertiary)

                    Text("\(week.totalMeals)")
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

    private func weekMacroItem(name: String, value: Int, goal: Int, color: Color) -> some View {
        let isOver = value > goal
        let overAmount = value - goal

        return HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)

            Text("\(value)")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)

            if isOver {
                Text("+\(overAmount)")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(overColor)
            } else {
                Text("avg")
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func weekProgressColor(for week: WeekStats) -> Color {
        let progress = Double(week.avgCalories) / Double(nutritionStore.goals.calories)
        if progress >= 1.0 {
            return accentColor
        } else if progress >= 0.7 {
            return HomeDashboardStyle.Palette.orange
        } else {
            return accentColor.opacity(0.6)
        }
    }

    private var weeklyBreakdownStats: [WeekStats] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        // Find Sunday of current week (weekday 1 = Sunday)
        let weekday = calendar.component(.weekday, from: today)
        let daysFromSunday = weekday - 1
        let currentSunday = calendar.date(byAdding: .day, value: -daysFromSunday, to: today)!

        return (0..<4).map { weekIndex in
            let weekSunday = calendar.date(byAdding: .weekOfYear, value: -weekIndex, to: currentSunday)!
            let weekSaturday = calendar.date(byAdding: .day, value: 6, to: weekSunday)!

            let weekDays = monthlyStats.filter { day in
                day.date >= weekSunday && day.date <= weekSaturday
            }

            let daysWithData = weekDays.filter { $0.totals.calories > 0 }.count
            let totalCalories = weekDays.map(\.totals.calories).reduce(0, +)
            let totalProtein = weekDays.map(\.totals.proteinGrams).reduce(0, +)
            let totalCarbs = weekDays.map(\.totals.carbGrams).reduce(0, +)
            let totalFat = weekDays.map(\.totals.fatGrams).reduce(0, +)
            let totalFiber = weekDays.map(\.totals.fiberGrams).reduce(0, +)
            let totalMeals = weekDays.map(\.mealCount).reduce(0, +)

            return WeekStats(
                weekNumber: 4 - weekIndex,
                startDate: weekSunday,
                endDate: weekSaturday,
                totalCalories: totalCalories,
                totalProtein: totalProtein,
                totalCarbs: totalCarbs,
                totalFat: totalFat,
                totalFiber: totalFiber,
                daysWithData: daysWithData,
                totalMeals: totalMeals
            )
        }
    }

    private func barColor(isToday: Bool) -> Color {
        if isToday {
            return HomeDashboardStyle.Palette.blue
        } else {
            return HomeDashboardStyle.Palette.blue.opacity(0.68)
        }
    }

    private func dayLetter(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEEE" // Single letter day name
        return formatter.string(from: date)
    }

    private func dayNumber(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d"
        return formatter.string(from: date)
    }

    // MARK: - Daily Breakdown

    private func dailyBreakdownSection(stats: [DayStats]) -> some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let visibleStats = stats
            .filter { calendar.startOfDay(for: $0.date) <= today }
            .sorted { $0.date > $1.date }
        let todayStats = visibleStats.first { calendar.isDateInToday($0.date) }
        let earlierStats = visibleStats.filter { !calendar.isDateInToday($0.date) }

        return VStack(alignment: .leading, spacing: 16) {
            Text("Daily Breakdown")
                .font(.system(size: 22, weight: .black, design: .rounded))
                .foregroundStyle(.white)

            if let todayStats {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Today")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))

                    NavigationLink(value: todayStats) {
                        dayCard(todayStats)
                    }
                    .buttonStyle(.plain)
                }
            }

            if !earlierStats.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Earlier This Week")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))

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
                    ForEach(visibleStats) { day in
                        NavigationLink(value: day) {
                            dayCard(day)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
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
                        Text(day.longDate)
                            .font(.system(size: 16, weight: .semibold, design: .rounded))
                            .foregroundStyle(.primary)

                        Text(day.mealCount == 1 ? "1 meal logged" : "\(day.mealCount) meals logged")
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
                            .foregroundStyle(.primary)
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
            horizontalCalorieProgressBar(
                current: day.totals.calories,
                goal: nutritionStore.goals.calories,
                baseColor: progressColor(for: day)
            )

            // Macros row
            HStack(spacing: 0) {
                macroItem(
                    name: "Protein",
                    value: Int(day.totals.proteinGrams.rounded()),
                    goal: Int(nutritionStore.goals.proteinGrams.rounded()),
                    color: HomeDashboardStyle.Palette.protein
                )

                Spacer()

                macroItem(
                    name: "Carbs",
                    value: Int(day.totals.carbGrams.rounded()),
                    goal: Int(nutritionStore.goals.carbGrams.rounded()),
                    color: HomeDashboardStyle.Palette.carbs
                )

                Spacer()

                macroItem(
                    name: "Fat",
                    value: Int(day.totals.fatGrams.rounded()),
                    goal: Int(nutritionStore.goals.fatGrams.rounded()),
                    color: HomeDashboardStyle.Palette.fat
                )

                Spacer()

                macroItem(
                    name: "Fiber",
                    value: Int(day.totals.fiberGrams.rounded()),
                    goal: Int(nutritionStore.goals.fiberGrams.rounded()),
                    color: HomeDashboardStyle.Palette.fiber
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

    private let overColor = HomeDashboardStyle.Palette.excess

    private func macroItem(name: String, value: Int, goal: Int, color: Color) -> some View {
        let isOver = value > goal
        let overAmount = value - goal

        return HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)

            Text("\(value)")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)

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
        if progress >= 1.0 {
            return accentColor
        } else if progress >= 0.7 {
            return HomeDashboardStyle.Palette.orange
        } else {
            return accentColor.opacity(0.6)
        }
    }

    private func calorieChartBar(
        calories: Int,
        goal: Int,
        height: CGFloat,
        baseColor: Color
    ) -> some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(baseColor)
                .frame(height: height)

            let excessHeight = calorieExcessSegmentHeight(current: calories, goal: goal, totalHeight: height)
            if excessHeight > 0 {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(HomeDashboardStyle.Palette.excess)
                    .frame(height: excessHeight)
                    .shadow(color: HomeDashboardStyle.Palette.excess.opacity(0.28), radius: 5, x: 0, y: 2)
            }
        }
        .frame(height: height)
    }

    private func horizontalCalorieProgressBar(current: Int, goal: Int, baseColor: Color) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(HomeDashboardStyle.Palette.chartTrack(for: colorScheme))
                    .frame(height: 8)

                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(baseColor)
                    .frame(width: progressWidth(current: current, goal: goal, in: geometry.size.width), height: 8)

                let excessWidth = horizontalExcessCapWidth(current: current, goal: goal, in: geometry.size.width)
                if excessWidth > 0 {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(HomeDashboardStyle.Palette.excess)
                        .frame(width: excessWidth, height: 8)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
        .frame(height: 8)
    }

    private func calorieExcessSegmentHeight(current: Int, goal: Int, totalHeight: CGFloat) -> CGFloat {
        let excess = current - goal
        guard current > 0, goal > 0, excess > 0, totalHeight > 0 else { return 0 }
        return min(max(CGFloat(excess) / CGFloat(current) * totalHeight, 4), totalHeight * 0.35)
    }

    private func progressWidth(current: Int, goal: Int, in totalWidth: CGFloat) -> CGFloat {
        guard goal > 0, totalWidth > 0 else { return 0 }
        let progress = min(Double(current) / Double(goal), 1.0)
        return totalWidth * CGFloat(max(progress, 0))
    }

    private func horizontalExcessCapWidth(current: Int, goal: Int, in totalWidth: CGFloat) -> CGFloat {
        let excess = current - goal
        guard goal > 0, excess > 0, totalWidth > 0 else { return 0 }
        return min(max(CGFloat(excess) / CGFloat(goal) * totalWidth, 10), totalWidth * 0.22)
    }

    // MARK: - Data

    private var weeklyStats: [DayStats] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        // Find Sunday of current week (weekday 1 = Sunday)
        let weekday = calendar.component(.weekday, from: today)
        let daysFromSunday = weekday - 1  // Sunday = 0 days back
        let sunday = calendar.date(byAdding: .day, value: -daysFromSunday, to: today)!

        return DayStats.dailySeries(
            from: statsMeals,
            startDate: sunday,
            dayCount: 7,
            calendar: calendar
        )
    }

    private var monthlyStats: [DayStats] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let monthStart = calendar.date(byAdding: .day, value: -29, to: today) ?? today

        return DayStats.dailySeries(
            from: statsMeals,
            startDate: monthStart,
            dayCount: 30,
            calendar: calendar
        )
    }

    private var statsMeals: [Meal] {
        DayStats.mergedMealHistory(
            persistedMeals: persistedStatsMeals,
            localMeals: nutritionStore.meals
        )
    }

    @MainActor
    private func refreshStatsMeals(for period: StatsPeriod) async {
        guard let userId = authManager.currentUserId else {
            persistedStatsMeals = []
            return
        }

        let range = statsDateRange(for: period)

        do {
            let dbMeals = try await DatabaseService.shared.fetchMeals(
                userId: userId,
                startDate: range.start,
                endDate: range.end
            )
            let loadedMeals = dbMeals.map { Meal(from: $0) }

            guard selectedTab == period else {
                return
            }

            persistedStatsMeals = loadedMeals
        } catch {
            print("Failed to refresh stats meals: \(error)")
        }
    }

    private func statsDateRange(for period: StatsPeriod) -> (start: Date, end: Date) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        switch period {
        case .week:
            let weekday = calendar.component(.weekday, from: today)
            let daysFromSunday = weekday - 1
            let start = calendar.date(byAdding: .day, value: -daysFromSunday, to: today) ?? today
            let end = calendar.date(byAdding: .day, value: 6, to: start) ?? today
            return (start, end)
        case .month:
            let start = calendar.date(byAdding: .day, value: -29, to: today) ?? today
            return (start, today)
        }
    }

    // MARK: - Helpers

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.card, style: .continuous)
            .fill(HomeDashboardStyle.Palette.raisedPanel(for: colorScheme))
            .shadow(color: HomeDashboardStyle.Shadow.panel(for: colorScheme), radius: 18, x: 0, y: 10)
            .overlay(
                RoundedRectangle(cornerRadius: HomeDashboardStyle.Radius.card, style: .continuous)
                    .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
            )
    }

    // MARK: - Analytics Helpers

    private func trackStatsViewed() {
        let period = selectedTab == .week ? "week" : "month"
        PostHogSDK.shared.capture("stats_viewed", properties: ["period": period])
    }

    private func trackPeriodChanged(from oldValue: StatsPeriod, to newValue: StatsPeriod) {
        let fromPeriod = oldValue == .week ? "week" : "month"
        let toPeriod = newValue == .week ? "week" : "month"
        PostHogSDK.shared.capture("stats_period_changed", properties: [
            "from_period": fromPeriod,
            "to_period": toPeriod
        ])
    }
}

// MARK: - Preview

struct StatsView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack {
            StatsView(mealEditor: SupabaseMealService(), onLogMealForDate: { _ in })
        }
        .environmentObject(previewStore)
        .environmentObject(AuthManager.shared)
    }

    static var previewStore: NutritionStore {
        let calendar = Calendar.current
        let today = Date()

        var meals: [Meal] = []

        // Add sample meals for the past week
        for daysAgo in 0..<7 {
            let date = calendar.date(byAdding: .day, value: -daysAgo, to: today)!
            let mealCount = Int.random(in: 1...4)

            for _ in 0..<mealCount {
                meals.append(Meal(
                    title: "Sample Meal",
                    summary: "A meal",
                    totals: NutritionTotals(
                        calories: Int.random(in: 200...600),
                        proteinGrams: Double.random(in: 10...40),
                        carbGrams: Double.random(in: 20...60),
                        fatGrams: Double.random(in: 5...25),
                        fiberGrams: Double.random(in: 2...12)
                    ),
                    detectedItems: ["Item"],
                    createdAt: date
                ))
            }
        }

        return NutritionStore(
            totals: .zero,
            meals: meals,
            goals: .default
        )
    }
}
