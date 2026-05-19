import SwiftUI

struct WeightGraphView: View {
    let weightEntries: [WeightEntry]
    let goalWeight: Int
    let period: WeightGraphPeriod

    @Environment(\.colorScheme) private var colorScheme

    enum WeightGraphPeriod {
        case week
        case month
    }

    private let accentColor = HomeDashboardStyle.Palette.mint
    private let lineColor = HomeDashboardStyle.Palette.blue
    private let goalLineColor = Color(red: 0.00, green: 0.72, blue: 1.00)
    private let chartHeight: CGFloat = 136
    private let horizontalInset: CGFloat = 10
    private let verticalInset: CGFloat = 12

    var body: some View {
        if loggedPoints.isEmpty {
            emptyState
        } else {
            chartCard
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "scalemass")
                .font(.system(size: 32, weight: .heavy))
                .foregroundStyle(HomeDashboardStyle.Palette.mint)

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
        VStack(spacing: 14) {
            header
            lineChart
            xAxis
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .background(cardBackground)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Weight Trend")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(.secondary)

                if let latestWeight = latestPoint?.weight {
                    Text("\(latestWeight) lbs")
                        .font(.system(size: 34, weight: .black, design: .rounded))
                        .foregroundStyle(.primary)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 6) {
                if let deltaText {
                    HStack(spacing: 5) {
                        Image(systemName: deltaIcon)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(deltaColor)

                        Text(deltaText)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }

                Text("\(loggedPoints.count) \(loggedPoints.count == 1 ? "log" : "logs")")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var lineChart: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let points = loggedPoints.map { chartPoint(for: $0, in: size) }

            ZStack(alignment: .topLeading) {
                gridLines(in: size)
                goalLine(in: size)

                if points.count > 1 {
                    Path { path in
                        guard let firstPoint = points.first else { return }
                        path.move(to: firstPoint)

                        for point in points.dropFirst() {
                            path.addLine(to: point)
                        }
                    }
                    .stroke(
                        LinearGradient(
                            colors: [lineColor, accentColor],
                            startPoint: .leading,
                            endPoint: .trailing
                        ),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
                    )
                }

                ForEach(loggedPoints) { point in
                    let location = chartPoint(for: point, in: size)
                    let isLatest = point.id == latestPoint?.id

                    Circle()
                        .fill(isLatest ? accentColor : lineColor)
                        .frame(width: isLatest ? 12 : 9, height: isLatest ? 12 : 9)
                        .overlay(
                            Circle()
                                .stroke(HomeDashboardStyle.Palette.raisedPanel(for: colorScheme), lineWidth: 3)
                        )
                        .position(location)

                    if isLatest {
                        Text("\(point.weight)")
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(
                                Capsule()
                                    .fill(accentColor)
                            )
                            .position(
                                x: min(max(location.x, 22), size.width - 22),
                                y: max(location.y - 22, 12)
                            )
                    }
                }
            }
        }
        .frame(height: chartHeight)
        .padding(.top, 4)
    }

    @ViewBuilder
    private func goalLine(in size: CGSize) -> some View {
        if goalWeight > 0 {
            let y = yPosition(for: Double(goalWeight), in: size)

            Path { path in
                path.move(to: CGPoint(x: horizontalInset, y: y))
                path.addLine(to: CGPoint(x: max(size.width - horizontalInset, horizontalInset), y: y))
            }
            .stroke(
                HomeDashboardStyle.Palette.primaryText(for: colorScheme).opacity(colorScheme == .dark ? 0.72 : 0.18),
                style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [1, 7])
            )

            Path { path in
                path.move(to: CGPoint(x: horizontalInset, y: y))
                path.addLine(to: CGPoint(x: max(size.width - horizontalInset, horizontalInset), y: y))
            }
            .stroke(
                goalLineColor,
                style: StrokeStyle(lineWidth: 3.5, lineCap: .round, dash: [1, 7])
            )
            .shadow(color: goalLineColor.opacity(0.85), radius: 5, x: 0, y: 0)

            Text("Goal")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(
                    Capsule()
                        .fill(goalLineColor)
                        .overlay(
                            Capsule()
                                .stroke(.white.opacity(0.92), lineWidth: 1)
                        )
                        .shadow(color: goalLineColor.opacity(0.75), radius: 6, x: 0, y: 0)
                )
                .position(
                    x: max(size.width - 30, 30),
                    y: min(max(y - 12, 12), max(size.height - 12, 12))
                )
        }
    }

    private func gridLines(in size: CGSize) -> some View {
        Path { path in
            for index in 0...3 {
                let ratio = CGFloat(index) / 3
                let y = verticalInset + ratio * max(size.height - (verticalInset * 2), 1)
                path.move(to: CGPoint(x: horizontalInset, y: y))
                path.addLine(to: CGPoint(x: max(size.width - horizontalInset, horizontalInset), y: y))
            }
        }
        .stroke(
            HomeDashboardStyle.Palette.chartTrack(for: colorScheme),
            style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [2, 6])
        )
    }

