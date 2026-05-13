import SwiftUI

/// A wrapper view that adds swipe-to-delete gesture to any content.
/// Swipe left to reveal delete button, release past threshold to auto-delete.
struct SwipeToDeleteWrapper<Content: View>: View {
    let content: Content
    let onDelete: () -> Void

    @State private var offset: CGFloat = 0
    @State private var isDeleting = false
    @State private var hasTriggeredHaptic = false

    private let deleteButtonWidth: CGFloat = 80
    private let deleteThreshold: CGFloat = -100
    private let cornerRadius: CGFloat = 20

    init(@ViewBuilder content: () -> Content, onDelete: @escaping () -> Void) {
        self.content = content()
        self.onDelete = onDelete
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            // Delete button background
            HStack {
                Spacer()

                Button {
                    deleteWithAnimation()
                } label: {
                    Image(systemName: "trash.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: deleteButtonWidth)
                        .frame(maxHeight: .infinity)
                }
            }
            .background(Color(red: 0.95, green: 0.35, blue: 0.35))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .opacity(offset < 0 ? 1 : 0)

            // Main content
            content
                .offset(x: offset)
                .gesture(
                    DragGesture(minimumDistance: 20)
                        .onChanged { value in
                            // Only allow left swipe (negative translation)
                            // Ignore if primarily vertical (for scrolling)
                            let horizontalAmount = abs(value.translation.width)
                            let verticalAmount = abs(value.translation.height)

                            guard horizontalAmount > verticalAmount else { return }

                            if value.translation.width < 0 {
                                // Left swipe - allow with resistance past threshold
                                let raw = value.translation.width
                                if raw < deleteThreshold {
                                    // Apply resistance past threshold
                                    let excess = raw - deleteThreshold
                                    offset = deleteThreshold + excess * 0.3

                                    // Haptic at threshold (only once)
                                    if !hasTriggeredHaptic {
                                        hasTriggeredHaptic = true
                                        let generator = UIImpactFeedbackGenerator(style: .medium)
                                        generator.impactOccurred()
                                    }
                                } else {
                                    offset = raw
                                    hasTriggeredHaptic = false
                                }
                            } else if offset < 0 {
                                // Right swipe while swiped - allow to return
                                offset = min(0, offset + value.translation.width)
                            }
                        }
                        .onEnded { _ in
                            hasTriggeredHaptic = false

                            if offset < deleteThreshold {
                                // Past threshold - stay open for tap
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    offset = -deleteButtonWidth
                                }
                            } else if offset < -deleteButtonWidth / 2 {
                                // More than half revealed - snap open
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    offset = -deleteButtonWidth
                                }
                            } else {
                                // Snap back
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                                    offset = 0
                                }
                            }
                        }
                )
        }
        .frame(height: isDeleting ? 0 : nil)
        .opacity(isDeleting ? 0 : 1)
        .clipped()
    }

    private func deleteWithAnimation() {
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)

        withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
            isDeleting = true
        }

        // Give animation time to complete before calling delete
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            onDelete()
        }
    }
}
