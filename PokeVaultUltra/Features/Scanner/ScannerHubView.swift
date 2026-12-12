import SwiftUI
import SwiftData
import PhotosUI
import AVFoundation
import AVKit

struct ScannerHubView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Query private var allItems: [StockItem]

    @State private var cameraManager = CameraManager()
    @State private var viewModel = ScannerViewModel()
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showScanGuide = false
    @State private var showConfirmation = false
    @State private var showSealedSearch = false
    @State private var showMultiCardLot = false
    @State private var showPreGrading = false
    @State private var showBrocante = false
    @State private var expressSaleItem: StockItem?
    @State private var feedbackToast: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if cameraManager.isRunning {
                    CameraPreviewRepresentable(session: cameraManager.session) {
                        if let best = viewModel.topSuggestion {
                            quickAddToInventory(best)
                        } else {
                            showConfirmation = true
                            Haptics.impact(.medium)
                        }
                    }
                    .ignoresSafeArea()
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "camera.viewfinder")
                            .font(.system(size: 48))
                            .foregroundStyle(PVTheme.accentPrimary)
                        Text(cameraManager.errorMessage ?? "Initialisation de la caméra 18 Pro…")
                            .font(PVTypography.body)
                            .foregroundStyle(.white.opacity(0.85))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                }

                // Alignment frame 63/88
                if viewModel.mode == .cardToInventory || viewModel.mode == .expressSale {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(
                            viewModel.isAligned ? PVTheme.positive : Color.white.opacity(0.65),
                            lineWidth: viewModel.isAligned ? 3.5 : 2.5
                        )
                        .aspectRatio(PVTheme.cardAspectRatio, contentMode: .fit)
                        .padding(.horizontal, 52)
                        .padding(.vertical, 128)
                        .animation(.easeInOut(duration: 0.16), value: viewModel.isAligned)
                }

                VStack(spacing: 10) {
                    // Top controls
                    HStack(spacing: 10) {
                        Button { cameraManager.toggleTorch() } label: {
                            Group {
                                if cameraManager.torchLevelStep == 1 {
                                    Text("30%").font(.system(size: 10, weight: .bold))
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
                            Text("\(viewModel.burstSessionCount) · \(viewModel.burstSessionValueEUR.formattedEUR())")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(PVTheme.positive.opacity(0.9))
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                        }

                        Toggle("Rafale", isOn: $viewModel.isBurstMode)
                            .toggleStyle(.button)
                            .tint(PVTheme.accentPrimary)
                            .font(.caption.bold())

                        Button { showScanGuide = true } label: {
                            Image(systemName: "info.circle")
                                .scannerControlStyle(active: false)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)

                    if let feedbackToast {
                        Text(feedbackToast)
                            .font(PVTypography.caption)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(PVTheme.positive.opacity(0.95))
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    Spacer()

                    // INSTANT SINGLE #1 SUGGESTION CARD (Zero modal wait!)
                    if let suggestion = viewModel.topSuggestion {
                        instantSuggestionCard(suggestion)
                            .padding(.horizontal, 14)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    // Status + quick action buttons
                    VStack(spacing: 10) {
                        if viewModel.topSuggestion == nil {
                            Text(viewModel.statusBanner)
                                .font(PVTypography.caption)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(.ultraThinMaterial)
                                .clipShape(Capsule())
                        }

                        HStack(spacing: 10) {
                            Button("Recherche ME/EV/SL") { showConfirmation = true }
                                .buttonStyle(.borderedProminent)
                                .tint(PVTheme.accentPrimary)
                            Button("Scellés") { showSealedSearch = true }
                                .buttonStyle(.bordered)
                                .tint(.white)
                            Button("Brocante") { showBrocante = true }
                                .buttonStyle(.bordered)
                                .tint(.orange)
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
                                            Image(systemName: m.icon).font(.system(size: 16))
                                            Text(m.rawValue).font(PVTypography.micro)
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .foregroundStyle(viewModel.mode == m ? .white : .white.opacity(0.7))
                                        .background(viewModel.mode == m ? PVTheme.accentPrimary : Color.black.opacity(0.55))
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
            .onDisappear { cameraManager.stop() }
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
            .alert("Scanner Pro (ME · EV · SL)", isPresented: $showScanGuide) {
                Button("Compris", role: .cancel) {}
            } message: {
                Text("Index local embarqué sur les 3 blocs (Méga-Évolution dont ME06 30 ans, Écarlate et Violet, Soleil et Lune). Utilise le flash 30% anti-reflet pour les sleeves.")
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
            .sheet(item: $expressSaleItem) { QuickSaleSheet(item: $0) }
        }
    }

    private func instantSuggestionCard(_ card: MatchedCardCandidate) -> some View {
        HStack(spacing: 12) {
            AsyncCachedImage(urlString: card.imageURL, localFilename: nil, fallbackText: card.name)
                .frame(width: 56, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(card.name)
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("\(card.setName)\(card.cardNumber.map { " · #\($0)" } ?? "")")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(1)

                HStack(spacing: 8) {
                    if card.estimatedEUR > 0 {
                        Text(card.estimatedEUR.formattedEUR())
                            .font(.caption.bold())
                            .foregroundStyle(PVTheme.positive)
                    } else {
                        Text("Cote en cours…")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    Text("\(Int(card.confidenceScore * 100))%")
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(PVTheme.accentPrimary.opacity(0.35))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                }
            }

            Spacer(minLength: 4)

            VStack(spacing: 6) {
                Button {
                    quickAddSuggestion(card)
                } label: {
                    Text("Ajouter")
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .foregroundStyle(.white)
                        .background(PVTheme.positive)
                        .clipShape(Capsule())
                }
                .buttonStyle(PVScaleButtonStyle())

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

    private func quickAddSuggestion(_ card: MatchedCardCandidate) {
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
            language: .fr,
            condition: viewModel.lastBurstCondition,
            variant: .normal,
            storageLocation: viewModel.lastBurstLocation,
            quantity: 1,
            purchasePriceUnit: 0,
            targetSalePriceUnit: card.estimatedEUR,
            marketQuoteUnit: card.estimatedEUR
        )
        modelContext.insert(item)
        try? modelContext.save()
        SpotlightIndexer.index(item: item)
        viewModel.burstSessionCount += 1
        viewModel.burstSessionValueEUR += card.estimatedEUR
        Haptics.notification(.success)
        showToast("+1 \(card.name) ajoutée au stock")
        viewModel.dismissSuggestion()
    }

    private func showToast(_ message: String) {
        withAnimation(PVTheme.snappySpring) {
            feedbackToast = message
        }
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            if feedbackToast == message {
                withAnimation(PVTheme.snappySpring) { feedbackToast = nil }
            }
        }
    }
}

private extension View {
    func scannerControlStyle(active: Bool) -> some View {
        self
            .foregroundStyle(active ? .black : .white)
            .frame(width: 38, height: 38)
            .background(active ? Color.yellow : Color.black.opacity(0.55))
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
