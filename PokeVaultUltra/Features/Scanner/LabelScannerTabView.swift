import SwiftUI
import SwiftData
import AVFoundation
import Vision
import CoreImage.CIFilterBuiltins
import PhotosUI
import UIKit

// MARK: - Persistent Label ↔ Card Link Model & Store

struct CardLabelLink: Codable, Identifiable, Equatable {
    let id: UUID
    let code: String
    let normalizedCode: String
    var stockItemId: UUID
    var cardName: String
    var linkedAt: Date
    var note: String
}

final class CardLabelLinkStore: ObservableObject {
    static let shared = CardLabelLinkStore()

    @Published private(set) var links: [CardLabelLink] = []

    private var storeURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("pokevault_card_labels.json")
    }

    init() {
        load()
    }

    nonisolated static func normalizeCode(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\n", with: " ")
            .uppercased()
    }

    nonisolated static func extractCardUUID(from raw: String) -> UUID? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = trimmed.range(of: "pokevault://card/", options: .caseInsensitive) {
            let uuidPart = String(trimmed[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return UUID(uuidString: uuidPart)
        }
        return UUID(uuidString: trimmed)
    }

    func load() {
        guard let data = try? Data(contentsOf: storeURL),
              let decoded = try? JSONDecoder().decode([CardLabelLink].self, from: data) else {
            links = []
            return
        }
        links = decoded.sorted { $0.linkedAt > $1.linkedAt }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(links) {
            try? data.write(to: storeURL, options: .atomic)
        }
    }

    func findLink(for rawCode: String) -> CardLabelLink? {
        let norm = Self.normalizeCode(rawCode)
        guard !norm.isEmpty else { return nil }
        return links.first { $0.normalizedCode == norm }
    }

    func findItem(for rawCode: String, in items: [StockItem]) -> StockItem? {
        let norm = Self.normalizeCode(rawCode)
        guard !norm.isEmpty else { return nil }

        if let link = findLink(for: norm),
           let matched = items.first(where: { $0.id == link.stockItemId }) {
            return matched
        }

        if let uuid = Self.extractCardUUID(from: rawCode),
           let matched = items.first(where: { $0.id == uuid }) {
            return matched
        }

        if let matched = items.first(where: {
            ($0.eanCode?.uppercased() == norm) || ($0.certNumber?.uppercased() == norm)
        }) {
            return matched
        }

        return nil
    }

    @discardableResult
    func link(code rawCode: String, to item: StockItem, note: String = "") -> CardLabelLink? {
        let trimmed = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        let norm = Self.normalizeCode(trimmed)
        guard !norm.isEmpty else { return nil }

        links.removeAll { $0.normalizedCode == norm }
        let entry = CardLabelLink(
            id: UUID(),
            code: trimmed,
            normalizedCode: norm,
            stockItemId: item.id,
            cardName: item.name,
            linkedAt: Date(),
            note: note
        )
        links.insert(entry, at: 0)
        persist()
        return entry
    }

    func unlink(code rawCode: String) {
        let norm = Self.normalizeCode(rawCode)
        links.removeAll { $0.normalizedCode == norm }
        persist()
    }

    func unlink(id: UUID) {
        links.removeAll { $0.id == id }
        persist()
    }

    func links(for itemId: UUID) -> [CardLabelLink] {
        links.filter { $0.stockItemId == itemId }
    }

    static func generateQRCodeImage(for text: String, size: CGFloat = 512) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let outputImage = filter.outputImage else { return nil }
        let scaleX = size / outputImage.extent.size.width
        let scaleY = size / outputImage.extent.size.height
        let transformed = outputImage.transformed(by: CGAffineTransform(scaleX: scaleX, y: scaleY))
        guard let cgImage = context.createCGImage(transformed, from: transformed.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

// MARK: - Live AVFoundation QR / Barcode Scanner View

struct LabelCameraScannerView: UIViewControllerRepresentable {
    @Binding var isTorchOn: Bool
    @Binding var isScanningPaused: Bool
    let onCodeDetected: (String) -> Void

    func makeUIViewController(context: Context) -> LabelScannerViewController {
        let vc = LabelScannerViewController()
        vc.onCodeDetected = onCodeDetected
        return vc
    }

    func updateUIViewController(_ uiViewController: LabelScannerViewController, context: Context) {
        uiViewController.setTorch(isTorchOn)
        uiViewController.setPaused(isScanningPaused)
    }
}

final class LabelScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCodeDetected: ((String) -> Void)?

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.pokevault.labelscanner.session")
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var isConfigured = false
    private var isPaused = false
    private var lastCode: String = ""
    private var lastDetectionDate: Date = .distantPast

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        configureSessionIfAuthorized()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        sessionQueue.async { [weak self] in
            guard let self, self.isConfigured, !self.session.isRunning else { return }
            self.session.startRunning()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    private func configureSessionIfAuthorized() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            setupCaptureSession()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                if granted {
                    DispatchQueue.main.async { self?.setupCaptureSession() }
                }
            }
        default:
            break
        }
    }

    private func setupCaptureSession() {
        sessionQueue.async { [weak self] in
            guard let self, !self.isConfigured else { return }
            self.session.beginConfiguration()
            self.session.sessionPreset = .high

            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: device),
                  self.session.canAddInput(input) else {
                self.session.commitConfiguration()
                return
            }
            self.session.addInput(input)

            let metadataOutput = AVCaptureMetadataOutput()
            if self.session.canAddOutput(metadataOutput) {
                self.session.addOutput(metadataOutput)
                metadataOutput.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
                let wanted: [AVMetadataObject.ObjectType] = [
                    .qr, .code128, .code39, .ean13, .ean8, .upce, .dataMatrix, .pdf417
                ]
                metadataOutput.metadataObjectTypes = wanted.filter {
                    metadataOutput.availableMetadataObjectTypes.contains($0)
                }
            }

            self.session.commitConfiguration()
            self.isConfigured = true

            DispatchQueue.main.async {
                let preview = AVCaptureVideoPreviewLayer(session: self.session)
                preview.videoGravity = .resizeAspectFill
                preview.frame = self.view.bounds
                self.view.layer.insertSublayer(preview, at: 0)
                self.previewLayer = preview
            }

            self.session.startRunning()
        }
    }

    func setTorch(_ on: Bool) {
        sessionQueue.async {
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  device.hasTorch else { return }
            try? device.lockForConfiguration()
            if on {
                try? device.setTorchModeOn(level: 0.7)
            } else {
                device.torchMode = .off
            }
            device.unlockForConfiguration()
        }
    }

    func setPaused(_ paused: Bool) {
        isPaused = paused
    }

    func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard !isPaused else { return }
        guard let readable = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = readable.stringValue,
              !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        let now = Date()
        if value == lastCode && now.timeIntervalSince(lastDetectionDate) < 2.2 {
            return
        }
        lastCode = value
        lastDetectionDate = now
        onCodeDetected?(value)
    }
}

