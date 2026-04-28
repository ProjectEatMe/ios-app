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
            return "note.text"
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
}

struct FloatingActionMenu: View {
    let bottomInset: CGFloat
    let onActionSelected: (FloatingActionMenuAction) -> Void

    @State private var isExpanded = false

    private let collapsedOffset: CGFloat = 12
    private let itemSpacing: CGFloat = 68
    private let actions = FloatingActionMenuAction.allCases

    init(
        bottomInset: CGFloat,
        onActionSelected: @escaping (FloatingActionMenuAction) -> Void = { _ in }
    ) {
        self.bottomInset = bottomInset
        self.onActionSelected = onActionSelected
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if isExpanded {
                Color.black.opacity(0.001)
                    .ignoresSafeArea()
                    .onTapGesture {
                        toggleMenu()
                    }
            }

            ZStack(alignment: .bottomTrailing) {
                ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                    menuItemButton(action)
                        .offset(y: verticalOffset(for: index))
                        .scaleEffect(isExpanded ? 1 : 0.18, anchor: .bottomTrailing)
                        .opacity(isExpanded ? 1 : 0)
                        .blur(radius: isExpanded ? 0 : 4)
                        .allowsHitTesting(isExpanded)
                        .zIndex(Double(actions.count - index))
                        .animation(
                            .spring(response: 0.36, dampingFraction: 0.82)
                                .delay(isExpanded ? Double(index) * 0.03 : 0),
                            value: isExpanded
                        )
                }

                mainButton
            }
            .frame(width: 62, height: 62, alignment: .bottomTrailing)
            .padding(.trailing, 20)
            .padding(.bottom, max(bottomInset, 16) + 58)
        }
    }

    private var mainButton: some View {
        Button {
            toggleMenu()
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(.black.opacity(0.82))
                .frame(width: 62, height: 62)
                .rotationEffect(.degrees(isExpanded ? 45 : 0))
                .background(glassCircle(fillOpacity: 0.22))
        }
        .zIndex(10)
        .buttonStyle(.plain)
        .accessibilityLabel(isExpanded ? "Close actions" : "Open actions")
        .shadow(color: .black.opacity(0.16), radius: 18, x: 0, y: 10)
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: isExpanded)
    }

    private func menuItemButton(_ action: FloatingActionMenuAction) -> some View {
        Button {
            isExpanded = false
            onActionSelected(action)
        } label: {
            Image(systemName: action.systemImage)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(.black.opacity(0.8))
                .frame(width: 54, height: 54)
                .background(glassCircle(fillOpacity: 0.18))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(action.accessibilityLabel)
        .shadow(color: .black.opacity(0.12), radius: 14, x: 0, y: 8)
    }

    private func glassCircle(fillOpacity: CGFloat) -> some View {
        Circle()
            .fill(.white.opacity(fillOpacity))
            .background(
                Circle()
                    .fill(.ultraThinMaterial)
            )
            .overlay(
                Circle()
                    .stroke(
                        LinearGradient(
                            colors: [.white.opacity(0.78), .white.opacity(0.22)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
    }

    private func toggleMenu() {
        isExpanded.toggle()
    }

    private func verticalOffset(for index: Int) -> CGFloat {
        if isExpanded {
            return -itemSpacing * CGFloat(index + 1)
        }

        return collapsedOffset
    }
}

struct FloatingActionMenu_Previews: PreviewProvider {
    static var previews: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.gray.opacity(0.15)
                .ignoresSafeArea()

            FloatingActionMenu(bottomInset: 34)
        }
    }
}
