import SwiftUI

enum HomeDashboardStyle {
    enum Palette {
        static let primary = Color(red: 0.15, green: 0.34, blue: 1.00)
        static let primaryDeep = Color(red: 0.07, green: 0.18, blue: 0.86)
        static let blue = Color(red: 0.18, green: 0.66, blue: 1.00)
        static let orange = Color(red: 1.00, green: 0.62, blue: 0.08)
        static let red = Color(red: 1.00, green: 0.22, blue: 0.18)
        static let berry = Color(red: 1.00, green: 0.22, blue: 0.48)
        static let mint = Color(red: 0.00, green: 0.86, blue: 0.48)
        static let graphite = Color(red: 0.07, green: 0.08, blue: 0.07)
        static let protein = Color(red: 1.00, green: 0.22, blue: 0.48)
        static let carbs = Color(red: 0.18, green: 0.66, blue: 1.00)
        static let fat = Color(red: 1.00, green: 0.62, blue: 0.08)
        static let fiber = Color(red: 0.00, green: 0.88, blue: 0.36)
        static let success = Color(red: 0.00, green: 0.86, blue: 0.48)
        static let warning = Color(red: 1.00, green: 0.62, blue: 0.08)
        static let danger = Color(red: 1.00, green: 0.22, blue: 0.18)
        static let excess = Color(red: 1.00, green: 0.42, blue: 0.32)

        static func screenBackground(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color(red: 0.200, green: 0.122, blue: 1.000)
                : Color(red: 0.200, green: 0.122, blue: 1.000)
        }

        static func screenGradient(for colorScheme: ColorScheme) -> LinearGradient {
            if colorScheme == .dark {
                return LinearGradient(
                    colors: [
                        Color(red: 0.200, green: 0.122, blue: 1.000),
                        Color(red: 0.235, green: 0.365, blue: 1.000),
                        Color(red: 0.350, green: 0.690, blue: 1.000)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            return LinearGradient(
                colors: [
                    Color(red: 0.200, green: 0.122, blue: 1.000),
                    Color(red: 0.310, green: 0.560, blue: 1.000),
                    Color(red: 0.660, green: 0.880, blue: 1.000)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }

        static func panel(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.white.opacity(0.16)
                : Color.white.opacity(0.20)
        }

        static func raisedPanel(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.white.opacity(0.18)
                : Color.white.opacity(0.24)
        }

        static func energyPanel(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.white.opacity(0.17)
                : Color.white.opacity(0.22)
        }

        static func tintedPanel(_ color: Color, for colorScheme: ColorScheme) -> Color {
            color.opacity(colorScheme == .dark ? 0.24 : 0.19)
        }

        static func recessed(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.white.opacity(0.18)
                : Color.white.opacity(0.30)
        }

        static func field(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.white.opacity(0.17)
                : Color.white.opacity(0.28)
        }

        static func chrome(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.white.opacity(0.20)
                : Color.white.opacity(0.34)
        }

        static func chartTrack(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.white.opacity(0.18)
                : Color.white.opacity(0.26)
        }

        static func softBorder(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? Color.white.opacity(0.26)
                : Color.white.opacity(0.42)
        }

        static func auraTint(for colorScheme: ColorScheme) -> Color {
            colorScheme == .dark
                ? blue.opacity(0.18)
                : Color.white.opacity(0.20)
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
            colorScheme == .dark ? .black.opacity(0.12) : Palette.primaryDeep.opacity(0.10)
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
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(fill ?? HomeDashboardStyle.Palette.panel(for: colorScheme))
                }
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

struct HomeDashboardScreenBackgroundModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .background(
                HomeDashboardStyle.Palette.screenGradient(for: colorScheme)
                    .ignoresSafeArea()
            )
    }
}

struct HomeDashboardFieldModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    var cornerRadius: CGFloat = HomeDashboardStyle.Radius.control
    var isActive = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(HomeDashboardStyle.Palette.field(for: colorScheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        isActive
                            ? Color.white.opacity(0.72)
                            : HomeDashboardStyle.Palette.softBorder(for: colorScheme),
                        lineWidth: 1
                    )
            )
    }
}

struct HomeDashboardPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.84 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

extension View {
    func homeDashboardScreenBackground() -> some View {
        modifier(HomeDashboardScreenBackgroundModifier())
    }

    func homeDashboardPanel(
        cornerRadius: CGFloat = HomeDashboardStyle.Radius.panel,
        fill: Color? = nil
    ) -> some View {
        modifier(HomeDashboardPanelModifier(cornerRadius: cornerRadius, fill: fill))
    }

    func homeDashboardField(
        cornerRadius: CGFloat = HomeDashboardStyle.Radius.control,
        isActive: Bool = false
    ) -> some View {
        modifier(HomeDashboardFieldModifier(cornerRadius: cornerRadius, isActive: isActive))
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

struct HomeDashboardCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(.white.opacity(0.92))
                .frame(width: 34, height: 34)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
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
