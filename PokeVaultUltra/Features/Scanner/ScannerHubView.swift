import SwiftUI
import SwiftData
import PhotosUI
import AVFoundation
import AVKit

struct ScannerHubView: View {
    @Environment(\.modelContext) var modelContext
    @Environment(AppContainer.self) var container
    @Query var allItems: [StockItem]
    @Query var wishlistItems: [WishlistItem]
    @State var cameraManager = CameraManager()
    @StateObject var quadTracker = LiveCardQuadTracker()
    @StateObject var devinAuto = LiveScannerDevinAutoPipeline()
    @State var showSuperAI = false
    @State var capturedPhotoToAssociate: UIImage? = nil
    @State var viewModel = ScannerViewModel()
    @State var selectedPhoto: PhotosPickerItem?
    @State var showScanGuide = false
    @State var showConfirmation = false
    @State var showSealedSearch = false
    @State var showMultiCardLot = false
    @State var showPreGrading = false
    @State var showBrocante = false
    @State var showSetLockPicker = false
    @State var showRecentScans = false
    @State var showManualSearch = false
    @State var manualSearchQuery = ""
    @State var showBinderPageScanner = false
    @State var showAIPreGrading = false
    @State var aiPreGradingReport: AIPreGradingReport? = nil
    @State var showAISetupSheet = false
    @State var aiKeyInput = ""
    @State var aiProvider: AIVisionProvider = AIScannerVisionService.selectedProvider
    @State var expressSaleItem: StockItem?
    @State var feedbackToast: String?
    @State var showExposureSlider = false
    @State var sessionDuplicatesCount = 0
    @State var undoMessage: String? = nil
    @State var undoAction: (() -> Void)? = nil
    @State var showLabelScannerTab = false
    @State var showExpressNumpad = false
    @State var showLotBudgetSheet = false
    @State var lotBudgetInput = ""
    @State var showTurboPresetsBar = true
    @State var volumeMonitor = VolumeButtonTriggerMonitor()
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Onglet Scanner", selection: $showLabelScannerTab) {
                    Text("Cartes").tag(false)
                    Text("Étiquettes").tag(true)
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
                        Text(cameraManager.errorMessage ?? "Ouverture de la caméra…")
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
}
