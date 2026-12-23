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
    @ObservedObject var devinService = DevinCardExpertService.shared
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
    @State var validationStore: ValidationQueueStore? = nil
    var body: some View {
        NavigationStack {
                // Top switcher (Cartes / Étiquettes) overlaid cleanly on dark glass
                VStack(spacing: 0) {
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

                            // Subtle top & bottom scrims for crisp readability over live camera
                            VStack(spacing: 0) {
                                LinearGradient(colors: [.black.opacity(0.62), .clear], startPoint: .top, endPoint: .bottom)
                                    .frame(height: 150)
                                Spacer()
                                LinearGradient(colors: [.clear, .black.opacity(0.78)], startPoint: .top, endPoint: .bottom)
                                    .frame(height: 240)
                            }
                            .ignoresSafeArea()
                            .allowsHitTesting(false)

                            // Live 4-corner dynamic card tracking frame
                            if viewModel.mode == .cardToInventory || viewModel.mode == .expressSale {
                                LiveCardQuadOverlay(
                                    quad: quadTracker.trackedQuad,
                                    isLocked: viewModel.isAligned || viewModel.topSuggestion != nil
                                )
                                .ignoresSafeArea()
                            }

                            VStack(spacing: 8) {
                                scannerTopBar
                                scannerToolsRow
                                scannerBottomHUD
                            }
                        }
                    }
                }
                .safeAreaInset(edge: .top, spacing: 0) {
                    HStack(spacing: 4) {
                        scannerTabPill("Cartes", icon: "viewfinder", active: !showLabelScannerTab) {
                            showLabelScannerTab = false
                        }
                        scannerTabPill("Étiquettes", icon: "barcode.viewfinder", active: showLabelScannerTab) {
                            showLabelScannerTab = true
                        }
                    }
                    .padding(3)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75))
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    .background(showLabelScannerTab ? KardsTokens.canvas : Color.black.opacity(0.35))
                }
            .navigationBarHidden(true)
            .task {
                let matcher = CardMatcherService(tcgdex: container.tcgdexService)
                devinAuto.resumePersistedQueue(tcgdex: container.tcgdexService)
                Task { await DevinCardExpertService.shared.refreshSessionStates() }
                viewModel.onHandsFreeAutoAdd = { card in
                    quickAddSuggestion(card, isAutomatic: true)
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
                if validationStore == nil {
                    let repo = SwiftDataKardsVaultRepository(
                        modelContext: modelContext,
                        isPersonalProvider: { container.activeWorkspace == .perso }
                    )
                    let store = ValidationQueueStore(vaultRepository: repo)
                    store.startListeningToBridge()
                    validationStore = store
                }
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
                validationStore?.stopListeningToBridge()
                volumeMonitor.stop()
                cameraManager.stop()
            }
            .onChange(of: validationStore?.lastAddedSerial ?? 0) { _, _ in
                if let message = validationStore?.lastAddedMessage { showToast(message) }
            }
            .onChange(of: devinAuto.resultSerial) { _, _ in
                guard let res = devinAuto.latestResult, let store = validationStore else { return }
                let langUpper = res.language.uppercased()
                let category: SessionCategory = langUpper == "JP" ? .cardsJP : .cardsFR
                let mapped = ScannedCardResult(
                    jobId: "devin_\(UUID().uuidString.prefix(8))",
                    sessionCategory: category,
                    confidence: 0.96,
                    autoAddEligible: true,
                    receivedAt: Date(),
                    externalId: "\(res.setName)-\(res.cardNumber)",
                    name: res.cardName,
                    setName: res.setName,
                    number: res.cardNumber,
                    rarity: res.rarity,
                    language: res.language,
                    conditionEstimate: res.conditionGrade,
                    gradingEstimate: nil,
                    priceEur: max(0, res.estimatedMarketEUR),
                    priceTrend7d: nil,
                    imageUrl: devinAuto.latestOfficialScanURL.flatMap(URL.init(string:)),
                    localThumbnailPath: nil
                )
                if devinAuto.lastResultWasQueued {
                    store.addDirectly(mapped)
                } else {
                    store.enqueue(mapped)
                }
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
                    KardsPersistence.save(modelContext)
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
                Text("Redressement 4 coins + OCR par zones + Neural Engine sur 3 815 cartes (100 % 30ᵉ Anniversaire 30th/30th-c + Ultra Rares ME, EV, SL, XY, NB). Active le verrouillage de série ou l'analyse Devin si besoin.")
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
