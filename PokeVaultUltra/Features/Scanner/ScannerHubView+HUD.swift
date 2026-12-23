import SwiftUI
import SwiftData

extension ScannerHubView {
    @ViewBuilder
    var scannerBottomHUD: some View {
        if showExposureSlider {
            HStack(spacing: 10) {
                Image(systemName: "sun.min.fill").foregroundStyle(.white.opacity(0.8))
                Slider(
                    value: Binding(
                        get: { Double(cameraManager.exposureBias) },
                        set: { cameraManager.setExposureBias(Float($0)) }
                    ),
                    in: -2.0...1.0,
                    step: 0.1
                )
                .tint(KardsTokens.warning)
                Text(String(format: "%+.1f", cameraManager.exposureBias))
                    .font(.caption2.bold().monospacedDigit())
                    .foregroundStyle(.white)
                    .frame(width: 34)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.68), in: Capsule())
            .padding(.horizontal, 20)
        }

        if let undoMessage, let undoAction {
            QoLUndoBanner(message: undoMessage) {
                undoAction()
                self.undoMessage = nil
                self.undoAction = nil
            }
            .transition(.move(edge: .top).combined(with: .opacity))
        }

        if let feedbackToast {
            Text(feedbackToast)
                .font(KardsFont.caption)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(KardsTokens.gain.opacity(0.95))
                .foregroundStyle(.white)
                .clipShape(Capsule())
                .transition(.move(edge: .top).combined(with: .opacity))
        }

        Spacer()

        if !showExpressNumpad {
            devinScanButton
                .padding(.bottom, 4)
        }

        if showExpressNumpad {
            ExpressNumpadOverlayView(
                lockedSetId: viewModel.lockedSetId,
                lockedSetName: viewModel.lockedSetName,
                onSelectCard: { card in
                    quickAddSuggestion(card)
                },
                onClose: {
                    KardsMotion.animate { showExpressNumpad = false }
                }
            )
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }

        // 1-Thumb Persistent Preset Bar (Pro/Perso · Condition · Variant · Default PRU)
        if showTurboPresetsBar && !showExpressNumpad {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Button {
                        container.activeWorkspace = (container.activeWorkspace == .perso) ? .pro : .perso
                        Haptics.selection()
                    } label: {
                        Text(container.activeWorkspace == .perso ? "Perso" : "Pro")
                            .font(.caption2.bold())
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(container.activeWorkspace == .perso ? KardsTokens.info : KardsTokens.accent(), in: Capsule())
                            .foregroundStyle(.white)
                    }

                    Menu {
                        ForEach(CardCondition.allCases, id: \.self) { cond in
                            Button(cond.label) {
                                viewModel.lastBurstCondition = cond
                                viewModel.quickCondition = cond
                                Haptics.selection()
                            }
                        }
                    } label: {
                        Text(viewModel.lastBurstCondition.code)
                            .font(.caption2.bold())
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.65), in: Capsule())
                            .foregroundStyle(.white)
                    }

                    Menu {
                        ForEach(CardVariant.allCases, id: \.self) { v in
                            Button(v.label) {
                                viewModel.detectedVariant = v
                                Haptics.selection()
                            }
                        }
                    } label: {
                        Text(viewModel.detectedVariant.label)
                            .font(.caption2.bold())
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.65), in: Capsule())
                            .foregroundStyle(.white)
                    }

                    Menu {
                        ForEach([0.0, 0.5, 1.0, 2.0, 5.0, 10.0], id: \.self) { pru in
                            Button(pru == 0 ? "PRU : 0 €" : String(format: "PRU : %.2f €", pru)) {
                                viewModel.defaultBurstPurchasePrice = pru
                                Haptics.selection()
                            }
                        }
                    } label: {
                        Text(viewModel.defaultBurstPurchasePrice > 0 ? String(format: "PRU %.1f€", viewModel.defaultBurstPurchasePrice) : "PRU 0€")
                            .font(.caption2.bold())
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(viewModel.defaultBurstPurchasePrice > 0 ? KardsTokens.warning : Color.black.opacity(0.65), in: Capsule())
                            .foregroundStyle(viewModel.defaultBurstPurchasePrice > 0 ? .black : .white)
                    }
                }
                .padding(.horizontal, 16)
            }
        }

        // Mini-Deck Empilé (FIFO 0-friction validation dock — never interrupts camera)
        if let store = validationStore {
            if store.currentCard != nil || store.pendingDevinJobsCount > 0 || store.lastAction != nil {
                VStack(spacing: 4) {
                    HStack {
                        Spacer()
                        Button {
                            store.isAutoAddEnabled.toggle()
                            Haptics.selection()
                        } label: {
                            Label(store.isAutoAddEnabled ? "Auto ⚡ ON" : "Auto ⚡", systemImage: "bolt.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(store.isAutoAddEnabled ? .black : .white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(store.isAutoAddEnabled ? Color.yellow : Color.black.opacity(0.6), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)

                    BottomValidationDock(store: store)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }

        // INSTANT TOP 5 INTERACTIVE SELECTION (Zero modal wait!)
        if let suggestion = viewModel.topSuggestion {
            VStack(spacing: 6) {
                instantSuggestionCard(suggestion)
                if viewModel.matchedCandidates.count > 1 {
                    top5CarouselStrip(selectedId: suggestion.id)
                }
            }
            .padding(.horizontal, 14)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }

        // Status + quick action buttons
        VStack(spacing: 10) {
            if viewModel.topSuggestion == nil {
                Text(viewModel.statusBanner)
                    .font(KardsFont.caption)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(.ultraThinMaterial)
                    .clipShape(Capsule())
            }

            HStack(spacing: 10) {
                Button("Recherche 5 Blocs") { showConfirmation = true }
                    .buttonStyle(KardsProminentStyle())
                    .tint(KardsTokens.accent())
                Button("Scellés") { showSealedSearch = true }
                    .buttonStyle(KardsQuietStyle())
                    .tint(.white)
                Button("Brocante") { showBrocante = true }
                    .buttonStyle(KardsQuietStyle())
                    .tint(KardsTokens.warning)
            }
            .font(.caption.weight(.semibold))

            // 6-Mode selector
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ScannerMode.allCases) { m in
                        Button {
                            viewModel.mode = m
                            Haptics.selection()
                            if m == .multiCardLot { showMultiCardLot = true }
                            if m == .preGrading { showPreGrading = true }
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: m.icon).kardsFont(16)
                                Text(m.rawValue).font(KardsFont.micro)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .foregroundStyle(viewModel.mode == m ? KardsTokens.onAccent : .white.opacity(0.75))
                            .background(viewModel.mode == m ? KardsTokens.accent() : Color.black.opacity(0.55))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 12)
        }
    }
}
