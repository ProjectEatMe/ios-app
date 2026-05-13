import SwiftUI

struct AddMealMenuOverlay: View {
    @Binding var isExpanded: Bool
    let bottomInset: CGFloat
    let onCameraTapped: () -> Void
    let onMicrophoneTapped: () -> Void
    let onNoteTapped: () -> Void
    let onManualTapped: () -> Void
    let onScaleTapped: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private let itemSpacing: CGFloat = 62  // 52pt item height + 10pt gap
    private var actions: [(label: String, icon: String, color: Color, action: () -> Void)] {
        [
            ("Camera", "camera.fill", Color(red: 0.35, green: 0.78, blue: 0.48), onCameraTapped),
            ("Voice", "mic.fill", Color(red: 0.95, green: 0.62, blue: 0.22), onMicrophoneTapped),
            ("Note", "square.and.pencil", Color(red: 0.35, green: 0.55, blue: 0.95), onNoteTapped),
            ("Manual", "number", Color(red: 0.65, green: 0.55, blue: 0.85), onManualTapped),
            ("Weight", "scalemass.fill", Color(red: 0.55, green: 0.35, blue: 0.85), onScaleTapped)
        ]
    }

    init(
        isExpanded: Binding<Bool>,
        bottomInset: CGFloat,
        onCameraTapped: @escaping () -> Void,
        onMicrophoneTapped: @escaping () -> Void,
        onNoteTapped: @escaping () -> Void,
        onManualTapped: @escaping () -> Void,
        onScaleTapped: @escaping () -> Void
    ) {
        self._isExpanded = isExpanded
        self.bottomInset = bottomInset
        self.onCameraTapped = onCameraTapped
        self.onMicrophoneTapped = onMicrophoneTapped
        self.onNoteTapped = onNoteTapped
        self.onManualTapped = onManualTapped
        self.onScaleTapped = onScaleTapped
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            // Tap or drag to dismiss overlay (invisible)
            Color.clear
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .allowsHitTesting(isExpanded)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                                isExpanded = false
                            }
                        }
                )

            // Menu items using offset-based positioning
            ZStack(alignment: .bottomTrailing) {
                ForEach(Array(actions.enumerated()), id: \.offset) { index, action in
                    menuItemButton(
                        label: action.label,
                        icon: action.icon,
                        color: action.color,
                        action: action.action
                    )
                    .offset(y: verticalOffset(for: index))
                    .scaleEffect(isExpanded ? 1 : 0, anchor: .bottom)
                    .opacity(isExpanded ? 1 : 0)
                    .allowsHitTesting(isExpanded)
                    .zIndex(Double(actions.count - index))
                    .animation(
                        .spring(response: isExpanded ? 0.25 : 0.23, dampingFraction: 0.75)
                            .delay(isExpanded ? Double(index) * 0.03 : Double(actions.count - 1 - index) * 0.02),
                        value: isExpanded
                    )
                }
            }
            .frame(width: 52, height: 52, alignment: .bottomTrailing)
            .padding(.trailing, 24)
            // Align with the + button in tab bar
            .padding(.bottom, max(bottomInset, 16) + 6)
        }
        .ignoresSafeArea()
    }

    private func verticalOffset(for index: Int) -> CGFloat {
        if isExpanded {
            return -itemSpacing * CGFloat(index + 1)
        }
        return 0
    }

    private func menuItemButton(
        label: String,
        icon: String,
        color: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                isExpanded = false
            }
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 52, height: 52)
                .background(.regularMaterial, in: Circle())
                .glassEffect()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