// MARK: - Main Label Scanner Tab View

struct LabelScannerTabView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \StockItem.updatedAt, order: .reverse) private var allItems: [StockItem]

    @StateObject private var labelStore = CardLabelLinkStore.shared
    @StateObject private var galleryStore = VaultPhotoGalleryStore.shared

    enum SubTab: String, CaseIterable {
        case scanner = "Scanner"
        case linked = "Étiquettes liées"
    }

    @State private var activeSubTab: SubTab = .scanner
    @State private var isTorchOn = false
    @State private var manualCodeInput = ""
    @State private var scannedCode: String? = nil
    @State private var matchedItem: StockItem? = nil
    @State private var showLinkPickerSheet = false
    @State private var showMatchedCardPhotosSheet = false
    @State private var showOCRCamera = false
    @State private var searchLinksQuery = ""
    @State private var toastMessage: String? = nil

    private var isCameraPaused: Bool {
        activeSubTab != .scanner || showLinkPickerSheet || showMatchedCardPhotosSheet || showOCRCamera
    }

    private var filteredLinks: [CardLabelLink] {
        let q = searchLinksQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return labelStore.links }
        return labelStore.links.filter {
            $0.code.lowercased().contains(q) || $0.cardName.lowercased().contains(q)
        }
    }

    var body: some View {
        ZStack {
            KardsTokens.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                // Sub-mode switcher
                Picker("Mode", selection: $activeSubTab) {
                    Text("📷 Scanner").tag(SubTab.scanner)
                    Text("🏷️ Liées (\(labelStore.links.count))").tag(SubTab.linked)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 10)

                if activeSubTab == .scanner {
                    scannerContent
                } else {
                    linkedLabelsListContent
                }
            }

            if let toast = toastMessage {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.caption.bold())
                        .foregroundStyle(KardsTokens.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(KardsTokens.accent().opacity(0.95), in: Capsule())
                        .padding(.bottom, 24)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            isTorchOn = false
        }
        .sheet(isPresented: $showMatchedCardPhotosSheet) {
            if let item = matchedItem {
                LabelLinkedCardPhotosSheet(
                    item: item,
                    scannedCode: scannedCode ?? labelStore.links(for: item.id).first?.code ?? "",
                    onRelinkOtherCard: {
                        showMatchedCardPhotosSheet = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            showLinkPickerSheet = true
                        }
                    }
                )
            }
        }
        .sheet(isPresented: $showLinkPickerSheet) {
            if let code = scannedCode {
                LabelToCardLinkPickerSheet(
                    scannedCode: code,
                    allItems: allItems,
                    onCardLinked: { item in
                        labelStore.link(code: code, to: item)
                        matchedItem = item
                        Haptics.notification(.success)
                        showLinkPickerSheet = false
                        showToast("Étiquette \(code) reliée à \(item.name)")
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            showMatchedCardPhotosSheet = true
                        }
                    }
                )
            }
        }
        .fullScreenCover(isPresented: $showOCRCamera) {
            NativeCameraCaptureView(sourceType: .camera) { image in
                recognizeLabelText(from: image)
            }
            .ignoresSafeArea()
        }
    }

    // MARK: - Scanner View

    private var scannerContent: some View {
        VStack(spacing: 12) {
            ZStack {
                LabelCameraScannerView(
                    isTorchOn: $isTorchOn,
                    isScanningPaused: .constant(isCameraPaused)
                ) { detected in
                    handleDetectedCode(detected)
                }
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                // Reticle frame for label / QR / barcode
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(KardsTokens.accent(), lineWidth: 3)
                    .frame(width: 240, height: 150)
                    .overlay(alignment: .bottom) {
                        Text("Vise le QR ou code-barres de l'étiquette")
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.black.opacity(0.65), in: Capsule())
                            .offset(y: 34)
                    }

                // Top overlay controls
                VStack {
                    HStack {
                        Button {
                            isTorchOn.toggle()
                            Haptics.selection()
                        } label: {
                            Label(isTorchOn ? "Torche ON" : "Torche", systemImage: isTorchOn ? "bolt.fill" : "bolt.slash.fill")
                                .font(.caption.bold())
                                .foregroundStyle(isTorchOn ? .black : .white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(isTorchOn ? KardsTokens.warning : Color.black.opacity(0.65), in: Capsule())
                        }

                        Spacer()

                        Button {
                            showOCRCamera = true
                            Haptics.impact(.light)
                        } label: {
                            Label("Lire texte (OCR)", systemImage: "text.viewfinder")
                                .font(.caption.bold())
                                .foregroundStyle(KardsTokens.onAccent)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(KardsTokens.accent().opacity(0.88), in: Capsule())
                        }
                    }
                    .padding(12)
                    Spacer()
                }
            }
            .frame(maxHeight: 360)
            .padding(.horizontal, 16)

            // Manual label input bar (also supports typed SKU / printed sticker codes)
            HStack(spacing: 8) {
                Image(systemName: "tag.fill")
                    .foregroundStyle(KardsTokens.accent())
                TextField("Code étiquette manuel (ex: PV-042, A12…)", text: $manualCodeInput)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { submitManualCode() }
                if !manualCodeInput.isEmpty {
                    Button {
                        submitManualCode()
                    } label: {
                        Text("Valider")
                            .font(.caption.bold())
                            .foregroundStyle(KardsTokens.onAccent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(KardsTokens.accent(), in: Capsule())
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.horizontal, 16)

            // Last scanned quick card banner
            if let item = matchedItem {
                let photoCount = photosForItem(item).count
                Button {
                    showMatchedCardPhotosSheet = true
                } label: {
                    HStack(spacing: 12) {
                        CardPhotoThumbnailView(item: item, size: 52)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(item.name)
                                    .font(.subheadline.bold())
                                    .foregroundStyle(KardsTokens.text)
                                    .lineLimit(1)
                                if let code = scannedCode {
                                    Text(code)
                                        .font(.caption2.bold())
                                        .foregroundStyle(KardsTokens.accent())
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(KardsTokens.accent().opacity(0.15), in: Capsule())
                                }
                            }
                            Text("\(item.setName) • \(photoCount) photo\(photoCount > 1 ? "s" : "") liée\(photoCount > 1 ? "s" : "")")
                                .font(.caption)
                                .foregroundStyle(KardsTokens.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Label("Photos", systemImage: "photo.on.rectangle.angled")
                            .font(.caption.bold())
                            .foregroundStyle(KardsTokens.onAccent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(KardsTokens.gain, in: Capsule())
                    }
                    .padding(12)
                    .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(KardsTokens.gain.opacity(0.45), lineWidth: 1.5)
                    )
                }
                .padding(.horizontal, 16)
            } else {
                HStack(spacing: 10) {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.title3)
                        .foregroundStyle(KardsTokens.accent())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Flux 1-tap Étiquette → Carte → Photos")
                            .font(.caption.bold())
                            .foregroundStyle(KardsTokens.text)
                        Text("Scanne une étiquette neuve pour la relier à une carte, ou une étiquette déjà liée pour ouvrir instantanément ses photos.")
                            .font(.caption2)
                            .foregroundStyle(KardsTokens.textSecondary)
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 16)
            }

            Spacer(minLength: 8)
        }
    }

    // MARK: - Linked Labels List

    private var linkedLabelsListContent: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(KardsTokens.textSecondary)
                TextField("Rechercher une étiquette ou une carte…", text: $searchLinksQuery)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.horizontal, 16)

            if filteredLinks.isEmpty {
                ContentUnavailableView(
                    "Aucune étiquette liée",
                    systemImage: "tag.slash",
                    description: Text("Scanne une étiquette QR/code-barres ou saisis un code pour la relier à une carte et ses photos.")
                )
            } else {
                List {
                    Group {
                    ForEach(filteredLinks) { link in
                        let item = allItems.first(where: { $0.id == link.stockItemId })
                        let count = item.map { photosForItem($0).count } ?? 0
                        Button {
                            scannedCode = link.code
                            if let item {
                                matchedItem = item
                                showMatchedCardPhotosSheet = true
                            } else {
                                showLinkPickerSheet = true
                            }
                        } label: {
                            HStack(spacing: 12) {
                                if let item {
                                    CardPhotoThumbnailView(item: item, size: 46)
                                } else {
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(KardsTokens.surface)
                                        .frame(width: 46, height: 62)
                                        .overlay(Image(systemName: "tag").foregroundStyle(KardsTokens.textSecondary))
                                }

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(link.code)
                                        .font(.caption.bold())
                                        .foregroundStyle(KardsTokens.accent())
                                    Text(item?.name ?? link.cardName)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(KardsTokens.text)
                                        .lineLimit(1)
                                    Text("\(count) photo\(count > 1 ? "s" : "") • \(link.linkedAt.formatted(date: .abbreviated, time: .omitted))")
                                        .font(.caption2)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "photo.stack")
                                    .foregroundStyle(count > 0 ? KardsTokens.gain : KardsTokens.textSecondary)
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                labelStore.unlink(id: link.id)
                                Haptics.impact(.light)
                            } label: {
                                Label("Dissocier", systemImage: "trash")
                            }
                        }
                    }
                }
                    .listRowBackground(KardsTokens.surface)
                }
                .kardsListStyle()
                .listStyle(.plain)
            }
        }
    }

    // MARK: - Actions

    private func submitManualCode() {
        let code = manualCodeInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return }
        manualCodeInput = ""
        handleDetectedCode(code)
    }

    private func handleDetectedCode(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        scannedCode = trimmed

        if let item = labelStore.findItem(for: trimmed, in: allItems) {
            matchedItem = item
            Haptics.notification(.success)
            showMatchedCardPhotosSheet = true
        } else {
            matchedItem = nil
            Haptics.impact(.medium)
            showLinkPickerSheet = true
        }
    }

    private func recognizeLabelText(from image: UIImage) {
        guard let cgImage = image.cgImage else { return }
        let request = VNRecognizeTextRequest { req, _ in
            let observations = (req.results as? [VNRecognizedTextObservation]) ?? []
            let lines = observations.compactMap { $0.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let candidate = lines.first(where: { $0.count >= 2 && $0.count <= 32 }) ?? lines.first ?? ""
            DispatchQueue.main.async {
                if !candidate.isEmpty {
                    handleDetectedCode(candidate)
                } else {
                    showToast("Aucun texte d'étiquette lisible détecté")
                }
            }
        }
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        DispatchQueue.global(qos: .userInitiated).async {
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try? handler.perform([request])
        }
    }

    private func photosForItem(_ item: StockItem) -> [String] {
        var filenames: [String] = []
        if let local = item.localImageFilename, !local.isEmpty {
            filenames.append(local)
        }
        for p in galleryStore.photos where p.linkedStockItemId == item.id {
            if !filenames.contains(p.filename) {
                filenames.append(p.filename)
            }
        }
        return filenames
    }

    private func showToast(_ msg: String) {
        KardsMotion.animate { toastMessage = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            KardsMotion.animate {
                if toastMessage == msg { toastMessage = nil }
            }
        }
    }
}

