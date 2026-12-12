import SwiftUI
import SwiftData
import PhotosUI
import AVFoundation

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
    @State private var parcelToast: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if cameraManager.isRunning {
                    CameraPreviewRepresentable(session: cameraManager.session)
                        .ignoresSafeArea()
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "camera.viewfinder")
                            .font(.system(size: 48))
                            .foregroundStyle(PVTheme.accentPrimary)
                        Text(cameraManager.errorMessage ?? "Initialisation de la caméra…")
                            .font(PVTypography.body)
                            .foregroundStyle(.white.opacity(0.85))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }
                }

                // Alignment frame 63/88
                if viewModel.mode == .cardToInventory || viewModel.mode == .expressSale {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(viewModel.isAligned ? PVTheme.positive : Color.white.opacity(0.7), lineWidth: 3)
                        .aspectRatio(PVTheme.cardAspectRatio, contentMode: .fit)
                        .padding(.horizontal, 52)
                        .padding(.vertical, 120)
                        .animation(.easeInOut(duration: 0.2), value: viewModel.isAligned)
                }

                VStack {
                    // Top controls
                    HStack(spacing: 12) {
                        Button { cameraManager.toggleTorch() } label: {
                            Image(systemName: cameraManager.isTorchOn ? "bolt.fill" : "bolt.slash.fill")
                                .scannerControlStyle()
                        }
                        Button { cameraManager.toggleZoom() } label: {
                            Text(cameraManager.zoomFactor > 1.5 ? "2×" : "1×")
                                .font(.caption.bold())
                                .scannerControlStyle()
                        }
                        PhotosPicker(selection: $selectedPhoto, matching: .images) {
                            Image(systemName: "photo.on.rectangle")
                                .scannerControlStyle()
                        }
                        Spacer()
                        Toggle("Rafale", isOn: $viewModel.isBurstMode)
                            .toggleStyle(.button)
                            .tint(PVTheme.accentPrimary)
                            .font(.caption.bold())
                        Button { showScanGuide = true } label: {
                            Image(systemName: "info.circle")
                                .scannerControlStyle()
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)

                    if let parcelToast {
                        Text(parcelToast)
                            .font(PVTypography.caption)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(PVTheme.positive.opacity(0.9))
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }

                    Spacer()

                    // Status + quick action buttons
                    VStack(spacing: 10) {
                        Text(viewModel.statusBanner)
                            .font(PVTypography.caption)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())

                        HStack(spacing: 10) {
                            Button("Recherche assistée") { showConfirmation = true }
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
            .onChange(of: viewModel.matchedCandidates.count) { _, newCount in
                if newCount > 0 { showConfirmation = true }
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
                    parcelToast = "Colis \(tracking) enregistré"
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
                        await viewModel.processCGImage(cg, matcher: matcher, sealedService: container.sealedCatalogService)
                    }
                }
            }
            .alert("Conseil de scan optimal", isPresented: $showScanGuide) {
                Button("Compris", role: .cancel) {}
            } message: {
                Text("Pose ta carte à plat, sur un fond uni et contrasté, avec une lumière naturelle sans reflet.")
            }
            .sheet(isPresented: $showConfirmation) {
                ScanConfirmationSheet(
                    candidates: viewModel.matchedCandidates,
                    defaultLocation: viewModel.lastBurstLocation,
                    defaultCondition: viewModel.lastBurstCondition
                ) { savedLocation, savedCondition in
                    viewModel.lastBurstLocation = savedLocation
                    viewModel.lastBurstCondition = savedCondition
                    viewModel.matchedCandidates = []
                }
            }
            .sheet(isPresented: $showSealedSearch) { SealedCatalogSearchView(initialEAN: viewModel.detectedEAN) }
            .sheet(isPresented: $showMultiCardLot) { MultiCardLotScanView() }
            .sheet(isPresented: $showPreGrading) { PreGradingOverlayView() }
            .sheet(isPresented: $showBrocante) { BrocanteHunterView() }
            .sheet(item: $expressSaleItem) { QuickSaleSheet(item: $0) }
        }
    }
}

private extension View {
    func scannerControlStyle() -> some View {
        self
            .foregroundStyle(.white)
            .frame(width: 38, height: 38)
            .background(Color.black.opacity(0.55))
            .clipShape(Circle())
    }
}

private struct CameraPreviewRepresentable: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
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
