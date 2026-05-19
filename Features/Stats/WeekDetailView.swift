import SwiftUI
import UIKit
import PostHog

struct WeekDetailView: View {
    let weekStats: WeekStats
    let mealEditor: any AIMealEditing
    let onLogMealForDate: (Date) -> Void

    @EnvironmentObject private var nutritionStore: NutritionStore
    @EnvironmentObject private var authManager: AuthManager
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss
    @State private var dailyStats: [DayStats] = []
    @State private var persistedWeekMeals: [Meal] = []
    @State private var isLoading = true

    private let accentColor = HomeDashboardStyle.Palette.mint
    private let overColor = HomeDashboardStyle.Palette.excess

    private func topContentPadding(for proxy: GeometryProxy) -> CGFloat {
        max(proxy.safeAreaInsets.top, Self.windowTopSafeArea) + 16
    }

    @MainActor
    private static var windowTopSafeArea: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .safeAreaInsets.top ?? 0
    }

    var body: some View {
        GeometryReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {
                    headerSection
                    weeklyChartCard
                    dailyBreakdownSection
                }
                .padding(.horizontal, 20)
                .padding(.top, topContentPadding(for: proxy))
                .padding(.bottom, 40)
            }
            .id(weekStats.id)
            .ignoresSafeArea(edges: .top)
        }
        .homeDashboardScreenBackground()
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .task {
            await loadDailyStats()
        }
        .onReceive(nutritionStore.$meals) { _ in
            rebuildDailyStats()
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
            DayDetailView(dayStats: dayStats, mealEditor: mealEditor, onLogMealForDate: onLogMealForDate)
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 12) {
            backButton

            Text(weekStats.isCurrentWeek ? "This Week" : "Week \(weekStats.weekNumber)")
                .font(.system(size: 36, weight: .black, design: .rounded))
                .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                .lineLimit(1)
                .minimumScaleFactor(0.72)

            Spacer()

            Text(weekStats.dateRange)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(HomeDashboardStyle.Palette.chrome(for: colorScheme))
                )
                .overlay(
                    Capsule()
                        .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
                )
        }
    }

    private var backButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                .frame(width: 38, height: 38)
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(HomeDashboardPressButtonStyle())
        .accessibilityLabel("Back")
    }

    // MARK: - Weekly Chart Card

    private var weeklyChartCard: some View {
        VStack(spacing: 20) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Weekly Calories")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(dailyStats.map(\.totals.calories).reduce(0, +))")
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

                    let daysWithData = dailyStats.filter { $0.totals.calories > 0 }.count
                    let avg = daysWithData > 0 ? dailyStats.map(\.totals.calories).reduce(0, +) / daysWithData : 0
                    Text("\(avg) kcal")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }

            // Bar Chart
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(dailyStats) { day in
                    let isToday = Calendar.current.isDateInToday(day.date)

                    VStack(spacing: 8) {
                        // Bar
                        calorieChartBar(
                            calories: day.totals.calories,
                            goal: nutritionStore.goals.calories,
                            height: barHeight(for: day.totals.calories, in: dailyStats),
                            baseColor: barColor(isToday: isToday)
                        )
                            .frame(maxWidth: .infinity)

                        // Day label with dot indicator for today
                        VStack(spacing: 4) {
                            Text(dayLabel(for: day.date))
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

    private func dayLabel(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEEE" // Single letter day name
        return formatter.string(from: date)
    }

    private func dayNumber(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d"
        return formatter.string(from: date)
    }

    private func barHeight(for calories: Int, in stats: [DayStats]) -> CGFloat {
        let maxCalories = max(stats.map(\.totals.calories).max() ?? 1, nutritionStore.goals.calories)
        guard maxCalories > 0 else { return 10 }
        let ratio = CGFloat(calories) / CGFloat(maxCalories)
        return max(ratio * 100, calories > 0 ? 10 : 4)
    }

    private func barColor(isToday: Bool) -> Color {
        if isToday {
            return HomeDashboardStyle.Palette.blue
        } else {
            return HomeDashboardStyle.Palette.blue.opacity(0.68)
        }
    }

    // MARK: - Daily Breakdown Section

    private var dailyBreakdownSection: some View {
        let stats = visibleDailyStats
        let todayStats = stats.first { Calendar.current.isDateInToday($0.date) }
        let earlierStats = stats.filter { !Calendar.current.isDateInToday($0.date) }

        return VStack(alignment: .leading, spacing: 16) {
            Text("Daily Breakdown")
                .font(.system(size: 22, weight: .black, design: .rounded))
                .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))

            if isLoading {
                loadingCard
            } else {
                if let todayStats {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Today")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))

                        NavigationLink(value: todayStats) {
                            dayCard(todayStats)
                        }
                        .buttonStyle(.plain)
                    }
                }

                if !earlierStats.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(weekStats.isCurrentWeek ? "Earlier This Week" : "Days")
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(HomeDashboardStyle.Palette.secondaryText(for: colorScheme))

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
            persistedWeekMeals = dbMeals.map { Meal(from: $0) }
            rebuildDailyStats(calendar: calendar)
        } catch {
            persistedWeekMeals = []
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

    private func rebuildDailyStats(calendar: Calendar = .current) {
        let meals = DayStats.mergedMealHistory(
            persistedMeals: persistedWeekMeals,
            localMeals: nutritionStore.meals
        )

        dailyStats = DayStats.dailySeries(
            from: meals,
            startDate: weekStats.startDate,
            dayCount: 7,
            calendar: calendar
        )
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
                    totalFiber: 180,
                    daysWithData: 7,
                    totalMeals: 21
                ),
                mealEditor: SupabaseMealService(),
                onLogMealForDate: { _ in }
            )
        }
        .environmentObject(NutritionStore.preview)
        .environmentObject(AuthManager.shared)
    }
}