    private var xAxis: some View {
        Group {
            if period == .week {
                HStack(spacing: 0) {
                    ForEach(dailyData) { day in
                        VStack(spacing: 2) {
                            Text(dayLetter(for: day.date))
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(Calendar.current.isDateInToday(day.date) ? .primary : .tertiary)

                            Text(dayNumber(for: day.date))
                                .font(.system(size: 10, weight: .medium, design: .rounded))
                                .foregroundStyle(.tertiary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            } else {
                HStack {
                    ForEach(monthAxisDates, id: \.self) { date in
                        Text(shortDate(for: date))
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(Calendar.current.isDateInToday(date) ? .primary : .tertiary)

                        if date != monthAxisDates.last {
                            Spacer()
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 2)
    }

    // MARK: - Data Processing

    private struct DayData: Identifiable {
        let date: Date
        let weight: Int?
        var id: Date { date }
    }

    private struct DataPoint: Identifiable {
        let date: Date
        let weight: Int

        var id: String {
            DatabaseDateCoding.string(from: date)
        }
    }

    private var dayCount: Int {
        period == .week ? 7 : 30
    }

    private var startDate: Date {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return calendar.date(byAdding: .day, value: -(dayCount - 1), to: today) ?? today
    }

    private var dailyData: [DayData] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        var entryByDay: [Date: WeightEntry] = [:]

        for entry in weightEntries {
            let day = calendar.startOfDay(for: entry.date)
            if let existingEntry = entryByDay[day], existingEntry.date > entry.date {
                continue
            }
            entryByDay[day] = entry
        }

        return (0..<dayCount).reversed().map { daysAgo in
            let date = calendar.date(byAdding: .day, value: -daysAgo, to: today) ?? today
            let dayStart = calendar.startOfDay(for: date)
            return DayData(date: dayStart, weight: entryByDay[dayStart]?.weightLbs)
        }
    }

    private var loggedPoints: [DataPoint] {
        dailyData.compactMap { day in
            guard let weight = day.weight else { return nil }
            return DataPoint(date: day.date, weight: weight)
        }
    }

    private var latestPoint: DataPoint? {
        loggedPoints.last
    }

    private var deltaText: String? {
        guard let first = loggedPoints.first,
              let latest = latestPoint,
              first.id != latest.id else {
            return nil
        }

        let delta = latest.weight - first.weight
        if delta == 0 {
            return "No change"
        }
        return "\(abs(delta)) lbs"
    }

    private var deltaIcon: String {
        guard let first = loggedPoints.first,
              let latest = latestPoint else {
            return "minus"
        }

        if latest.weight == first.weight { return "minus" }
        return latest.weight < first.weight ? "arrow.down" : "arrow.up"
    }

    private var deltaColor: Color {
        guard let first = loggedPoints.first,
              let latest = latestPoint else {
            return .secondary
        }

        if latest.weight == first.weight { return .secondary }
        return latest.weight < first.weight ? HomeDashboardStyle.Palette.mint : HomeDashboardStyle.Palette.orange
    }

    private var monthAxisDates: [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let offsets = [0, 7, 14, 21, 29]

        return offsets.compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: startDate)
        }
        .filter { $0 <= today }
    }

    private var weightRange: (min: Double, max: Double) {
        var weights = loggedPoints.map { Double($0.weight) }
        if goalWeight > 0 {
            weights.append(Double(goalWeight))
        }

        guard let minWeight = weights.min(), let maxWeight = weights.max() else {
            return (150, 200)
        }

        let spread = max(maxWeight - minWeight, 4)
        let padding = max(spread * 0.25, 2)
        return (minWeight - padding, maxWeight + padding)
    }

    private func chartPoint(for point: DataPoint, in size: CGSize) -> CGPoint {
        CGPoint(
            x: xPosition(for: point.date, in: size),
            y: yPosition(for: Double(point.weight), in: size)
        )
    }

    private func xPosition(for date: Date, in size: CGSize) -> CGFloat {
        let calendar = Calendar.current
        let normalizedDate = calendar.startOfDay(for: date)
        let dayOffset = calendar.dateComponents([.day], from: startDate, to: normalizedDate).day ?? 0
        let ratio = CGFloat(max(min(dayOffset, dayCount - 1), 0)) / CGFloat(max(dayCount - 1, 1))
        return horizontalInset + ratio * max(size.width - (horizontalInset * 2), 1)
    }

    private func yPosition(for weight: Double, in size: CGSize) -> CGFloat {
        let range = weightRange
        let normalizedRange = max(range.max - range.min, 1)
        let ratio = CGFloat((weight - range.min) / normalizedRange)
        return verticalInset + (1 - ratio) * max(size.height - (verticalInset * 2), 1)
    }

    private func dayLetter(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEEE"
        return formatter.string(from: date)
    }

    private func dayNumber(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d"
        return formatter.string(from: date)
    }

    private func shortDate(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }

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
