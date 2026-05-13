import SwiftUI

enum HomeDashboardStyle {
    enum Palette {
        static let primary = Color(red: 0.46, green: 0.90, blue: 0.20)
        static let primaryDeep = Color(red: 0.28, green: 0.68, blue: 0.18)
        static let blue = Color(red: 0.08, green: 0.36, blue: 0.92)
        static let orange = Color(red: 0.96, green: 0.58, blue: 0.18)
        static let red = Color(red: 0.90, green: 0.22, blue: 0.18)
        static let berry = Color(red: 0.80, green: 0.24, blue: 0.42)
        static let mint = Color(red: 0.15, green: 0.72, blue: 0.58)
        static let graphite = Color(red: 0.07, green: 0.08, blue: 0.07)

        static func screenBackground(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 0.055, green: 0.06, blue: 0.055)
                : Color(red: 0.97, green: 0.955, blue: 0.925)
        }

        static func panel(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 0.115, green: 0.12, blue: 0.11)
                : Color(red: 1.0, green: 0.995, blue: 0.975)
        }

        static func raisedPanel(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 0.14, green: 0.15, blue: 0.135)
                : Color.white
        }

        static func recessed(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.white.opacity(0.07)
                : Color(red: 0.93, green: 0.91, blue: 0.86)
        }

        static func softBorder(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.white.opacity(0.09)
                : Color.black.opacity(0.06)
        }
    }

    enum Radius {
        static let panel: CGFloat = 26
        static let card: CGFloat = 22
        static let control: CGFloat = 16
        static let thumbnail: CGFloat = 14
    }

    enum Shadow {
        static func panel(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark ? .clear : .black.opacity(0.07)
        }
    }
}

struct HomeDashboardPanelModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    var cornerRadius: CGFloat = HomeDashboardStyle.Radius.panel
    var fill: Color?

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill ?? HomeDashboardStyle.Palette.panel(for: colorScheme))
                    .shadow(
                        color: HomeDashboardStyle.Shadow.panel(for: colorScheme),
                        radius: 18,
                        x: 0,
                        y: 10
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(HomeDashboardStyle.Palette.softBorder(for: colorScheme), lineWidth: 1)
            )
    }
}

extension View {
    func homeDashboardPanel(
        cornerRadius: CGFloat = HomeDashboardStyle.Radius.panel,
        fill: Color? = nil
    ) -> some View {
        modifier(HomeDashboardPanelModifier(cornerRadius: cornerRadius, fill: fill))
    }
}

struct HomeDashboardIconBadge: View {
    let systemName: String
    let color: Color
    var size: CGFloat = 44
    var symbolSize: CGFloat = 17

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.16))

            Image(systemName: systemName)
                .font(.system(size: symbolSize, weight: .heavy))
                .foregroundStyle(color)
        }
        .frame(width: size, height: size)
    }
}

struct HomeDashboardStatusPill: View {
    let text: String
    let systemImage: String
    let color: Color

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .heavy))

            Text(text)
                .font(.system(size: 13, weight: .heavy, design: .rounded))
        }
        .foregroundStyle(color)
        .lineLimit(1)
        .minimumScaleFactor(0.82)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(color.opacity(0.13))
        )
    }
}
