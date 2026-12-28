import SwiftUI
import UIKit

/// Centralized QoL Preferences, Clipboard Templates, Image Crop/Watermark, Undo Toast & Live History (0 € native)
enum QoLPreferences {
    static let defaults = UserDefaults.standard

    static var autoTargetPriceEnabled: Bool {
        get { defaults.object(forKey: "qol.autoTargetPrice") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "qol.autoTargetPrice") }
    }

    /// Live scanner: add a recognized card to the stock without tapping (ON by default).
    static var scannerAutoAdd: Bool {
        get { defaults.object(forKey: "qol.scannerAutoAdd.v1") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "qol.scannerAutoAdd.v1") }
    }

    /// Mini-Deck: auto-validate high-confidence Devin results after 2 s (ON by default).
    static var miniDeckAutoAdd: Bool {
        get { defaults.object(forKey: "qol.miniDeckAutoAdd.v1") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "qol.miniDeckAutoAdd.v1") }
    }

    /// Minimum recognition confidence for hands-free auto-add (0.80 / 0.88 / 0.95).
    static var autoAddThreshold: Double {
        get { defaults.object(forKey: "qol.autoAddThreshold.v1") as? Double ?? 0.88 }
        set { defaults.set(newValue, forKey: "qol.autoAddThreshold.v1") }
    }

    /// How long the app waits for a Devin answer (60 / 150 / 300 s).
    /// Extra strong haptic when a recognized card is worth at least this amount (0 = off).
    static var valueHapticEUR: Double {
        get { defaults.object(forKey: "qol.valueHapticEUR.v1") as? Double ?? 50 }
        set { defaults.set(newValue, forKey: "qol.valueHapticEUR.v1") }
    }

    /// Discreet sound on each automatic add (off by default).
    static var scanSoundEnabled: Bool {
        get { defaults.bool(forKey: "qol.scanSound.v1") }
        set { defaults.set(newValue, forKey: "qol.scanSound.v1") }
    }

    /// Turns the torch on at 30 % when the camera reports low light.
    static var autoTorchEnabled: Bool {
        get { defaults.object(forKey: "qol.autoTorch.v1") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "qol.autoTorch.v1") }
    }

    static var scannerZoom: Double {
        get { defaults.object(forKey: "qol.scannerZoom.v1") as? Double ?? 1.0 }
        set { defaults.set(newValue, forKey: "qol.scannerZoom.v1") }
    }

    static var devinTimeoutSeconds: Double {
        get { defaults.object(forKey: "pv.devin.timeoutSeconds.v1") as? Double ?? 150 }
        set { defaults.set(newValue, forKey: "pv.devin.timeoutSeconds.v1") }
    }

    static var autoTargetMarkupPercent: Double {
        get { defaults.object(forKey: "qol.autoTargetMarkup") as? Double ?? 5.0 }
        set { defaults.set(newValue, forKey: "qol.autoTargetMarkup") }
    }

    static var lastStorageLocation: String {
        get { defaults.string(forKey: "qol.lastStorageLocation") ?? "Classeur B1" }
        set { defaults.set(newValue, forKey: "qol.lastStorageLocation") }
    }

    static var watermarkHandle: String {
        get { defaults.string(forKey: "qol.watermarkHandle") ?? "" }
        set { defaults.set(newValue, forKey: "qol.watermarkHandle") }
    }

    static var watermarkEnabled: Bool {
        get { defaults.bool(forKey: "qol.watermarkEnabled") }
        set { defaults.set(newValue, forKey: "qol.watermarkEnabled") }
    }

    static var autoCrop63x88Enabled: Bool {
        get { defaults.object(forKey: "qol.autoCrop63x88") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "qol.autoCrop63x88") }
    }

    static var oneHandedBottomControls: Bool {
        get { defaults.bool(forKey: "qol.oneHandedBottom") }
        set { defaults.set(newValue, forKey: "qol.oneHandedBottom") }
    }

    static var lastBackupTimestamp: TimeInterval {
        get { defaults.double(forKey: "qol.lastBackupTs") }
        set { defaults.set(newValue, forKey: "qol.lastBackupTs") }
    }

    static func markBackupCompleted() {
        lastBackupTimestamp = Date().timeIntervalSince1970
    }

    /// #27 Weekly backup reminder (> 7 days since last JSON or AES-256 backup)
    static var needsWeeklyBackupReminder: Bool {
        let last = lastBackupTimestamp
        guard last > 0 else { return true }
        return (Date().timeIntervalSince1970 - last) >= (7 * 86400)
    }

    /// #3 Auto-target sale price: Quote × (1 + markup%) rounded psychologically to .90 € (or .50 € under 5 €)
    static func autoTargetPrice(from marketQuoteEUR: Double, markupPercent: Double? = nil) -> Double {
        guard marketQuoteEUR > 0 else { return 0 }
        let m = markupPercent ?? autoTargetMarkupPercent
        let raw = marketQuoteEUR * (1.0 + m / 100.0)
        if raw < 5.0 {
            return max(1.0, (raw * 2.0).rounded() / 2.0)
        }
        return max(1.90, floor(raw) + 0.90)
    }
}

