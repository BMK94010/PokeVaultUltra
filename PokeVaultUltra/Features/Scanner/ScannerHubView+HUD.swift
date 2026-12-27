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
            .background(.ultraThinMaterial, in: Capsule())
            .padding(.horizontal, 20)
            .kardsFlat()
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
                            .background(KardsTokens.accent(container.activeWorkspace), in: Capsule())
                            .foregroundStyle(KardsTokens.onAccentColor(for: container.activeWorkspace))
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
                            .background(.ultraThinMaterial, in: Capsule())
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
                            .background(.ultraThinMaterial, in: Capsule())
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
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .font(.caption2.bold())
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(viewModel.defaultBurstPurchasePrice > 0 ? KardsTokens.accent() : KardsTokens.canvas.opacity(0.7), in: Capsule())
                            .foregroundStyle(viewModel.defaultBurstPurchasePrice > 0 ? .black : .white)
                    }
                }
                .padding(.horizontal, 16)
            }
            .kardsFlat()
        }

        // Single Unified Result Surface (NEVER stacks 2 or 3 banners!)
        let hasMiniDeckContent = validationStore.map {
            $0.currentCard != nil || $0.lastAction != nil
        } ?? false

        if devinAuto.isProcessing && !hasMiniDeckContent {
            HStack(spacing: 8) {
                ProgressView().tint(.white).scaleEffect(0.75)
                Text(devinAuto.statusText.isEmpty ? "Identification IA…" : devinAuto.statusText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.75))
            .kardsFlat()
            .transition(.opacity)
        }

        if let store = validationStore, hasMiniDeckContent {
            VStack(spacing: 6) {
                HStack {
                    if store.pendingDevinJobsCount > 0 {
                        HStack(spacing: 5) {
                            ProgressView().tint(.white).scaleEffect(0.65)
                            Text("\(store.pendingDevinJobsCount) en cours")
                                .kardsFont(11, weight: .semibold)
                                .foregroundStyle(.white.opacity(0.85))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(.ultraThinMaterial, in: Capsule())
                    }
                    Spacer()
                    Button {
                        store.isAutoAddEnabled.toggle()
                        Haptics.selection()
                    } label: {
                        Label(store.isAutoAddEnabled ? "Auto ON" : "Auto", systemImage: "bolt.fill")
                            .kardsFont(11, weight: .bold)
                            .foregroundStyle(store.isAutoAddEnabled ? .black : .white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(store.isAutoAddEnabled ? KardsTokens.accent() : KardsTokens.canvas.opacity(0.7), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(store.isAutoAddEnabled ? "Désactiver la validation automatique" : "Activer la validation automatique")
                }
                .padding(.horizontal, 16)
                .kardsFlat()

                BottomValidationDock(store: store)
            }
            .kardsFlat()
            .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if let suggestion = viewModel.topSuggestion {
            VStack(spacing: 6) {
                instantSuggestionCard(suggestion).kardsFlat()
                if viewModel.matchedCandidates.count > 1 {
                    top5CarouselStrip(selectedId: suggestion.id).kardsFlat()
                }
            }
            .padding(.horizontal, 14)
            .kardsFlat()
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }

        // Compact Bottom Control Bar (no overlap with floating dock)
        VStack(spacing: 8) {
            if !hasMiniDeckContent && viewModel.topSuggestion == nil && !devinAuto.isProcessing {
                Text(viewModel.statusBanner)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(.ultraThinMaterial, in: Capsule())
            }

            Menu {
                Button { showConfirmation = true } label: { Label("Une carte", systemImage: "rectangle.portrait") }
                Button { showSealedSearch = true } label: { Label("Un scellé", systemImage: "shippingbox") }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").kardsFont(13, weight: .semibold)
                    Text("Rechercher dans le catalogue").kardsFont(13, weight: .semibold)
                }
                .foregroundStyle(KardsTokens.onAccent)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(KardsTokens.accent(), in: Capsule())
            }
            .accessibilityLabel("Rechercher dans le catalogue")
            .accessibilityHint("Une carte ou un scellé")
            .padding(.horizontal, 16)
            .kardsFlat()

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach([ScannerMode.cardToInventory, .sealedEAN]) { m in
                        let selected = viewModel.mode == m
                        Button {
                            viewModel.mode = m
                            Haptics.selection()
                            if m == .multiCardLot { showMultiCardLot = true }
                            if m == .preGrading { showPreGrading = true }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: m.icon).kardsFont(12, weight: .semibold)
                                Text(m.rawValue).kardsFont(11, weight: .semibold)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 7)
                            .foregroundStyle(selected ? KardsTokens.onAccent : .white.opacity(0.8))
                            .background(selected ? KardsTokens.accent() : Color.white.opacity(0.10), in: Capsule())
                            .overlay(Capsule().strokeBorder(Color.white.opacity(selected ? 0 : 0.12), lineWidth: 0.75))
                        }
                        .buttonStyle(.plain)
                        .kardsFlat()
                    }
                    // The other ways to scan live in the same row of modes.
                    scannerModeChip("Page de 9", icon: "square.grid.3x3.fill") { showBinderPageScanner = true }
                    scannerModeChip("Vrai ou faux", icon: "checkmark.shield.fill") { showAuthenticity = true }
                    scannerModeChip("Étiquette", icon: "qrcode.viewfinder") { showLabelScan = true }
                }
                .padding(.horizontal, 16)
            }
            .padding(.bottom, 6)
            .kardsFlat()
        }
        .kardsFlat()
    }

    func scannerTabPill(_ title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            KardsMotion.animate(KardsMotion.snappy) { action() }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).kardsFont(11, weight: .semibold)
                Text(title).kardsFont(12, weight: .semibold)
            }
            .foregroundStyle(active ? KardsTokens.onAccent : .white.opacity(0.75))
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(active ? KardsTokens.accent() : Color.clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .kardsFlat()
    }

    func scannerModeChip(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).kardsFont(12, weight: .semibold)
                Text(title).kardsFont(11, weight: .semibold)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
            .foregroundStyle(.white.opacity(0.8))
            .background(Color.white.opacity(0.10), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.75))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .kardsFlat()
    }

    func scannerQuickPill(_ title: String, icon: String, accent: Color, darkText: Bool = true, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).kardsFont(12, weight: .semibold)
                Text(title).kardsFont(12, weight: .semibold)
            }
            .foregroundStyle(darkText ? KardsTokens.onAccent : .white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(accent, in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(darkText ? 0 : 0.16), lineWidth: 0.75))
        }
        .buttonStyle(.plain)
        .kardsFlat()
    }
}