// MARK: - Helper Thumbnail

struct CardPhotoThumbnailView: View {
    let item: StockItem
    let size: CGFloat
    @State private var localUIImage: UIImage? = nil

    var body: some View {
        Group {
            if let ui = localUIImage {
                Image(uiImage: ui)
                    .resizable()
                    .scaledToFill()
            } else if let urlStr = item.imageURLString, let url = URL(string: urlStr) {
                AsyncImage(url: url) { phase in
                    if let img = phase.image {
                        img.resizable().scaledToFill()
                    } else {
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size * 1.38)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .task(id: item.localImageFilename) {
            if let fname = item.localImageFilename {
                localUIImage = await ImageCacheManager.shared.loadLocalImage(filename: fname)
            } else {
                localUIImage = nil
            }
        }
    }

    private var placeholder: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(KardsTokens.canvas)
            .overlay(Image(systemName: "photo").foregroundStyle(KardsTokens.textSecondary))
    }
}

// MARK: - Sheet 1: Link New Scanned Label to a Card

struct LabelToCardLinkPickerSheet: View {
    let scannedCode: String
    let allItems: [StockItem]
    let onCardLinked: (StockItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filteredItems: [StockItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return allItems }
        return allItems.filter {
            $0.name.lowercased().contains(q) ||
            $0.setName.lowercased().contains(q) ||
            ($0.cardNumber?.lowercased().contains(q) ?? false) ||
            $0.storageLocation.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "tag.fill")
                        .font(.title3)
                        .foregroundStyle(KardsTokens.accent())
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Nouvelle étiquette détectée")
                            .font(.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                        Text(scannedCode)
                            .font(.headline.monospaced())
                            .foregroundStyle(KardsTokens.text)
                    }
                    Spacer()
                }
                .padding(14)
                .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 16)

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(KardsTokens.textSecondary)
                    TextField("Choisir la carte à relier (nom, set, n°)…", text: $query)
                        .autocorrectionDisabled()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.horizontal, 16)