/// #13 & #16 1-Tap Clipboard Templates (Vinted Listing + Shipped Buyer Message)
enum QoLClipboardHelper {
    static func vintedListingText(for item: StockItem) -> String {
        let num = item.cardNumber.map { " #\($0)" } ?? ""
        let price = item.effectiveSalePriceUnit > 0 ? item.effectiveSalePriceUnit : QoLPreferences.autoTargetPrice(from: item.marketQuoteUnit)
        let title = "Carte Pokémon \(item.name)\(num) - \(item.setName) (\(item.language.shortCode)) - \(item.condition.code)"
        return """
        \(title)

        • Carte originale 100 % authentique
        • Extension : \(item.setName)\(num)
        • Langue : \(item.language.shortCode) · État : \(item.condition.label)
        • Variante : \(item.variant.rawValue)
        • Envoi ultra-protégé : sleeve + toploader + carton rigide + enveloppe bulle sous 24h
        • Prix : \(price.formattedEUR())

        #pokemon #cartepokemon #tcg #ultrarare #\(item.setName.replacingOccurrences(of: " ", with: "").lowercased())
        """
    }

    static func buyerShippedMessage(buyerName: String, trackingNumber: String) -> String {
        let greeting = buyerName.isEmpty ? "Bonjour" : "Bonjour \(buyerName)"
        let trackingLine = trackingNumber.isEmpty
            ? "Ton colis vient d'être déposé et protégé sous sleeve + toploader + carton rigide."
            : "Ton colis vient d'être posté (n° de suivi : \(trackingNumber)), protégé sous sleeve + toploader + carton rigide."
        return """
        \(greeting) !
        \(trackingLine)
        Photo preuve de préparation enregistrée. Bonne réception !
        """
    }

    /// Direct launch into the native Vinted iOS app:
    /// 1. Copies ready-to-paste title + description + hashtags + price to clipboard
    /// 2. Saves the card's real photo to iOS Photos (so it's #1 in Vinted's photo picker)
    /// 3. Opens `vinted://items/new` (native Vinted app) with fallback to `https://www.vinted.fr/items/new`
    @MainActor
    static func launchDirectInVintedApp(item: StockItem, editedText: String? = nil) {
        UIPasteboard.general.string = editedText ?? vintedListingText(for: item)
        if let local = item.localImageFilename {
            Task {
                if let img = await ImageCacheManager.shared.loadLocalImage(filename: local) {
                    UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
                }
            }
        }
        let nativeURLs = [
            URL(string: "vinted://items/new"),
            URL(string: "vinted://")
        ].compactMap { $0 }

        for url in nativeURLs where UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
            Haptics.notification(.success)
            return
        }
        if let webURL = URL(string: "https://www.vinted.fr/items/new") {
            UIApplication.shared.open(webURL)
            Haptics.notification(.success)
        }
    }
}

