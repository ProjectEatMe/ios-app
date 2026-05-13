import SwiftUI

struct AddMealMenuOverlay: View {
    @Binding var isExpanded: Bool
    let bottomInset: CGFloat
    let onCameraTapped: () -> Void
    let onMicrophoneTapped: () -> Void
    let onNoteTapped: () -> Void
    let onBarcodeTapped: () -> Void
    let onManualTapped: () -> Void
    let onScaleTapped: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private let itemSpacing: CGFloat = 56
    private let actions: [(label: String, icon: String, color: Color, action: () -> Void)]

    init(
        isExpanded: Binding<Bool>,
        bottomInset: CGFloat,
        onCameraTapped: @escaping () -> Void,
        onMicrophoneTapped: @escaping () -> Void,
        onNoteTapped: @escaping () -> Void,
        onBarcodeTapped: @escaping () -> Void,
        onManualTapped: @escaping () -> Void,
        onScaleTapped: @escaping () -> Void
    ) {
        self._isExpanded = isExpanded
        self.bottomInset = bottomInset
        self.onCameraTapped = onCameraTapped
        self.onMicrophoneTapped = onMicrophoneTapped
        self.onNoteTapped = onNoteTapped
        self.onBarcodeTapped = onBarcodeTapped
        self.onManualTapped = onManualTapped
        self.onScaleTapped = onScaleTapped
        self.actions = [
            ("Camera", "camera.fill", Color(red: 0.35, green: 0.78, blue: 0.48), onCameraTapped),
            ("Barcode", "barcode.viewfinder", Color(red: 0.85, green: 0.65, blue: 0.20), onBarcodeTapped),
            ("Voice", "mic.fill", Color(red: 0.95, green: 0.62, blue: 0.22), onMicrophoneTapped),
            ("Note", "square.and.pencil", Color(red: 0.35, green: 0.55, blue: 0.95), onNoteTapped),
            ("Manual", "number", Color(red: 0.65, green: 0.55, blue: 0.85), onManualTapped),
            ("Weight", "scalemass.fill", Color(red: 0.55, green: 0.35, blue: 0.85), onScaleTapped)
        ]
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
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

                // Menu items positioned from bottom right
                VStack(spacing: 12) {
                    ForEach(Array(actions.reversed().enumerated()), id: \.offset) { index, action in
                        menuItemButton(
                            label: action.label,
                            icon: action.icon,
                            color: action.color,
                            action: action.action
                        )
                        .scaleEffect(isExpanded ? 1 : 0.5, anchor: .bottom)
                        .opacity(isExpanded ? 1 : 0)
                        .allowsHitTesting(isExpanded)
                        .animation(
                            .spring(response: 0.35, dampingFraction: 0.75)
                                .delay(isExpanded ? Double(actions.count - 1 - index) * 0.04 : 0),
                            value: isExpanded
                        )
                    }
                }
                .position(
                    x: geometry.size.width - geometry.safeAreaInsets.trailing - 50,
                    y: geometry.size.height - geometry.safeAreaInsets.bottom - 230
                )
            }
        }
        .ignoresSafeArea()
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
