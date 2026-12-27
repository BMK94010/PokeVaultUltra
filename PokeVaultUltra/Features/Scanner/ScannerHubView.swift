import SwiftUI
import SwiftData
import PhotosUI
import AVFoundation
import AVKit

struct ScannerHubView: View {
    @Environment(\.modelContext) var modelContext
    @Environment(AppContainer.self) var container
    @State var cameraManager = CameraManager()
    @StateObject var quadTracker = LiveCardQuadTracker()
    @StateObject var devinAuto = LiveScannerDevinAutoPipeline()
    @ObservedObject var devinService = DevinCardExpertService.shared
    @State var showSuperAI = false
    @State var capturedPhotoToAssociate: UIImage? = nil
    @State var viewModel = ScannerViewModel()
    @State var selectedPhotos: [PhotosPickerItem] = []
    @State var showScanGuide = false
    @State var showConfirmation = false
    @State var showSealedSearch = false
    @State var showMultiCardLot = false
    @State var showPreGrading = false
    @State var showBrocante = false
    @State var showSetLockPicker = false
    @State var showRecentScans = false
    @State var showManualSearch = false
    @State var showSentPhotos = false
    @State var manualSearchQuery = ""
    @State var showBinderPageScanner = false
    @State var showAuthenticity = false
    @State var showLabelScan = false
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
    @State var suggestionLookup: ScannerSuggestionLookup? = nil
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

                            VStack(spacing: 8) {
                                scannerTopBar
                                scannerToolsRow
                                scannerBottomHUD
                            }
                            .padding(.bottom, KardsMetrics.dockClearance)
                            .kardsFlat()
                        }
                        .kardsFlat()
                    }
                }
            .navigationBarHidden(true)
            .kardsFlat()
            .task {
                let matcher = CardMatcherService(tcgdex: container.tcgdexService)
                devinAuto.resumePersistedQueue(tcgdex: container.tcgdexService)
                Task { await DevinCardExpertService.shared.refreshSessionStates() }
                viewModel.onHandsFreeAutoAdd = { card in
                    quickAddSuggestion(card, isAutomatic: true)
                }
                cameraManager.onSampleBuffer = { buffer in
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
            .kardsFlat()
            .onChange(of: validationStore?.lastAddedSerial ?? 0) { _, _ in
                if let message = validationStore?.lastAddedMessage { showToast(message) }
                refreshSuggestionLookup()
            }
            .onChange(of: container.scannerShutterSerial) { _, _ in sendFrameToDevinQueue() }
            .onChange(of: devinAuto.resultSerial) { _, _ in
                guard let res = devinAuto.latestResult, let store = validationStore else { return }
                let langUpper = res.language.uppercased()
                let category: SessionCategory = devinAuto.lastResultWasSealed
                    ? (langUpper == "JP" ? .sealedJP : .sealedFR)
                    : (langUpper == "JP" ? .cardsJP : .cardsFR)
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
            .kardsFlat()
            .onChange(of: viewModel.detectedQRItemUUID) { _, uuid in
                if let uuid, let item = fetchStockItem(id: uuid) {
                    expressSaleItem = item
                    viewModel.detectedQRItemUUID = nil
                }
            }
            .onChange(of: viewModel.topSuggestion, initial: true) { _, _ in refreshSuggestionLookup() }
            .onChange(of: container.activeWorkspace) { _, _ in refreshSuggestionLookup() }
            .onChange(of: viewModel.detectedParcelTracking) { _, tracking in
                if let tracking, !tracking.isEmpty {
                    let parcel = Parcel(trackingNumber: tracking, carrier: "Scan Bordereau", status: .shipped)
                    modelContext.insert(parcel)
                    KardsPersistence.save(modelContext)
                    showToast("Colis \(tracking) enregistré")
                    viewModel.detectedParcelTracking = nil
                }
            }
            .onChange(of: selectedPhotos) { _, items in
                guard !items.isEmpty else { return }
                guard DevinCardExpertService.shared.hasSavedDevinKey else {
                    showToast("Ajoute ta clé Devin dans Réglages → Connexion Devin.")
                    selectedPhotos = []
                    return
                }
                Task {
                    var sent = 0
                    for item in items {
                        guard let data = try? await item.loadTransferable(type: Data.self),
                              let uiImg = UIImage(data: data) else { continue }
                        devinAuto.enqueueToDevin(
                            image: uiImg,
                            ocrHint: viewModel.devinRoutingHint,
                            isSealed: viewModel.mode == .sealedEAN,
                            tcgdex: container.tcgdexService
                        )
                        sent += 1
                    }
                    selectedPhotos = []
                    showToast("\(sent) photo(s) envoyée(s) à Devin, \(LiveScannerDevinAutoPipeline.maxPhotosPerMessage) max par message")
                }
            }
            .kardsFlat()
            .alert("Comment marche le scanner", isPresented: $showScanGuide) {
                Button("Compris", role: .cancel) {}
            } message: {
                Text("1. Vise la carte.\n2. Touche le bouton central : Devin l'identifie, donne sa cote et l'ajoute au stock.\n3. Les photos partent par 6, ou 50 s après la première.\n\nCarte japonaise : choisis JP dans la langue. Produit scellé : passe en mode Scellé. Une photo déjà envoyée ne coûte aucun crédit.")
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
            .kardsFlat()
            .sheet(isPresented: $showSealedSearch) { SealedCatalogSearchView(initialEAN: viewModel.detectedEAN) }
            .sheet(isPresented: $showMultiCardLot) { MultiCardLotScanView() }
            .sheet(isPresented: $showPreGrading) { PreGradingOverlayView() }
            .sheet(isPresented: $showBrocante) { BrocanteHunterView() }
            .sheet(isPresented: $showSetLockPicker) { setLockSheet.kardsFlat() }
            .sheet(isPresented: $showRecentScans) { recentScansSheet.kardsFlat() }
            .sheet(isPresented: $showManualSearch) { manualCatalogSearchSheet.kardsFlat() }
            .sheet(isPresented: $showSentPhotos) { DevinSentPhotosSheet(pipeline: devinAuto, tcgdex: container.tcgdexService) }
            .sheet(isPresented: $showBinderPageScanner) { BinderPageScannerView() }
            .sheet(isPresented: $showAuthenticity) { AuthenticityInspectorView() }
            .sheet(isPresented: $showLabelScan) { KardsFeatureScreen(destination: .labelScanner) }
            .sheet(isPresented: $showAIPreGrading) { aiPreGradingSheet.kardsFlat() }
            .sheet(isPresented: $showAISetupSheet) { aiVisionSetupSheet.kardsFlat() }
            .sheet(item: $expressSaleItem) { QuickSaleSheet(item: $0) }
            .sheet(isPresented: $showLotBudgetSheet) {
                lotBudgetConfigSheet.kardsFlat()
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
