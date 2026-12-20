import SwiftUI
import SwiftData
import AVFoundation
import Vision
import CoreImage.CIFilterBuiltins
import PhotosUI
import UIKit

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
