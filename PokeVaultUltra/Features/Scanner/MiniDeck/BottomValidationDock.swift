import SwiftUI

// MARK: - BottomValidationDock (3D Stacked Mini-Deck + 0-Friction Multi-Directional Gestures)

struct BottomValidationDock: View {
    @Bindable var store: ValidationQueueStore

    @State private var dragOffset: CGSize = .zero
    @State private var lockedAxis: DragAxis? = nil
    @State private var autoAddProgress: CGFloat = 0.0
    @State private var autoAddTask: Task<Void, Never>? = nil

    private enum DragAxis {
        case horizontal, vertical
    }

    /// Normalized swipe progress (0.0 -> 1.0) used to scale up ghost cards N+1 and N+2 dynamically.
    private var horizontalProgress: CGFloat {
        min(1.0, abs(dragOffset.width) / 120.0)
    }

    var body: some View {
        VStack(spacing: 8) {
            if let lastAction = store.lastAction {
                UndoBannerView(action: lastAction) {
                    store.undoLastAction()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }

            if let current = store.currentCard {
                ZStack(alignment: .topTrailing) {
                    if store.readyCards.count >= 3 {
                        StackedGhostCard()
                            .scaleEffect(0.88 + (0.06 * horizontalProgress))
                            .offset(y: -18 + (8 * horizontalProgress))
                            .opacity(0.40 + (0.30 * horizontalProgress))
                            .zIndex(1)
                    }

                    if store.readyCards.count >= 2 {
                        StackedGhostCard()
                            .scaleEffect(0.94 + (0.06 * horizontalProgress))
                            .offset(y: -10 + (10 * horizontalProgress))
                            .opacity(0.70 + (0.30 * horizontalProgress))
                            .zIndex(2)
                    }

                    MiniCardBanner(
                        card: current,
                        dragOffset: dragOffset,
                        autoAddProgress: autoAddProgress,
                        onQuickAccept: {
                            cancelAutoAdd()
                            store.acceptCurrentCard()
                        }
                    )
                    .overlay(alignment: .topLeading) {
                        Button {
                            cancelAutoAdd()
                            store.rejectCurrentCard(requeueToDevin: true)
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.footnote.bold())
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(Circle().fill(.black.opacity(0.45)).padding(8))
                        }
                        .accessibilityLabel("Rescanner cette carte avec Devin")
                        .offset(x: -6, y: -6)
                    }
                    .id(current.jobId)
                    .zIndex(3)
                    .offset(
                        x: lockedAxis == .horizontal ? dragOffset.width : 0,
                        y: lockedAxis == .vertical ? min(0, dragOffset.height * 0.45) : 0
                    )
                    .rotationEffect(.degrees(lockedAxis == .horizontal ? Double(dragOffset.width / 22.0) : 0))
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.94).combined(with: .opacity),
                        removal: .opacity
                    ))
                    .gesture(makeCardGesture())

                    if store.remainingCount > 0 {
                        Text("+\(store.remainingCount) prête\(store.remainingCount > 1 ? "s" : "")")
                            .kardsFont(11, weight: .bold, design: .rounded)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(.indigo.gradient))
                            .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
                            .offset(x: -10, y: -12)
                            .zIndex(10)
                    }
                }
                .onChange(of: current.jobId, initial: true) { _, _ in
                    restartAutoAddIfEligible(for: current)
                }
                .onChange(of: store.isAutoAddEnabled) { _, enabled in
                    if enabled {
                        restartAutoAddIfEligible(for: current)
                    } else {
                        cancelAutoAdd()
                    }
                }
                .onChange(of: store.inspectedCard) { _, inspected in
                    if inspected != nil {
                        cancelAutoAdd()
                    } else if let cur = store.currentCard {
                        restartAutoAddIfEligible(for: cur)
                    }
                }
            } else if store.pendingDevinJobsCount > 0 {
                DevinAnalyzingPill(pendingCount: store.pendingDevinJobsCount)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16)
        // Minimum 12pt above safeArea so Swipe Up never conflicts with iOS Home Indicator
        .padding(.bottom, 12)
        .sheet(item: $store.inspectedCard) { card in
            CardDetailInspectionSheet(
                card: card,
                onAccept: {
                    store.inspectedCard = nil
                    store.acceptCurrentCard()
                },
                onReject: { requeue in
                    store.inspectedCard = nil
                    store.rejectCurrentCard(requeueToDevin: requeue)
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    // MARK: - 0-Friction Multi-Directional Gesture Engine (14pt Axis Lock)

    private func makeCardGesture() -> some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { value in
                cancelAutoAdd()
                if lockedAxis == nil {
                    let dx = abs(value.translation.width)
                    let dy = abs(value.translation.height)
                    if max(dx, dy) >= 14 {
                        if dx > dy {
                            lockedAxis = .horizontal
                        } else if value.translation.height < 0 {
                            lockedAxis = .vertical
                        }
                    }
                }
                dragOffset = value.translation
            }
            .onEnded { value in
                let axis = lockedAxis
                lockedAxis = nil

                switch axis {
                case .horizontal:
                    let width = value.translation.width
                    let predicted = value.predictedEndTranslation.width

                    let commit: SwipeCommit?
                    if width > 90 || predicted > 160 {
                        commit = .accept
                    } else if width <= -160 {
                        commit = .reject(requeueToDevin: true)
                    } else if width < -90 || predicted < -160 {
                        commit = .reject(requeueToDevin: false)
                    } else {
                        commit = nil
                    }

                    if let commit, let jobId = store.currentCard?.jobId {
                        commitSwipe(commit, jobId: jobId)
                    } else {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                            dragOffset = .zero
                        }
                    }

                case .vertical:
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                        dragOffset = .zero
                    }
                    if value.translation.height < -65 {
                        store.inspectCurrentCard()
                    }

                case .none:
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                        dragOffset = .zero
                    }
                }
            }
    }

    private enum SwipeCommit {
        case accept
        case reject(requeueToDevin: Bool)
    }

    /// Commits the swipe once the exit animation has actually finished, on the card that was swiped.
    private func commitSwipe(_ commit: SwipeCommit, jobId: String) {
        let exitWidth: CGFloat
        switch commit {
        case .accept: exitWidth = 450
        case .reject: exitWidth = -450
        }
        withAnimation(.easeOut(duration: 0.16)) {
            dragOffset = CGSize(width: exitWidth, height: 0)
        } completion: {
            dragOffset = .zero
            switch commit {
            case .accept:
                store.acceptCurrentCard(expectedJobId: jobId)
            case .reject(let requeueToDevin):
                store.rejectCurrentCard(requeueToDevin: requeueToDevin, expectedJobId: jobId)
            }
        }
    }

    // MARK: - Auto-Add High Confidence (2.0s)

    private func restartAutoAddIfEligible(for card: ScannedCardResult) {
        cancelAutoAdd()
        guard store.isAutoAddEnabled,
              card.autoAddEligible,
              card.isHighConfidence,
              store.inspectedCard == nil else {
            return
        }

        autoAddProgress = 0.0
        withAnimation(.linear(duration: 2.0)) {
            autoAddProgress = 1.0
        }

        autoAddTask = Task {
            try? await Task.sleep(for: .seconds(2.0))
            guard !Task.isCancelled else { return }
            store.acceptCurrentCard(expectedJobId: card.jobId, isAutomatic: true)
        }
    }

    private func cancelAutoAdd() {
        autoAddTask?.cancel()
        autoAddTask = nil
        autoAddProgress = 0.0
    }
}
