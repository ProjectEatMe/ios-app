import SwiftUI

enum FloatingActionMenuAction: CaseIterable, Identifiable {
    case camera
    case microphone
    case note

    var id: Self { self }

    var systemImage: String {
        switch self {
        case .camera:
            return "camera.fill"
        case .microphone:
            return "mic.fill"
        case .note:
            return "square.and.pencil"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .camera:
            return "Camera"
        case .microphone:
            return "Microphone"
        case .note:
            return "Note"
        }
    }

    var accentColor: Color {
        switch self {
        case .camera:
            return Color(red: 0.35, green: 0.78, blue: 0.48)
        case .microphone:
            return Color(red: 0.95, green: 0.62, blue: 0.22)
        case .note:
            return Color(red: 0.35, green: 0.55, blue: 0.95)
        }
    }
}

struct FloatingActionMenu: View {
    let bottomInset: CGFloat
    let onActionSelected: (FloatingActionMenuAction) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isExpanded = false

    private let itemSpacing: CGFloat = 64
    private let actions = FloatingActionMenuAction.allCases
    private let accentColor = Color(red: 0.35, green: 0.78, blue: 0.48)

    init(
        bottomInset: CGFloat,
        onActionSelected: @escaping (FloatingActionMenuAction) -> Void = { _ in }
    ) {
        self.bottomInset = bottomInset
        self.onActionSelected = onActionSelected
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            // Always include overlay but control opacity/hit testing
            // This prevents residual hit testing issues after collapse
            Color.black.opacity(isExpanded ? 0.4 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(isExpanded)
                .onTapGesture {
                    toggleMenu()
                }
                .animation(.easeInOut(duration: 0.2), value: isExpanded)

            ZStack(alignment: .bottomTrailing) {
                ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                    menuItemButton(action)
                        .offset(y: verticalOffset(for: index))
                        .scaleEffect(isExpanded ? 1 : 0.6, anchor: .top)
                        .opacity(isExpanded ? 1 : 0)
                        .allowsHitTesting(isExpanded)
                        .zIndex(Double(actions.count - index))
                        .animation(
                            .spring(response: 0.35, dampingFraction: 0.75)
                                .delay(isExpanded ? Double(index) * 0.04 + 0.05 : 0),
                            value: isExpanded
                        )
                }

                mainButton
            }
            .frame(width: 60, height: 60, alignment: .bottomTrailing)
            .padding(.trailing, 20)
            .padding(.bottom, max(bottomInset, 16) + 58)
        }
    }

    private var mainButton: some View {
        Button {
            toggleMenu()
        } label: {
            ZStack {
                Circle()
                    .fill(accentColor)
                    .shadow(color: accentColor.opacity(0.4), radius: 12, x: 0, y: 6)

                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(HomeDashboardStyle.Palette.primaryText(for: colorScheme))
                    .rotationEffect(.degrees(isExpanded ? 45 : 0))
            }
            .frame(width: 60, height: 60)
        }
        .zIndex(10)
        .buttonStyle(.plain)
        .accessibilityLabel(isExpanded ? "Close actions" : "Open actions")
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isExpanded)
    }

    private func menuItemButton(_ action: FloatingActionMenuAction) -> some View {
        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                isExpanded = false
            }
            onActionSelected(action)
        } label: {
            HStack(spacing: 12) {
                Text(action.accessibilityLabel)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(colorScheme == .dark ? .white : Color(uiColor: .label))

                ZStack {
                    Circle()
                        .fill(action.accentColor.opacity(0.15))

                    Image(systemName: action.systemImage)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(action.accentColor)
                }
                .frame(width: 48, height: 48)
            }
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .padding(.leading, -6)
            .background(
                Capsule()
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    .shadow(color: .black.opacity(0.1), radius: 10, x: 0, y: 4)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(action.accessibilityLabel)
    }

    private func toggleMenu() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
            isExpanded.toggle()
        }
    }

    private func verticalOffset(for index: Int) -> CGFloat {
        if isExpanded {
            return -itemSpacing * CGFloat(index + 1)
        }
        return 30  // Items start below/behind the main button
    }
}

struct FloatingActionMenu_Previews: PreviewProvider {
    static var previews: some View {
        ZStack(alignment: .bottomTrailing) {
            Color(uiColor: .systemGroupedBackground)
                .ignoresSafeArea()

            FloatingActionMenu(bottomInset: 34)
        }
    }
}
