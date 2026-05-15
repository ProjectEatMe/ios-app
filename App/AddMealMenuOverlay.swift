import SwiftUI

enum AddMealMenuLayout {
    static let buttonSize: CGFloat = 52
    static let buttonGap: CGFloat = 10
    static let centerSpacing: CGFloat = buttonSize + buttonGap
    static let tabBarContentHeight: CGFloat = 49
    static let trailingInset: CGFloat = 25
    static let tabBarIconAlignmentOffset: CGFloat = 16

    static func bottomPadding(for bottomInset: CGFloat) -> CGFloat {
        max(bottomInset + ((tabBarContentHeight - buttonSize) / 2) - tabBarIconAlignmentOffset, 0)
    }
}

private struct AddMealAction: Identifiable {
    let id: String
    let label: String
    let icon: String
    let color: Color
    let action: () -> Void
}

struct AddMealMenuOverlay: View {
    @Binding var isExpanded: Bool
    let bottomInset: CGFloat
    let showsWeightAction: Bool
    let onCameraTapped: () -> Void
    let onMicrophoneTapped: () -> Void
    let onNoteTapped: () -> Void
    let onManualTapped: () -> Void
    let onScaleTapped: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private let itemSpacing = AddMealMenuLayout.centerSpacing
    private let itemSize = AddMealMenuLayout.buttonSize

    private var actions: [AddMealAction] {
        var actions = [
            AddMealAction(id: "camera", label: "Photo", icon: "camera.fill", color: HomeDashboardStyle.Palette.blue, action: onCameraTapped),
            AddMealAction(id: "note", label: "Describe", icon: "square.and.pencil", color: HomeDashboardStyle.Palette.primary, action: onNoteTapped),
            AddMealAction(id: "voice", label: "Voice", icon: "mic.fill", color: HomeDashboardStyle.Palette.orange, action: onMicrophoneTapped),
            AddMealAction(id: "manual", label: "Manual", icon: "list.bullet.rectangle.portrait.fill", color: HomeDashboardStyle.Palette.mint, action: onManualTapped)
        ]

        if showsWeightAction {
            actions.append(AddMealAction(id: "weight", label: "Weight", icon: "scalemass.fill", color: HomeDashboardStyle.Palette.excess, action: onScaleTapped))
        }

        return actions
    }

    init(
        isExpanded: Binding<Bool>,
        bottomInset: CGFloat,
        showsWeightAction: Bool = true,
        onCameraTapped: @escaping () -> Void,
        onMicrophoneTapped: @escaping () -> Void,
        onNoteTapped: @escaping () -> Void,
        onManualTapped: @escaping () -> Void,
        onScaleTapped: @escaping () -> Void
    ) {
        self._isExpanded = isExpanded
        self.bottomInset = bottomInset
        self.showsWeightAction = showsWeightAction
        self.onCameraTapped = onCameraTapped
        self.onMicrophoneTapped = onMicrophoneTapped
        self.onNoteTapped = onNoteTapped
        self.onManualTapped = onManualTapped
        self.onScaleTapped = onScaleTapped
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.black.opacity(isExpanded ? (colorScheme == .dark ? 0.08 : 0.04) : 0)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .allowsHitTesting(isExpanded)
                .onTapGesture {
                    collapseMenu()
                }

            ZStack(alignment: .bottomTrailing) {
                ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                    menuItemButton(action)
                    .offset(y: verticalOffset(for: index))
                    .scaleEffect(isExpanded ? 1 : 0.82, anchor: .bottom)
                    .opacity(isExpanded ? 1 : 0)
                    .blur(radius: isExpanded ? 0 : 2)
                    .allowsHitTesting(isExpanded)
                    .zIndex(Double(actions.count - index))
                    .animation(
                        menuAnimation.delay(isExpanded ? Double(index) * 0.026 : 0),
                        value: isExpanded
                    )
                }
            }
            .frame(width: itemSize, height: itemSize, alignment: .bottomTrailing)
            .padding(.trailing, AddMealMenuLayout.trailingInset)
            .padding(.bottom, AddMealMenuLayout.bottomPadding(for: bottomInset))
        }
        .animation(.easeOut(duration: 0.16), value: isExpanded)
    }

    private func verticalOffset(for index: Int) -> CGFloat {
        if isExpanded {
            return -itemSpacing * CGFloat(index + 1)
        }
        return 0
    }

    private var menuAnimation: Animation {
        .spring(response: 0.30, dampingFraction: 0.88, blendDuration: 0.05)
    }

    private func menuItemButton(_ action: AddMealAction) -> some View {
        Button {
            collapseMenu()
            action.action()
        } label: {
            ZStack {
                Circle()
                    .fill(action.color)
                    .overlay {
                        Circle()
                            .stroke(.white.opacity(colorScheme == .dark ? 0.28 : 0.36), lineWidth: 1)
                    }
                    .shadow(color: action.color.opacity(colorScheme == .dark ? 0.30 : 0.34), radius: 12, x: 0, y: 6)
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.12 : 0.06), radius: 8, x: 0, y: 4)

                Image(systemName: action.icon)
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.white)
            }
            .frame(width: itemSize, height: itemSize)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(action.label)
    }

    private func collapseMenu() {
        isExpanded = false
    }
}
