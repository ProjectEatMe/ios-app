import SwiftUI

struct WeightGraphView: View {
    let weightEntries: [WeightEntry]
    let goalWeight: Int
    let period: WeightGraphPeriod

    enum WeightGraphPeriod {
        case week
        case month
    }

    private let accentColor = Color(red: 0.55, green: 0.35, blue: 0.85)

    var body: some View {
        if weightEntries.isEmpty {
            emptyState
        } else {
            chartCard
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "scalemass")
                .font(.system(size: 32, weight: .medium))
                .foregroundStyle(.tertiary)

            Text("No weight data yet")
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)

            Text("Log your weight to see your progress")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .background(cardBackground)
    }

    // MARK: - Chart Card

    private var chartCard: some View {
        VStack(spacing: 20) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Weight")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(.secondary)

                    if let latestWeight = sortedEntries.last?.weight {
                        Text("\(latestWeight)")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                        + Text(" lbs")
                            .font(.system(size: 16, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if goalWeight > 0, let latestWeight = sortedEntries.last?.weight {
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("Goal")
                            .font(.system(size: 13, weight: .medium, design: .rounded))
                            .foregroundStyle(.tertiary)

                        let diff = latestWeight - goalWeight
                        HStack(spacing: 4) {
                            Image(systemName: diff == 0 ? "checkmark.circle.fill" : (diff > 0 ? "arrow.down" : "arrow.up"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(diff == 0 ? accentColor : .secondary)

                            Text(diff == 0 ? "At goal" : "\(abs(diff)) lbs")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            // Bar Chart
            barChart
        }
        .padding(20)
        .background(cardBackground)
    }

    // MARK: - Bar Chart

    private var barChart: some View {
        HStack(alignment: .bottom, spacing: period == .week ? 8 : 4) {
            ForEach(dailyData, id: \.date) { day in
                let isToday = Calendar.current.isDateInToday(day.date)
                let hasData = day.weight != nil

                VStack(spacing: 8) {
                    // Bar
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(barColor(hasData: hasData, isToday: isToday))
                        .frame(height: barHeight(for: day.weight))
                        .frame(maxWidth: .infinity)

                    // Day label
                    if period == .week {
                        VStack(spacing: 4) {
                            Text(dayLetter(for: day.date))
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(isToday ? .primary : .tertiary)

                            Circle()
                                .fill(isToday ? accentColor : .clear)
                                .frame(width: 4, height: 4)
                        }
                    }
                }
            }
        }
        .frame(height: period == .week ? 140 : 100)
        .padding(.top, 8)
    }

    // MARK: - Data Processing

    private struct DayData: Identifiable {
        let date: Date
        let weight: Int?
        var id: Date { date }
    }

    private struct DataPoint {
        let date: Date
        let weight: Int
    }

    private var sortedEntries: [DataPoint] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        let daysBack = period == .week ? 7 : 30
        guard let startDate = calendar.date(byAdding: .day, value: -(daysBack - 1), to: today) else {
            return []
        }

        return weightEntries
            .filter { $0.date >= startDate && $0.date <= today }
            .sorted { $0.date < $1.date }
            .map { DataPoint(date: $0.date, weight: $0.weightLbs) }
    }

    private var dailyData: [DayData] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let daysBack = period == .week ? 7 : 30

        // Create a dictionary of weights by day
        var weightByDay: [Date: Int] = [:]
        for entry in weightEntries {
            let day = calendar.startOfDay(for: entry.date)
            weightByDay[day] = entry.weightLbs
        }

        // Generate array for each day
        return (0..<daysBack).reversed().map { daysAgo in
            let date = calendar.date(byAdding: .day, value: -daysAgo, to: today)!
            let dayStart = calendar.startOfDay(for: date)
            return DayData(date: dayStart, weight: weightByDay[dayStart])
        }
    }

    private var weightRange: (min: Int, max: Int) {
        var weights = sortedEntries.map(\.weight)
        if goalWeight > 0 {
            weights.append(goalWeight)
        }

        guard !weights.isEmpty else { return (150, 200) }

        let minWeight = weights.min() ?? 150
        let maxWeight = weights.max() ?? 200

        // Add padding to the range (at least 10 lbs range)
        let range = max(maxWeight - minWeight, 10)
        let padding = max(5, range / 4)
        return (minWeight - padding, maxWeight + padding)
    }

    private func barHeight(for weight: Int?) -> CGFloat {
        guard let weight = weight else { return 4 }

        let range = weightRange
        let normalizedRange = CGFloat(max(range.max - range.min, 1))
        let normalizedWeight = CGFloat(weight - range.min)
        let ratio = normalizedWeight / normalizedRange
        return max(ratio * 100, 10)
    }

    private func barColor(hasData: Bool, isToday: Bool) -> Color {
        if !hasData {
            return Color(uiColor: .systemGray5)
        } else if isToday {
            return accentColor
        } else {
            return accentColor.opacity(0.6)
        }
    }

    private func dayLetter(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEEE"
        return formatter.string(from: date)
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color(uiColor: .secondarySystemGroupedBackground))
    }
}