                List(filteredItems, id: \.id) { item in
                    Group {
                    Button {
                        onCardLinked(item)
                    } label: {
                        HStack(spacing: 12) {
                            CardPhotoThumbnailView(item: item, size: 44)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name)
                                    .font(.subheadline.bold())
                                    .foregroundStyle(KardsTokens.text)
                                Text("\(item.setName) \(item.cardNumber ?? "") • \(item.condition.label)")
                                    .font(.caption)
                                    .foregroundStyle(KardsTokens.textSecondary)
                                HStack(spacing: 6) {
                                    Text(item.isPersonal ? "Perso" : "Pro")
                                        .font(.caption2.bold())
                                        .foregroundStyle(item.isPersonal ? KardsTokens.info : KardsTokens.accent())
                                    if !item.storageLocation.isEmpty {
                                        Text("• \(item.storageLocation)")
                                            .font(.caption2)
                                            .foregroundStyle(KardsTokens.textSecondary)
                                    }
                                }
                            }
                            Spacer()
                            Image(systemName: "link.badge.plus")
                                .foregroundStyle(KardsTokens.accent())
                        }
                    }
                }
                    .listRowBackground(KardsTokens.surface)
                }
                .kardsListStyle()
                .listStyle(.plain)
            }
            .navigationTitle("Relier une étiquette")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Sheet 2: Linked Card → Direct Photos Hub

