import SwiftUI
import SwiftData
import PhotosUI
import AVFoundation
import AVKit

struct ScannerHubView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Query private var allItems: [StockItem]
    @Query private var wishlistItems: [WishlistItem]

    @State private var cameraManager = CameraManager()
    @StateObject private var quadTracker = LiveCardQuadTracker()
    @StateObject private var devinAuto = LiveScannerDevinAutoPipeline()
    @State private var showSuperAI = false
    @State private var capturedPhotoToAssociate: UIImage? = nil
    @State private var viewModel = ScannerViewModel()
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showScanGuide = false
    @State private var showConfirmation = false
    @State private var showSealedSearch = false
    @State private var showMultiCardLot = false
    @State private var showPreGrading = false
    @State private var showBrocante = false
    @State private var showSetLockPicker = false
    @State private var showRecentScans = false
    @State private var showManualSearch = false
    @State private var manualSearchQuery = ""
    @State private var showBinderPageScanner = false
    @State private var showAIPreGrading = false
    @State private var aiPreGradingReport: AIPreGradingReport? = nil
    @State private var showAISetupSheet = false
    @State private var aiKeyInput = ""
    @State private var aiProvider: AIVisionProvider = AIScannerVisionService.selectedProvider
    @State private var expressSaleItem: StockItem?
    @State private var feedbackToast: String?
    @State private var showExposureSlider = false
    @State private var sessionDuplicatesCount = 0
    @State private var undoMessage: String? = nil
    @State private var undoAction: (() -> Void)? = nil
    @State private var showLabelScannerTab = false
    @State private var showExpressNumpad = false
    @State private var showLotBudgetSheet = false
    @State private var lotBudgetInput = ""
    @State private var showTurboPresetsBar = true
    @State private var volumeMonitor = VolumeButtonTriggerMonitor()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Onglet Scanner", selection: $showLabelScannerTab) {
                    Text("📷 Cartes").tag(false)
                    Text("🏷️ Scan Étiquette").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(KardsTokens.canvas)

                if showLabelScannerTab {
                    LabelScannerTabView()
                } else {
            ZStack {
                Color.black.ignoresSafeArea()

                if cameraManager.isRunning {
                    CameraPreviewRepresentable(session: cameraManager.session) {
                        if let best = viewModel.topSuggestion {
                            quickAddSuggestion(best)
                        } else {
                            showConfirmation = true
                            Haptics.impact(.medium)
                        }
                    }
                    .ignoresSafeArea()
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "camera.viewfinder")
                            .kardsFont(48)
                            .foregroundStyle(KardsTokens.accent())
                        Text(cameraManager.errorMessage ?? "Initialisation de la caméra 18 Pro…")
                            .font(KardsFont.body)
                            .foregroundStyle(.white.opacity(0.85))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                }

                // Live 4-corner dynamic card tracking frame (follows card in real time!)
                if viewModel.mode == .cardToInventory || viewModel.mode == .expressSale {
                    LiveCardQuadOverlay(
                        quad: quadTracker.trackedQuad,
                        isLocked: viewModel.isAligned || viewModel.topSuggestion != nil
                    )
                    .ignoresSafeArea()
                }

                VStack(spacing: 10) {
                    // Top controls
                    HStack(spacing: 10) {
                        Button {
                            showSuperAI = true
                            Haptics.selection()
                        } label: {
                            Image(systemName: "sparkles")
                                .scannerControlStyle(active: true)
                        }
                        .accessibilityLabel("Analyser")

                        Button { cameraManager.toggleTorch() } label: {
                            Group {
                                if cameraManager.torchLevelStep == 1 {
                                    Text("30%").kardsFont(10, weight: .bold)
                                } else {
                                    Image(systemName: cameraManager.isTorchOn ? "bolt.fill" : "bolt.slash.fill")
                                }
                            }
                            .scannerControlStyle(active: cameraManager.isTorchOn)
                        }

                        Button { cameraManager.toggleZoom() } label: {
                            let label = cameraManager.zoomFactor >= 1.9 ? "2×" : (cameraManager.zoomFactor >= 1.4 ? "1.5×" : "1×")
                            Text(label)
                                .font(.caption.bold())
                                .scannerControlStyle(active: cameraManager.zoomFactor > 1.1)
                        }

                        PhotosPicker(selection: $selectedPhoto, matching: .images) {
                            Image(systemName: "photo.on.rectangle")
                                .scannerControlStyle(active: false)
                        }

                        Spacer()

                        if viewModel.burstSessionCount > 0 {
                            Button {
                                viewModel.burstSessionCount = 0
                                viewModel.burstSessionValueEUR = 0
                                sessionDuplicatesCount = 0
                                Haptics.selection()
                            } label: {
                                Text("\(viewModel.burstSessionCount) · \(viewModel.burstSessionValueEUR.formattedEUR())\(sessionDuplicatesCount > 0 ? " · ↺\(sessionDuplicatesCount)" : "") ✕")
                                    .kardsFont(11, weight: .bold, design: .rounded)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(KardsTokens.gain.opacity(0.9))
                                    .foregroundStyle(.white)
                                    .clipShape(Capsule())
                            }
                        }

                        Toggle("Rafale", isOn: $viewModel.isBurstMode)
                            .toggleStyle(.button)
                            .tint(KardsTokens.accent())
                            .font(.caption.bold())

                        Button { showRecentScans = true } label: {
                            Image(systemName: "clock.arrow.circlepath")
                                .scannerControlStyle(active: !viewModel.recentScans.isEmpty)
                        }
                        .accessibilityLabel("Historique")

                        Button { showScanGuide = true } label: {
                            Image(systemName: "info.circle")
                                .scannerControlStyle(active: false)
                        }
                        .accessibilityLabel("Informations")
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)

                    // Smart AI Controls Row (IA Vision · Set Lock · Hands-Free · Voice)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Button {
                                if let cg = viewModel.lastFrameCGImage {
                                    capturedPhotoToAssociate = UIImage(cgImage: cg)
                                    Haptics.impact(.medium)
                                } else {
                                    showToast("Attends 1 seconde que la caméra affiche une image…")
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "camera.badge.ellipsis")
                                    Text("Photo → Carte")
                                }
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(KardsTokens.accent(.perso))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                            }

                            Button {
                                devinAuto.isAutoDevinEnabled.toggle()
                                Haptics.selection()
                                showToast(devinAuto.isAutoDevinEnabled ? "Auto-Devin activé (envoi auto photo + prix + scan)" : "Auto-Devin en pause")
                            } label: {
                                HStack(spacing: 4) {
                                    if devinAuto.isProcessing {
                                        ProgressView().tint(.white).scaleEffect(0.7)
                                    } else {
                                        Image(systemName: devinAuto.isAutoDevinEnabled ? "bolt.fill" : "bolt.slash")
                                    }
                                    Text(devinAuto.isAutoDevinEnabled ? "Auto-Devin ON" : "Auto-Devin OFF")
                                }
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(devinAuto.isAutoDevinEnabled ? KardsTokens.accent(.pro) : KardsTokens.surface.opacity(0.85))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                            }

                            Button {
                                showSuperAI = true
                                Haptics.selection()
                            } label: {
                                HStack(spacing: 4) {
                                    if DevinCardExpertService.shared.isRunning {
                                        ProgressView().tint(.white).scaleEffect(0.7)
                                    } else {
                                        Image(systemName: "sparkles")
                                    }
                                    Text("Devin IA")
                                }
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(DevinCardExpertService.shared.hasSavedDevinKey ? KardsTokens.info : KardsTokens.info.opacity(0.75))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                            }

                            Button { showManualSearch = true } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "magnifyingglass")
                                    Text("Base")
                                }
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.black.opacity(0.62))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                            }

                            Button { showBinderPageScanner = true } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "square.grid.3x3.fill")
                                    Text("Page 3×3")
                                }
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(KardsTokens.info.opacity(0.85))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                            }

                            Button {
                                if let cg = viewModel.lastFrameCGImage {
                                    aiPreGradingReport = AIPreGradingEngine.analyze(frontImage: cg)
                                    showAIPreGrading = true
                                    Haptics.impact(.medium)
                                } else {
                                    showToast("Vise une carte devant la caméra pour lancer la Pré-Gradation IA.")
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "checkmark.seal.fill")
                                    Text("Pré-Grade IA")
                                }
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(KardsTokens.info.opacity(0.85))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                            }

                            Menu {
                                Button("Auto (Toutes langues)") {
                                    viewModel.selectedCatalogLanguage = nil
                                    Haptics.selection()
                                }
                                ForEach(CatalogLanguage.allCases) { lang in
                                    Button(lang.displayName) {
                                        viewModel.selectedCatalogLanguage = lang
                                        viewModel.detectedLanguage = lang.cardLanguage
                                        Haptics.selection()
                                    }
                                }
                            } label: {
                                Label(
                                    viewModel.selectedCatalogLanguage?.shortBadge ?? "Auto",
                                    systemImage: "globe"
                                )
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(viewModel.selectedCatalogLanguage == nil ? Color.black.opacity(0.62) : KardsTokens.accent())
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                            }

                            Button {
                                showExposureSlider.toggle()
                                Haptics.selection()
                            } label: {
                                Label(String(format: "%+.1f EV", cameraManager.exposureBias), systemImage: "sun.max.fill")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(showExposureSlider ? KardsTokens.warning : Color.black.opacity(0.55))
                                    .foregroundStyle(showExposureSlider ? .black : .white)
                                    .clipShape(Capsule())
                            }

                            Button { showSetLockPicker = true } label: {
                                Label(
                                    viewModel.lockedSetName ?? "Série : Toutes",
                                    systemImage: viewModel.lockedSetId == nil ? "lock.open" : "lock.fill"
                                )
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(viewModel.lockedSetId == nil ? Color.black.opacity(0.55) : KardsTokens.accent())
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                            }

                            Button {
                                viewModel.isHandsFreeAutoAdd.toggle()
                                Haptics.selection()
                            } label: {
                                Label("Main Libre", systemImage: "hand.raised.slash.fill")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(viewModel.isHandsFreeAutoAdd ? KardsTokens.gain : Color.black.opacity(0.55))
                                    .foregroundStyle(.white)
                                    .clipShape(Capsule())
                            }

                            Button {
                                viewModel.isTurboBurstMode.toggle()
                                if viewModel.isTurboBurstMode {
                                    viewModel.isBurstMode = true
                                }
                                Haptics.selection()
                            } label: {
                                Label("Turbo 0.6s", systemImage: "bolt.circle.fill")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(viewModel.isTurboBurstMode ? KardsTokens.warning : Color.black.opacity(0.55))
                                    .foregroundStyle(.white)
                                    .clipShape(Capsule())
                            }

                            Button {
                                showExpressNumpad.toggle()
                                Haptics.selection()
                            } label: {
                                Label("Pavé n°", systemImage: "number.square.fill")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(showExpressNumpad ? KardsTokens.accent() : Color.black.opacity(0.55))
                                    .foregroundStyle(.white)
                                    .clipShape(Capsule())
                            }

                            Button {
                                showLotBudgetSheet = true
                                Haptics.selection()
                            } label: {
                                Label(
                                    viewModel.isLotBudgetMode
                                        ? "Lot \(Int(viewModel.lotBudgetTotalEUR))€ (\(viewModel.lotScannedItemIds.count))"
                                        : "Lot €",
                                    systemImage: "tray.full.fill"
                                )
                                .font(.caption2.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(viewModel.isLotBudgetMode ? KardsTokens.gain : Color.black.opacity(0.55))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                            }

                            Button {
                                viewModel.autoCapturePhotoAndLabel.toggle()
                                Haptics.selection()
                            } label: {
                                Label("Auto Photo+QR", systemImage: "camera.badge.ellipsis")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(viewModel.autoCapturePhotoAndLabel ? KardsTokens.info : Color.black.opacity(0.55))
                                    .foregroundStyle(.white)
                                    .clipShape(Capsule())
                            }

                            Button {
                                viewModel.isVoiceFeedbackEnabled.toggle()
                                Haptics.selection()
                            } label: {
                                Label("Voix", systemImage: viewModel.isVoiceFeedbackEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(viewModel.isVoiceFeedbackEnabled ? KardsTokens.accent() : Color.black.opacity(0.55))
                                    .foregroundStyle(.white)
                                    .clipShape(Capsule())
                            }
                        }
                        .padding(.horizontal)
                    }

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
                                        .foregroundStyle(viewModel.mode == m ? .white : .white.opacity(0.7))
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
            .navigationBarHidden(true)
            .task {
                let matcher = CardMatcherService(tcgdex: container.tcgdexService)
                viewModel.onHandsFreeAutoAdd = { card in
                    quickAddSuggestion(card)
                }
                cameraManager.onSampleBuffer = { buffer in
                    quadTracker.process(pixelBuffer: buffer)
                    Task { @MainActor in
                        devinAuto.handleLiveFrame(
                            pixelBuffer: buffer,
                            hasLockedQuad: quadTracker.trackedQuad != nil,
                            ocrHint: viewModel.topSuggestion?.name ?? "",
                            isSealed: viewModel.mode == .sealedEAN,
                            tcgdex: container.tcgdexService
                        )
                    }
                    Task {
                        await viewModel.processPixelBuffer(
                            buffer,
                            matcher: matcher,
                            sealedService: container.sealedCatalogService
                        )
                    }
                }
                await cameraManager.start()
            }
            .onAppear {
                UIApplication.shared.isIdleTimerDisabled = true
                if viewModel.lastBurstLocation.isEmpty {
                    viewModel.lastBurstLocation = QoLPreferences.lastStorageLocation
                }
                volumeMonitor.onTrigger = {
                    if let best = viewModel.topSuggestion {
                        quickAddSuggestion(best)
                    }
                }
                volumeMonitor.start()
            }
            .onDisappear {
                UIApplication.shared.isIdleTimerDisabled = false
                volumeMonitor.stop()
                cameraManager.stop()
            }
            .onChange(of: viewModel.detectedQRItemUUID) { _, uuid in
                if let uuid, let item = allItems.first(where: { $0.id == uuid }) {
                    expressSaleItem = item
                    viewModel.detectedQRItemUUID = nil
                }
            }
            .onChange(of: viewModel.detectedParcelTracking) { _, tracking in
                if let tracking, !tracking.isEmpty {
                    let parcel = Parcel(trackingNumber: tracking, carrier: "Scan Bordereau", status: .shipped)
                    modelContext.insert(parcel)
                    try? modelContext.save()
                    showToast("Colis \(tracking) enregistré")
                    viewModel.detectedParcelTracking = nil
                }
            }
            .onChange(of: selectedPhoto) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let uiImg = UIImage(data: data),
                       let cg = uiImg.cgImage {
                        let matcher = CardMatcherService(tcgdex: container.tcgdexService)
                        await viewModel.processCGImage(
                            cg,
                            matcher: matcher,
                            sealedService: container.sealedCatalogService,
                            fastMode: false
                        )
                    }
                }
            }
            .alert("Scanner IA Vision (5 Blocs)", isPresented: $showScanGuide) {
                Button("Compris", role: .cancel) {}
            } message: {
                Text("Redressement 4 coins + OCR par zones + Neural Engine sur 3 815 cartes (100 % 30ᵉ Anniversaire 30th/30th-c + Ultra Rares ME, EV, SL, XY, NB). Active le verrouillage de série ou le Boost IA si besoin.")
            }
            .sheet(isPresented: $showSuperAI) {
                SuperVisionAIView()
            }
            .sheet(isPresented: Binding(
                get: { capturedPhotoToAssociate != nil },
                set: { if !$0 { capturedPhotoToAssociate = nil } }
            )) {
                if let img = capturedPhotoToAssociate {
                    ScannerPhotoAssociateSheet(
                        capturedImage: img,
                        suggestedCardName: devinAuto.latestResult?.cardName ?? viewModel.topSuggestion?.name
                    ) { linkedItem in
                        showToast("Photo associée à \(linkedItem.name) ✓")
                    }
                }
            }
            .overlay(alignment: .bottom) {
                devinAutoOverlay
            }
            .sheet(isPresented: $showConfirmation) {
                ScanConfirmationSheet(
                    candidates: viewModel.topSuggestion.map { [$0] } ?? viewModel.matchedCandidates,
                    defaultLocation: viewModel.lastBurstLocation,
                    defaultCondition: viewModel.lastBurstCondition
                ) { savedLocation, savedCondition in
                    viewModel.lastBurstLocation = savedLocation
                    viewModel.lastBurstCondition = savedCondition
                    viewModel.dismissSuggestion()
                }
            }
            .sheet(isPresented: $showSealedSearch) { SealedCatalogSearchView(initialEAN: viewModel.detectedEAN) }
            .sheet(isPresented: $showMultiCardLot) { MultiCardLotScanView() }
            .sheet(isPresented: $showPreGrading) { PreGradingOverlayView() }
            .sheet(isPresented: $showBrocante) { BrocanteHunterView() }
            .sheet(isPresented: $showSetLockPicker) { setLockSheet }
            .sheet(isPresented: $showRecentScans) { recentScansSheet }
            .sheet(isPresented: $showManualSearch) { manualCatalogSearchSheet }
            .sheet(isPresented: $showBinderPageScanner) { BinderPageScannerView() }
            .sheet(isPresented: $showAIPreGrading) { aiPreGradingSheet }
            .sheet(isPresented: $showAISetupSheet) { aiVisionSetupSheet }
            .sheet(item: $expressSaleItem) { QuickSaleSheet(item: $0) }
            .sheet(isPresented: $showLotBudgetSheet) {
                lotBudgetConfigSheet
            }
                }
            }
            .onChange(of: showLabelScannerTab) { _, isLabelTab in
                if isLabelTab {
                    cameraManager.stop()
                } else {
                    Task { await cameraManager.start() }
                }
            }
        }
    }

    @ViewBuilder
    private var devinAutoOverlay: some View {
        if let res = devinAuto.latestResult {
            let priceText = String(format: "%.2f €", res.estimatedMarketEUR).replacingOccurrences(of: ".", with: ",")
            HStack(spacing: 12) {
                if let scanURL = devinAuto.latestOfficialScanURL {
                    AsyncCachedImage(urlString: scanURL, localFilename: nil, fallbackText: res.cardName)
                        .frame(width: 48, height: 66)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else if let data = devinAuto.latestCapturedJPEG, let uiImg = UIImage(data: data) {
                    Image(uiImage: uiImg)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 66)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(res.cardName) [\(res.language)]")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text("\(res.setName) · État \(res.conditionGrade) · \(priceText)")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(KardsTokens.accent(.perso))
                        .lineLimit(1)
                }
                Spacer()
                Button("Ajouter") {
                    if let saved = devinAuto.saveLatestToStock(
                        modelContext: modelContext,
                        isPersonal: container.activeWorkspace == .perso
                    ) {
                        showToast("\(saved.name) ajouté ✓")
                    }
                }
                .font(.caption.bold())
                .foregroundStyle(KardsTokens.onAccent)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(KardsTokens.accent(.pro), in: Capsule())
                Button {
                    devinAuto.latestResult = nil
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.bold())
                        .foregroundStyle(.white.opacity(0.75))
                }
                .accessibilityLabel("Fermer")
            }
            .padding(12)
            .background(KardsTokens.surface.opacity(0.96), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(KardsTokens.accent(.pro).opacity(0.6), lineWidth: 1))
            .padding(.horizontal, 14)
            .padding(.bottom, 86)
        } else if devinAuto.isProcessing, !devinAuto.statusText.isEmpty {
            HStack(spacing: 8) {
                ProgressView().tint(.white).scaleEffect(0.8)
                Text(devinAuto.statusText)
                    .font(.caption.bold())
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(KardsTokens.surface.opacity(0.94), in: Capsule())
            .padding(.bottom, 86)
        }
    }

    private func existingStockMatch(for card: MatchedCardCandidate) -> StockItem? {
        let targetPersonal = (container.activeWorkspace == .perso)
        return allItems.first { item in
            item.quantity > 0
            && item.apiCardId == card.id
            && (container.activeWorkspace == .all || item.isPersonal == targetPersonal)
        }
    }

    private func instantSuggestionCard(_ card: MatchedCardCandidate) -> some View {
        let existing = existingStockMatch(for: card)
        let isWishlisted = wishlistItems.contains {
            ($0.apiCardId != nil && $0.apiCardId == card.id)
            || (!$0.name.isEmpty && $0.name.normalizedForSearch.contains(card.name.normalizedForSearch))
        }
        let buyout65 = card.estimatedEUR > 0 ? (card.estimatedEUR * 0.65) : 0

        return HStack(spacing: 12) {
            AsyncCachedImage(urlString: card.imageURL, localFilename: nil, fallbackText: card.name)
                .frame(width: 56, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(card.name)
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(viewModel.detectedLanguage.shortCode)
                        .kardsFont(9, weight: .bold)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.white.opacity(0.18))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                    if viewModel.detectedVariant != .normal {
                        Text(viewModel.detectedVariant.label)
                            .kardsFont(9, weight: .bold)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(KardsTokens.info.opacity(0.55))
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                }

                Text("\(card.setName)\(card.cardNumber.map { " · #\($0)" } ?? "")")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(1)

                if isWishlisted {
                    Text("★ WISHLIST")
                        .kardsFont(10, weight: .bold)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(KardsTokens.warning.opacity(0.92))
                        .foregroundStyle(.black)
                        .clipShape(Capsule())
                }

                if let existing {
                    let loc = existing.storageLocation.isEmpty ? existing.stockBucket.shortLabel : existing.storageLocation
                    Text("Déjà ×\(existing.quantity) · \(loc)")
                        .kardsFont(10, weight: .bold)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(KardsTokens.warning.opacity(0.85))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }

                HStack(spacing: 8) {
                    if card.estimatedEUR > 0 {
                        Text(card.estimatedEUR.formattedEUR())
                            .font(.caption.bold())
                            .foregroundStyle(KardsTokens.gain)
                        Text("65%: \(buyout65.formattedEUR())")
                            .kardsFont(10, weight: .semibold)
                            .foregroundStyle(.white.opacity(0.8))
                    } else {
                        Text("Cote en cours…")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    Text("\(Int(card.confidenceScore * 100))%")
                        .kardsFont(10, weight: .bold)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(KardsTokens.accent().opacity(0.4))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }
            }

            Spacer(minLength: 4)

            VStack(spacing: 6) {
                Button {
                    quickAddSuggestion(card)
                } label: {
                    Text(existing != nil ? "+1 Qté" : "Ajouter")
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .foregroundStyle(KardsTokens.onAccent)
                        .background(existing != nil ? KardsTokens.warning : KardsTokens.gain)
                        .clipShape(Capsule())
                }
                .buttonStyle(KardsPressStyle())

                HStack(spacing: 8) {
                    Button("Détails") {
                        showConfirmation = true
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))

                    Button {
                        viewModel.dismissSuggestion()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    .accessibilityLabel("Fermer")
                }
            }
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(.white.opacity(0.18), lineWidth: 1)
        )
    }

    private func showUndo(message: String, action: @escaping () -> Void) {
        KardsMotion.animate(KardsMotion.snappy) {
            undoMessage = message
            undoAction = action
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) {
            if self.undoMessage == message {
                KardsMotion.animate {
                    self.undoMessage = nil
                    self.undoAction = nil
                }
            }
        }
    }

    private func quickAddSuggestion(_ card: MatchedCardCandidate) {
        // Smart anti-duplicate: if exact same card already exists in the active workspace, increment quantity!
        if let existing = existingStockMatch(for: card) {
            existing.quantity += 1
            if card.estimatedEUR > 0 {
                existing.marketQuoteUnit = card.estimatedEUR
            }
            existing.updatedAt = Date()
            try? modelContext.save()
            viewModel.burstSessionCount += 1
            sessionDuplicatesCount += 1
            viewModel.burstSessionValueEUR += card.estimatedEUR
            Haptics.duplicateWarning()
            viewModel.speakCardConfirmation(name: card.name, eurPrice: card.estimatedEUR)
            showUndo(message: "\(card.name) → ×\(existing.quantity)") {
                existing.quantity = max(0, existing.quantity - 1)
                try? modelContext.save()
            }
            viewModel.dismissSuggestion()
            return
        }

        let resolvedLocation = viewModel.lastBurstLocation.isEmpty ? QoLPreferences.lastStorageLocation : viewModel.lastBurstLocation
        QoLPreferences.lastStorageLocation = resolvedLocation
        let targetPrice = QoLPreferences.autoTargetPriceEnabled
            ? QoLPreferences.autoTargetPrice(from: card.estimatedEUR)
            : card.estimatedEUR

        let item = StockItem(
            stockBucket: .binderFR,
            itemType: .singleCard,
            apiCardId: card.id,
            name: card.name,
            setId: card.setId,
            setName: card.setName,
            cardNumber: card.cardNumber,
            rarity: card.rarity,
            imageURLString: card.imageURL,
            language: viewModel.detectedLanguage,
            condition: viewModel.lastBurstCondition,
            variant: viewModel.detectedVariant,
            storageLocation: resolvedLocation,
            quantity: 1,
            purchasePriceUnit: viewModel.defaultBurstPurchasePrice,
            targetSalePriceUnit: targetPrice,
            marketQuoteUnit: card.estimatedEUR
        )
        item.isPersonal = (container.activeWorkspace == .perso)
        modelContext.insert(item)
        try? modelContext.save()
        SpotlightIndexer.index(item: item)
        viewModel.recordSetForAutoLock(setId: card.setId ?? "", setName: card.setName)
        if viewModel.isLotBudgetMode {
            viewModel.lotScannedItemIds.append(item.id)
        }
        if viewModel.autoCapturePhotoAndLabel {
            let autoCode = "PV-\(item.id.uuidString.prefix(6).uppercased())"
            CardLabelLinkStore.shared.link(code: autoCode, to: item)
            if let cg = viewModel.lastFrameCGImage {
                let uiImg = UIImage(cgImage: cg)
                Task {
                    if let saved = await VaultPhotoGalleryStore.shared.addPhoto(uiImg, linkedItem: item, note: "Auto-Scan \(autoCode)") {
                        item.localImageFilename = saved.filename
                        item.updatedAt = Date()
                        try? modelContext.save()
                    }
                }
            }
        }
        viewModel.burstSessionCount += 1
        viewModel.burstSessionValueEUR += card.estimatedEUR
        if card.estimatedEUR >= 50 {
            Haptics.hitJackpot()
        } else {
            Haptics.notification(.success)
        }
        viewModel.speakCardConfirmation(name: card.name, eurPrice: card.estimatedEUR)
        showUndo(message: "+1 \(card.name) (\(item.isPersonal ? "Perso" : "Pro"))") {
            modelContext.delete(item)
            try? modelContext.save()
        }
        viewModel.dismissSuggestion()
    }

    private var lotBudgetConfigSheet: some View {
        NavigationStack {
            Form {
                Group {
                Section("Mode Lot à prix global (PRU au prorata)") {
                    TextField("Coût total payé pour le lot (€)", text: $lotBudgetInput)
                        .keyboardType(.decimalPad)
                    if viewModel.isLotBudgetMode {
                        Text("Lot actif : \(String(format: "%.2f €", viewModel.lotBudgetTotalEUR)) • \(viewModel.lotScannedItemIds.count) carte(s) scannée(s)")
                            .font(.caption)
                            .foregroundStyle(KardsTokens.gain)
                    }
                }

                Section {
                    Button {
                        let parsed = Double(lotBudgetInput.replacingOccurrences(of: ",", with: ".")) ?? 0
                        if parsed > 0 {
                            viewModel.lotBudgetTotalEUR = parsed
                            viewModel.isLotBudgetMode = true
                            viewModel.lotScannedItemIds = []
                            showToast("Mode Lot \(String(format: "%.0f €", parsed)) activé")
                            showLotBudgetSheet = false
                        }
                    } label: {
                        Label("Démarrer la pile de scan Lot", systemImage: "play.fill")
                    }

                    if viewModel.isLotBudgetMode && !viewModel.lotScannedItemIds.isEmpty {
                        Button {
                            let scanned = allItems.filter { viewModel.lotScannedItemIds.contains($0.id) }
                            let prus = LotPRUProrataCalculator.allocate(
                                totalCostEUR: viewModel.lotBudgetTotalEUR,
                                marketValues: scanned.map { $0.marketQuoteUnit }
                            )
                            for (idx, it) in scanned.enumerated() where idx < prus.count {
                                it.purchasePriceUnit = prus[idx]
                                it.updatedAt = Date()
                            }
                            try? modelContext.save()
                            viewModel.isLotBudgetMode = false
                            viewModel.lotScannedItemIds = []
                            Haptics.notification(.success)
                            showToast("PRU réparti au prorata sur \(scanned.count) cartes")
                            showLotBudgetSheet = false
                        } label: {
                            Label("Terminer & répartir le PRU sur \(viewModel.lotScannedItemIds.count) cartes", systemImage: "checkmark.seal.fill")
                                .foregroundStyle(KardsTokens.gain)
                        }
                    }
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Lot à prix global")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { showLotBudgetSheet = false }
                }
            }
        }
    }

    private var setLockSheet: some View {
        NavigationStack {
            List {
                Group {
                Button {
                    viewModel.lockSet(nil)
                    showSetLockPicker = false
                } label: {
                    HStack {
                        Text("Toutes les séries (5 blocs · 11 028 cartes)")
                            .font(KardsFont.cardTitle)
                        Spacer()
                        if viewModel.lockedSetId == nil {
                            Image(systemName: "checkmark").foregroundStyle(KardsTokens.accent())
                        }
                    }
                }

                ForEach(PriorityBlocksCatalog.shared.availableSets) { setOpt in
                    Button {
                        viewModel.lockSet(setOpt)
                        showSetLockPicker = false
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(setOpt.name).font(KardsFont.cardTitle)
                                Text("\(setOpt.id.uppercased()) · \(setOpt.cardCount) cartes")
                                    .font(KardsFont.caption)
                                    .foregroundStyle(KardsTokens.textSecondary)
                            }
                            Spacer()
                            if viewModel.lockedSetId == setOpt.id {
                                Image(systemName: "checkmark").foregroundStyle(KardsTokens.accent())
                            }
                        }
                    }
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Verrouiller un set")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { showSetLockPicker = false }
                }
            }
        }
    }

    private var recentScansSheet: some View {
        NavigationStack {
            Group {
                if viewModel.recentScans.isEmpty {
                    EmptyStateView(
                        title: "Aucun scan récent",
                        message: "Les 30 dernières cartes reconnues par le scanner apparaîtront ici.",
                        systemImage: "clock.arrow.circlepath"
                    )
                } else {
                    List(viewModel.recentScans) { card in
                        Group {
                        HStack(spacing: 10) {
                            AsyncCachedImage(urlString: card.imageURL, localFilename: nil, fallbackText: card.name)
                                .frame(width: 36, height: 50)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(card.name).font(KardsFont.cardTitle)
                                Text("\(card.setName)\(card.cardNumber.map { " · #\($0)" } ?? "")")
                                    .font(KardsFont.caption)
                                    .foregroundStyle(KardsTokens.textSecondary)
                            }
                            Spacer()
                            Button("Ajouter") {
                                quickAddSuggestion(card)
                                showRecentScans = false
                            }
                            .buttonStyle(KardsProminentStyle())
                            .controlSize(.small)
                        }
                    }
                        .listRowBackground(KardsTokens.surface)
                    }
                    .kardsListStyle()
                }
            }
            .navigationTitle("Historique des scans")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { showRecentScans = false }
                }
            }
        }
    }

    private func top5CarouselStrip(selectedId: String) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(viewModel.matchedCandidates.prefix(5).enumerated()), id: \.element.id) { idx, cand in
                    let isSelected = (cand.id == selectedId)
                    Button {
                        let matcher = CardMatcherService(tcgdex: container.tcgdexService)
                        viewModel.selectCandidate(cand, matcher: matcher)
                    } label: {
                        HStack(spacing: 6) {
                            AsyncCachedImage(urlString: cand.imageURL, localFilename: nil, fallbackText: cand.name)
                                .frame(width: 26, height: 36)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            VStack(alignment: .leading, spacing: 1) {
                                Text("#\(idx + 1) \(cand.name)")
                                    .kardsFont(10, weight: .bold)
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text("\(cand.setName)\(cand.cardNumber.map { " #\($0)" } ?? "") · \(Int((cand.confidenceScore * 100).rounded()))%")
                                    .kardsFont(9)
                                    .foregroundStyle(.white.opacity(0.78))
                                    .lineLimit(1)
                                if let r = cand.rarity, !r.isEmpty {
                                    Text(r)
                                        .kardsFont(8, weight: .semibold)
                                        .foregroundStyle(KardsTokens.warning)
                                        .lineLimit(1)
                                }
                            }
                            .frame(maxWidth: 110, alignment: .leading)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            isSelected ? KardsTokens.accent().opacity(0.85) : Color.black.opacity(0.68),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(isSelected ? Color.white.opacity(0.8) : Color.white.opacity(0.16), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var manualCatalogSearchSheet: some View {
        let results = PriorityBlocksCatalog.shared.searchLocal(
            query: manualSearchQuery,
            lockedSetId: viewModel.lockedSetId,
            limit: 40
        )
        return NavigationStack {
            List {
                Group {
                Section("\(results.count) cartes (Ultra Rares + 100 % 30ᵉ Anniversaire)") {
                    ForEach(results) { card in
                        Button {
                            let matcher = CardMatcherService(tcgdex: container.tcgdexService)
                            viewModel.selectCandidate(card, matcher: matcher)
                            showManualSearch = false
                        } label: {
                            HStack(spacing: 10) {
                                AsyncCachedImage(urlString: card.imageURL, localFilename: nil, fallbackText: card.name)
                                    .frame(width: 36, height: 50)
                                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(card.name).font(KardsFont.cardTitle).foregroundStyle(KardsTokens.text)
                                    Text("\(card.setName) \(card.cardNumber.map { "#\($0)" } ?? "")")
                                        .font(KardsFont.caption).foregroundStyle(KardsTokens.textSecondary)
                                    if let r = card.rarity, !r.isEmpty {
                                        Text(r).kardsFont(10, weight: .semibold).foregroundStyle(KardsTokens.warning)
                                    }
                                }
                                Spacer()
                                Image(systemName: "plus.circle.fill").foregroundStyle(KardsTokens.accent())
                            }
                        }
                    }
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .searchable(text: $manualSearchQuery, prompt: "Nom, n° (ex: 199), 30th, Pikachu…")
            .navigationTitle("Base de cartes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { showManualSearch = false }
                }
            }
        }
    }

    private var aiPreGradingSheet: some View {
        NavigationStack {
            List {
                Group {
                if let report = aiPreGradingReport {
                    Section("Verdict Gradation IA (On-Device 0 €)") {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(report.estimatedPSA) · \(report.estimatedPCA)")
                                    .font(KardsFont.sectionTitle)
                                    .foregroundStyle(report.isGradingRecommended ? KardsTokens.gain : KardsTokens.warning)
                                Text(report.verdict)
                                    .font(KardsFont.caption)
                                    .foregroundStyle(KardsTokens.textSecondary)
                            }
                            Spacer()
                            Text(String(format: "%.1f/10", report.overallScore))
                                .font(.title2.bold().monospacedDigit())
                                .foregroundStyle(KardsTokens.accent())
                        }
                    }

                    Section("Sous-notes 4 critères") {
                        LabeledContent("Centrage (G/D · H/B)") {
                            Text("\(report.leftRightRatio) · \(report.topBottomRatio) (\(String(format: "%.1f", report.centeringScore)))")
                                .monospacedDigit()
                        }
                        LabeledContent("Coins (Whitening)") {
                            Text(String(format: "%.1f / 10", report.cornersScore)).monospacedDigit()
                        }
                        LabeledContent("Bords (Blanchiment \(String(format: "%.1f", report.whiteningPercent))%)") {
                            Text(String(format: "%.1f / 10", report.edgesScore)).monospacedDigit()
                        }
                        LabeledContent("Surface (Rayures / Print lines)") {
                            Text(String(format: "%.1f / 10", report.surfaceScore)).monospacedDigit()
                        }
                    }
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Pré-grading")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { showAIPreGrading = false }
                }
            }
        }
    }

    private var aiVisionSetupSheet: some View {
        NavigationStack {
            Form {
                Group {
                Section("Fournisseur IA Vision") {
                    Picker("Modèle", selection: $aiProvider) {
                        ForEach(AIVisionProvider.allCases) { p in
                            Text(p.label).tag(p)
                        }
                    }
                    .onChange(of: aiProvider) { _, newValue in
                        AIScannerVisionService.selectedProvider = newValue
                    }
                }

                Section("Clé API (stockée dans le Keychain iOS)") {
                    SecureField(
                        aiProvider == .gemini ? "Colle ta clé Gemini AI Studio (gratuite)" : "Colle ta clé OpenAI (sk-...)",
                        text: $aiKeyInput
                    )
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)

                    if aiProvider == .gemini {
                        Text("Gratuit jusqu'à 1 500 scans/jour sur aistudio.google.com/apikey — jamais partagée hors de ton iPhone.")
                            .font(.caption2)
                            .foregroundStyle(KardsTokens.textSecondary)
                    }
                }

                Section {
                    Button("Enregistrer & Activer Boost IA") {
                        Task {
                            AIScannerVisionService.selectedProvider = aiProvider
                            await AIScannerVisionService.shared.saveAPIKey(aiKeyInput)
                            showAISetupSheet = false
                            showToast("Boost IA \(aiProvider.shortLabel) activé")
                        }
                    }
                    .disabled(aiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if AIScannerVisionService.hasAPIKey {
                        Button("Supprimer la clé enregistrée", role: .destructive) {
                            Task {
                                await AIScannerVisionService.shared.saveAPIKey("")
                                aiKeyInput = ""
                                showAISetupSheet = false
                                showToast("Clé IA supprimée")
                            }
                        }
                    }
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Analyse renforcée")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { showAISetupSheet = false }
                }
            }
        }
    }

    private func showToast(_ message: String) {
        KardsMotion.animate(KardsMotion.snappy) {
            feedbackToast = message
        }
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            if feedbackToast == message {
                KardsMotion.animate(KardsMotion.snappy) { feedbackToast = nil }
            }
        }
    }
}

private extension View {
    func scannerControlStyle(active: Bool) -> some View {
        self
            .foregroundStyle(active ? .black : .white)
            .frame(width: 38, height: 38)
            .background(active ? KardsTokens.warning : Color.black.opacity(0.55))
            .clipShape(Circle())
    }
}

private struct CameraPreviewRepresentable: UIViewRepresentable {
    let session: AVCaptureSession
    var onHardwareCapture: () -> Void

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        if #available(iOS 17.2, *) {
            let interaction = AVCaptureEventInteraction { event in
                if event.phase == .ended {
                    onHardwareCapture()
                }
            }
            view.addInteraction(interaction)
        }
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {}

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer {
            (layer as? AVCaptureVideoPreviewLayer) ?? AVCaptureVideoPreviewLayer()
        }
    }
}
