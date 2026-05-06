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

            // Line Chart
            lineChart
                .frame(height: 120)

            // X-axis labels
            xAxisLabels
        }
        .padding(20)
        .background(cardBackground)
    }

    // MARK: - Line Chart

    private var lineChart: some View {
        GeometryReader { geometry in
            let points = chartPoints(in: geometry.size)

            ZStack {
                // Goal line (if set)
                if goalWeight > 0 {
                    let goalY = yPosition(for: goalWeight, in: geometry.size.height)
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: goalY))
                        path.addLine(to: CGPoint(x: geometry.size.width, y: goalY))
                    }
                    .stroke(style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                    .foregroundStyle(.secondary.opacity(0.5))
                }

                // Gradient fill under the line
                if points.count >= 2 {
                    Path { path in
                        path.move(to: CGPoint(x: points[0].x, y: geometry.size.height))
                        path.addLine(to: points[0])

                        for i in 1..<points.count {
                            path.addLine(to: points[i])
                        }

                        path.addLine(to: CGPoint(x: points[points.count - 1].x, y: geometry.size.height))
                        path.closeSubpath()
                    }
                    .fill(
                        LinearGradient(
                            colors: [accentColor.opacity(0.3), accentColor.opacity(0.05)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }

                // Line
                if points.count >= 2 {
                    Path { path in
                        path.move(to: points[0])
                        for i in 1..<points.count {
                            path.addLine(to: points[i])
                        }
                    }
                    .stroke(accentColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                }

                // Data points
                ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                    Circle()
                        .fill(accentColor)
                        .frame(width: 8, height: 8)
                        .position(point)
                }
            }
        }
    }

    // MARK: - X-Axis Labels

    private var xAxisLabels: some View {
        HStack {
            ForEach(Array(xLabels.enumerated()), id: \.offset) { index, label in
                if index > 0 {
                    Spacer()
                }
                Text(label)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: - Data Processing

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

    private var xLabels: [String] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let formatter = DateFormatter()

        switch period {
        case .week:
            formatter.dateFormat = "EEE"
            guard let startDate = calendar.date(byAdding: .day, value: -6, to: today) else { return [] }
            return [formatter.string(from: startDate), formatter.string(from: today)]

        case .month:
            formatter.dateFormat = "MMM d"
            guard let startDate = calendar.date(byAdding: .day, value: -29, to: today) else { return [] }
            return [formatter.string(from: startDate), formatter.string(from: today)]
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

    private func chartPoints(in size: CGSize) -> [CGPoint] {
        let entries = sortedEntries
        guard !entries.isEmpty else { return [] }

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let daysBack = period == .week ? 7 : 30
        guard let startDate = calendar.date(byAdding: .day, value: -(daysBack - 1), to: today) else {
            return []
        }

        let totalDays = CGFloat(daysBack - 1)

        return entries.map { entry in
            let dayOffset = CGFloat(calendar.dateComponents([.day], from: startDate, to: entry.date).day ?? 0)
            let x = totalDays > 0 ? (dayOffset / totalDays) * size.width : size.width / 2
            let y = yPosition(for: entry.weight, in: size.height)
            return CGPoint(x: x, y: y)
        }
    }

    private func yPosition(for weight: Int, in height: CGFloat) -> CGFloat {
        let range = weightRange
        let normalizedRange = CGFloat(max(range.max - range.min, 1))
        let normalizedWeight = CGFloat(weight - range.min)
        // Invert Y because SwiftUI's Y increases downward
        return height - (normalizedWeight / normalizedRange) * height
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(Color(uiColor: .secondarySystemGroupedBackground))
    }
}