struct LabelLinkedCardPhotosSheet: View {
    let item: StockItem
    let scannedCode: String
    let onRelinkOtherCard: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @StateObject private var galleryStore = VaultPhotoGalleryStore.shared
    @StateObject private var labelStore = CardLabelLinkStore.shared

    @State private var loadedImages: [(filename: String, image: UIImage)] = []
    @State private var selectedPhotoIndex: Int = 0
    @State private var showCameraCapture = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showShareSheet = false
    @State private var showCardDetail = false
    @State private var showQRSticker = false

    private var allPhotoFilenames: [String] {
        var list: [String] = []
        if let main = item.localImageFilename, !main.isEmpty {
            list.append(main)
        }
        for photo in galleryStore.photos where photo.linkedStockItemId == item.id {
            if !list.contains(photo.filename) {
                list.append(photo.filename)
            }
        }
        return list
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Header card summary + label badge
                    HStack(spacing: 12) {
                        CardPhotoThumbnailView(item: item, size: 58)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Label(scannedCode, systemImage: "tag.fill")
                                    .font(.caption2.bold())
                                    .foregroundStyle(KardsTokens.accent())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(KardsTokens.accent().opacity(0.15), in: Capsule())

                                Text(item.isPersonal ? "Perso" : "Pro")
                                    .font(.caption2.bold())
                                    .foregroundStyle(item.isPersonal ? KardsTokens.info : KardsTokens.gain)
                            }
                            Text(item.name)
                                .font(.headline)
                                .foregroundStyle(KardsTokens.text)
                            Text("\(item.setName) \(item.cardNumber ?? "") • \(item.condition.label) • \(String(format: "%.2f €", item.effectiveValuationUnit))")
                                .font(.caption)
                                .foregroundStyle(KardsTokens.textSecondary)
                        }
                        Spacer()
                    }
                    .padding(14)
                    .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    // Direct Photos Carousel
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Photos liées (\(loadedImages.count))")
                                .font(.subheadline.bold())
                            Spacer()
                            if !loadedImages.isEmpty {
                                Button {
                                    showShareSheet = true
                                } label: {
                                    Label("Partager", systemImage: "square.and.arrow.up")
                                        .font(.caption.bold())
                                }
                            }
                        }

                        if loadedImages.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "camera.on.rectangle")
                                    .font(.largeTitle)
                                    .foregroundStyle(KardsTokens.textSecondary)
                                Text("Aucune photo locale associée à cette carte")
                                    .font(.subheadline)
                                    .foregroundStyle(KardsTokens.textSecondary)
                                Button {
                                    showCameraCapture = true
                                } label: {
                                    Label("Prendre la 1ʳᵉ photo maintenant", systemImage: "camera.fill")
                                        .font(.subheadline.bold())
                                        .foregroundStyle(KardsTokens.onAccent)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(KardsTokens.accent(), in: Capsule())
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 28)
                            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        } else {
                            TabView(selection: $selectedPhotoIndex) {
                                ForEach(Array(loadedImages.enumerated()), id: \.offset) { idx, entry in
                                    Image(uiImage: entry.image)
                                        .resizable()
                                        .scaledToFit()
                                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                        .padding(.horizontal, 4)
                                        .tag(idx)
                                }
                            }
                            .tabViewStyle(.page(indexDisplayMode: .automatic))
                            .frame(height: 320)
                            .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }

                        // Quick Photo Actions
                        HStack(spacing: 10) {
                            Button {
                                showCameraCapture = true
                            } label: {
                                Label("Prendre photo", systemImage: "camera.fill")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .foregroundStyle(KardsTokens.onAccent)
                            }

                            PhotosPicker(selection: $pickerItems, maxSelectionCount: 6, matching: .images) {
                                Label("Importer Photos", systemImage: "photo.badge.plus")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .foregroundStyle(KardsTokens.text)
                            }
                        }
                    }

                    // Direct Vinted + Card Detail + QR Sticker Actions
                    VStack(spacing: 10) {
                        Button {
                            QoLClipboardHelper.launchDirectInVintedApp(item: item)
                            Haptics.notification(.success)
                        } label: {
                            Label("Ouvrir direct dans Vinted (texte + photo prêts)", systemImage: "arrow.up.forward.app.fill")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(KardsTokens.info, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(.white)
                        }

                        HStack(spacing: 10) {
                            Button {
                                showCardDetail = true
                            } label: {
                                Label("Fiche complète", systemImage: "doc.text.magnifyingglass")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .foregroundStyle(KardsTokens.text)
                            }

                            Button {
                                showQRSticker = true
                            } label: {
                                Label("QR Étiquette", systemImage: "qrcode")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .foregroundStyle(KardsTokens.text)
                            }
                        }

                        HStack(spacing: 10) {
                            Button {
                                onRelinkOtherCard()
                            } label: {
                                Label("Changer la carte liée", systemImage: "arrow.triangle.2.circlepath")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .foregroundStyle(KardsTokens.accent())
                            }

                            Button(role: .destructive) {
                                labelStore.unlink(code: scannedCode)
                                Haptics.impact(.light)
                                dismiss()
                            } label: {
                                Label("Dissocier", systemImage: "link.badge.minus")
                                    .font(.caption.bold())
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(KardsTokens.loss.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .foregroundStyle(KardsTokens.loss)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .navigationTitle("Photos de l'étiquette")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .task(id: allPhotoFilenames) {
                await reloadPhotos()
            }
            .fullScreenCover(isPresented: $showCameraCapture) {
                NativeCameraCaptureView(sourceType: .camera) { image in
                    Task {
                        if let saved = await galleryStore.addPhoto(image, linkedItem: item, note: "Étiquette \(scannedCode)") {
                            if item.localImageFilename == nil || item.localImageFilename?.isEmpty == true {
                                item.localImageFilename = saved.filename
                                item.updatedAt = Date()
                                try? modelContext.save()
                            }
                            Haptics.notification(.success)
                            await reloadPhotos()
                        }
                    }
                }
                .ignoresSafeArea()
            }
            .onChange(of: pickerItems) { _, newItems in
                guard !newItems.isEmpty else { return }
                Task {
                    for p in newItems {
                        if let data = try? await p.loadTransferable(type: Data.self),
                           let ui = UIImage(data: data) {
                            if let saved = await galleryStore.addPhoto(ui, linkedItem: item, note: "Étiquette \(scannedCode)"),
                               (item.localImageFilename == nil || item.localImageFilename?.isEmpty == true) {
                                item.localImageFilename = saved.filename
                                item.updatedAt = Date()
                                try? modelContext.save()
                            }
                        }
                    }
                    pickerItems = []
                    Haptics.notification(.success)
                    await reloadPhotos()
                }
            }
            .sheet(isPresented: $showShareSheet) {
                ShareSheet(activityItems: loadedImages.map { $0.image })
            }
            .sheet(isPresented: $showCardDetail) {
                NavigationStack {
                    ItemDetailView(item: item)
                }
            }
            .sheet(isPresented: $showQRSticker) {
                LabelQRStickerSheet(code: scannedCode, cardName: item.name)
            }
        }
    }

    @MainActor
    private func reloadPhotos() async {
        var result: [(String, UIImage)] = []
        for fname in allPhotoFilenames {
            if let img = await ImageCacheManager.shared.loadLocalImage(filename: fname) {
                result.append((fname, img))
            }
        }
        loadedImages = result
    }
}

// MARK: - Printable QR Sticker Sheet

struct LabelQRStickerSheet: View {
    let code: String
    let cardName: String
    @Environment(\.dismiss) private var dismiss
    @State private var showShare = false

    private var qrImage: UIImage? {
        CardLabelLinkStore.generateQRCodeImage(for: code)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                if let qr = qrImage {
                    Image(uiImage: qr)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 220, height: 220)
                        .padding(16)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }

                Text(code)
                    .font(.title3.monospaced().bold())
                Text(cardName)
                    .font(.subheadline)
                    .foregroundStyle(KardsTokens.textSecondary)

                if let qr = qrImage {
                    Button {
                        showShare = true
                    } label: {
                        Label("Imprimer / Partager l'étiquette QR", systemImage: "printer.fill")
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .foregroundStyle(KardsTokens.onAccent)
                    }
                    .padding(.horizontal, 24)
                    .sheet(isPresented: $showShare) {
                        ShareSheet(activityItems: [qr])
                    }
                }
            }
            .padding()
            .navigationTitle("Étiquette QR")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}