/// #20 Auto-crop 63×88 mm & #21 Discreet Watermark Image Processor
enum QoLImageProcessor {
    /// Center-crops any captured card photo to the exact Pokémon 63:88 aspect ratio
    static func cropToCard63x88(_ image: UIImage) -> UIImage {
        guard let cg = image.cgImage else { return image }
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        let targetRatio: CGFloat = 63.0 / 88.0
        let currentRatio = w / h

        let cropRect: CGRect
        if currentRatio > targetRatio {
            let newW = h * targetRatio
            cropRect = CGRect(x: (w - newW) / 2.0, y: 0, width: newW, height: h)
        } else {
            let newH = w / targetRatio
            cropRect = CGRect(x: 0, y: (h - newH) / 2.0, width: w, height: newH)
        }
        guard let cropped = cg.cropping(to: cropRect.integral) else { return image }
        return UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation)
    }

    /// Applies a subtle corner watermark (e.g. "@MattheoTCG") for Vinted / Instagram listings
    static func applyWatermark(_ image: UIImage, handle: String) -> UIImage {
        let clean = handle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return image }
        let text = clean.hasPrefix("@") ? clean : "@\(clean)"
        let renderer = UIGraphicsImageRenderer(size: image.size)
        return renderer.image { _ in
            image.draw(at: .zero)
            let fontSize = max(18, min(image.size.width, image.size.height) * 0.036)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: fontSize, weight: .bold),
                .foregroundColor: UIColor.white.withAlphaComponent(0.72)
            ]
            let size = (text as NSString).size(withAttributes: attrs)
            let pad: CGFloat = fontSize * 0.7
            let bgRect = CGRect(
                x: image.size.width - size.width - pad * 2.2,
                y: image.size.height - size.height - pad * 1.8,
                width: size.width + pad * 1.2,
                height: size.height + pad * 0.8
            )
            UIColor.black.withAlphaComponent(0.45).setFill()
            UIBezierPath(roundedRect: bgRect, cornerRadius: fontSize * 0.4).fill()
            (text as NSString).draw(at: CGPoint(x: bgRect.minX + pad * 0.6, y: bgRect.minY + pad * 0.4), withAttributes: attrs)
        }
    }
}

/// #24 Persistent Live Opening Session History
struct LiveSessionRecord: Codable, Identifiable, Equatable {
    let id: UUID
    let date: Date
    let boxTitle: String
    let boxCostEUR: Double
    let boostersOpened: Int
    let hitsTotalEUR: Double
    let bestHitName: String

    var roiPercent: Double {
        guard boxCostEUR > 0 else { return 0 }
        return ((hitsTotalEUR - boxCostEUR) / boxCostEUR) * 100.0
    }
}

final class LiveSessionHistoryStore: ObservableObject {
    static let shared = LiveSessionHistoryStore()
    @Published private(set) var sessions: [LiveSessionRecord] = []

    private var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            .appendingPathComponent("pokevault_live_sessions.json")
    }

    init() { load() }

    func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode([LiveSessionRecord].self, from: data) else {
            sessions = []
            return
        }
        sessions = decoded.sorted { $0.date > $1.date }
    }

    func saveSession(boxTitle: String, boxCostEUR: Double, boostersOpened: Int, hitsTotalEUR: Double, bestHitName: String) {
        let rec = LiveSessionRecord(
            id: UUID(),
            date: Date(),
            boxTitle: boxTitle.isEmpty ? "Session Live" : boxTitle,
            boxCostEUR: boxCostEUR,
            boostersOpened: boostersOpened,
            hitsTotalEUR: hitsTotalEUR,
            bestHitName: bestHitName
        )
        sessions.insert(rec, at: 0)
        if let data = try? JSONEncoder().encode(sessions) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}

/// #2 Reusable 5-Second Floating Undo Toast
struct QoLUndoBanner: View {
    let message: String
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.uturn.backward.circle.fill")
                .foregroundStyle(KardsTokens.warning)
            Text(message)
                .font(KardsFont.caption.bold())
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 4)
            Button("Annuler") {
                onUndo()
                Haptics.selection()
            }
            .font(.caption.bold())
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(KardsTokens.warning, in: Capsule())
            .foregroundStyle(.black)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.black.opacity(0.88), in: Capsule())
        .overlay(Capsule().stroke(KardsTokens.warning.opacity(0.55), lineWidth: 1))
        .padding(.horizontal, 16)
    }
}
