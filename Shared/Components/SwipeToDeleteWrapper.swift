import SwiftUI

private enum SwipeToDeleteDragAxis {
    case undecided
    case horizontal
    case vertical
}

/// A wrapper view that adds swipe-to-delete gesture to any content.
/// Swipe left to reveal delete button, release past threshold to auto-delete.
struct SwipeToDeleteWrapper<Content: View>: View {
    let content: Content
    let onDelete: () -> Void

    @State private var offset: CGFloat = 0
    @State private var isDeleting = false
    @State private var hasTriggeredHaptic = false
    @State private var measuredHeight: CGFloat = 0
    @State private var measuredWidth: CGFloat = 0
    @State private var dragStartOffset: CGFloat?
    @State private var dragAxis: SwipeToDeleteDragAxis = .undecided

    private let revealWidth: CGFloat = 88
    private let commitThreshold: CGFloat = -132
    private let cornerRadius: CGFloat = HomeDashboardStyle.Radius.card

    init(@ViewBuilder content: () -> Content, onDelete: @escaping () -> Void) {
        self.content = content()
        self.onDelete = onDelete
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            deleteAction
                .opacity(deleteProgress)
                .scaleEffect(0.96 + deleteProgress * 0.04, anchor: .trailing)
                .allowsHitTesting(offset < -24 && !isDeleting)

            content
                .offset(x: offset)
                .opacity(isDeleting ? 0 : 1)
                .scaleEffect(isDeleting ? 0.98 : 1)
                .background(sizeReader)
                .simultaneousGesture(swipeGesture)
        }
        .frame(height: isDeleting ? 0 : (measuredHeight > 0 ? measuredHeight : nil))
        .opacity(isDeleting ? 0 : 1)
        .clipped()
        .animation(.spring(response: 0.34, dampingFraction: 0.88), value: isDeleting)
    }

    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { value in
                guard !isDeleting else { return }

                updateDragAxis(for: value)
                guard dragAxis == .horizontal else { return }

                let startOffset = dragStartOffset ?? offset
                dragStartOffset = startOffset
                updateOffset(startOffset: startOffset, translation: value.translation.width)
                updateHapticState()
            }
            .onEnded { value in
                guard !isDeleting else { return }
                let startOffset = dragStartOffset ?? offset
                let wasHorizontalDrag = dragAxis == .horizontal
                let predictedOffset = startOffset + value.predictedEndTranslation.width

                dragStartOffset = nil
                dragAxis = .undecided
                hasTriggeredHaptic = false

                guard wasHorizontalDrag else {
                    snap(to: 0)
                    return
                }

                if offset <= commitThreshold || predictedOffset <= commitThreshold {
                    deleteWithAnimation()
                } else if offset < -revealWidth * 0.42 || predictedOffset < -revealWidth * 0.70 {
                    snap(to: -revealWidth)
                } else {
                    snap(to: 0)
                }
            }
    }

    private var deleteAction: some View {
        Button {
            deleteWithAnimation()
        } label: {
            VStack(spacing: 5) {
                Image(systemName: "trash.fill")
                    .font(.system(size: 18, weight: .heavy))

                Text("Delete")
                    .font(.system(size: 11, weight: .black, design: .rounded))
            }
            .foregroundStyle(.white)
            .frame(width: revealWidth)
            .frame(maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                HomeDashboardStyle.Palette.red.opacity(0.88),
                                HomeDashboardStyle.Palette.excess.opacity(0.82)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Delete")
    }

    private var deleteProgress: CGFloat {
        min(max(abs(offset) / revealWidth, 0), 1)
    }

    private var sizeReader: some View {
        GeometryReader { proxy in
            Color.clear
                .onAppear {
                    measuredHeight = proxy.size.height
                    measuredWidth = proxy.size.width
                }
                .onChange(of: proxy.size.height) { _, newHeight in
                    guard newHeight > 0 else { return }
                    measuredHeight = newHeight
                }
                .onChange(of: proxy.size.width) { _, newWidth in
                    guard newWidth > 0 else { return }
                    measuredWidth = newWidth
                }
        }
    }

    private func snap(to targetOffset: CGFloat) {
        withAnimation(.interactiveSpring(response: 0.30, dampingFraction: 0.86)) {
            offset = targetOffset
        }
    }

    private func updateDragAxis(for value: DragGesture.Value) {
        guard dragAxis == .undecided else { return }

        let horizontalAmount = abs(value.translation.width)
        let verticalAmount = abs(value.translation.height)
        guard horizontalAmount > 4 || verticalAmount > 4 else { return }

        if verticalAmount > horizontalAmount * 1.12 {
            dragAxis = .vertical
            dragStartOffset = nil
            if offset != 0 {
                snap(to: 0)
            }
            return
        }

        if horizontalAmount > verticalAmount * 1.24 {
            dragAxis = .horizontal
            dragStartOffset = offset
        }
    }

    private func updateOffset(startOffset: CGFloat, translation: CGFloat) {
        let proposedOffset = startOffset + translation
        if proposedOffset < -revealWidth {
            let excess = proposedOffset + revealWidth
            offset = -revealWidth + excess * 0.22
        } else {
            offset = min(0, proposedOffset)
        }
    }

    private func updateHapticState() {
        if offset <= commitThreshold, !hasTriggeredHaptic {
            hasTriggeredHaptic = true
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        } else if offset > commitThreshold {
            hasTriggeredHaptic = false
        }
    }

    private func deleteWithAnimation() {
        guard !isDeleting else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)

        withAnimation(.easeInOut(duration: 0.18)) {
            offset = -(measuredWidth > 0 ? measuredWidth : 420)
        }

        withAnimation(.spring(response: 0.32, dampingFraction: 0.92).delay(0.08)) {
            isDeleting = true
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
            withAnimation(.easeInOut(duration: 0.18)) {
                onDelete()
            }
        }
    }
}
