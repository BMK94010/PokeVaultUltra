import Foundation
import SwiftUI
import UIKit
import Vision

// MARK: - 1. Batch QR Label Sheet PDF & Sequential Serials (#11, #15, #19)

enum BatchQRLabelPDFService {
    private static let serialKey = "pv.nextSequentialLabelNumber"

    static func nextSequentialCode() -> String {
        let current = UserDefaults.standard.integer(forKey: serialKey)
        let next = max(1, current + 1)
        UserDefaults.standard.set(next, forKey: serialKey)
        return String(format: "PV-%04d", next)
    }

    static func generateA4LabelSheetPDF(items: [(code: String, title: String, subtitle: String)]) -> URL? {
        guard !items.isEmpty else { return nil }
        let pageRect = CGRect(x: 0, y: 0, width: 595, height: 842) // A4 72 dpi
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("PokeVault_Etiquettes_QR_\(Int(Date().timeIntervalSince1970)).pdf")

        let cols = 3
        let rows = 7
        let marginX: CGFloat = 28
        let marginY: CGFloat = 30
        let cellW = (pageRect.width - marginX * 2) / CGFloat(cols)
        let cellH = (pageRect.height - marginY * 2) / CGFloat(rows)

        do {
            try renderer.writePDF(to: url) { ctx in
                for (index, entry) in items.enumerated() {
                    let posInPage = index % (cols * rows)
                    if posInPage == 0 { ctx.beginPage() }
                    let col = posInPage % cols
                    let row = posInPage / cols
                    let rect = CGRect(
                        x: marginX + CGFloat(col) * cellW + 4,
                        y: marginY + CGFloat(row) * cellH + 4,
                        width: cellW - 8,
                        height: cellH - 8
                    )
                    UIColor.systemGray4.setStroke()
                    UIBezierPath(roundedRect: rect, cornerRadius: 8).stroke()

                    if let qr = CardLabelLinkStore.generateQRCodeImage(for: entry.code, size: 160) {
                        qr.draw(in: CGRect(x: rect.minX + 8, y: rect.minY + 12, width: 68, height: 68))
                    }

                    let codeAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.monospacedSystemFont(ofSize: 11, weight: .bold),
                        .foregroundColor: UIColor.black
                    ]
                    let titleAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 10, weight: .semibold),
                        .foregroundColor: UIColor.darkGray
                    ]
                    let subAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 8.5, weight: .regular),
                        .foregroundColor: UIColor.gray
                    ]

                    let textX = rect.minX + 82
                    let textW = rect.width - 88
                    entry.code.draw(in: CGRect(x: textX, y: rect.minY + 14, width: textW, height: 16), withAttributes: codeAttrs)
                    entry.title.draw(in: CGRect(x: textX, y: rect.minY + 32, width: textW, height: 28), withAttributes: titleAttrs)
                    entry.subtitle.draw(in: CGRect(x: textX, y: rect.minY + 64, width: textW, height: 20), withAttributes: subAttrs)
                }
            }
            return url
        } catch {
            return nil
        }
    }

    static func exportLabelsCSV(links: [CardLabelLink], items: [StockItem]) -> URL? {
        var lines = ["Code;Carte;Set;Emplacement;Espace;Photos"]
        for link in links {
            let item = items.first(where: { $0.id == link.stockItemId })
            let name = (item?.name ?? link.cardName).replacingOccurrences(of: ";", with: ",")
            let set = (item?.setName ?? "").replacingOccurrences(of: ";", with: ",")
            let loc = (item?.storageLocation ?? "").replacingOccurrences(of: ";", with: ",")
            let space = (item?.isPersonal ?? false) ? "Perso" : "Pro"
            let hasPhoto = (item?.localImageFilename?.isEmpty == false) ? "Oui" : "Non"
            lines.append("\(link.code);\(name);\(set);\(loc);\(space);\(hasPhoto)")
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("PokeVault_Etiquettes_\(Int(Date().timeIntervalSince1970)).csv")
        try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}

// MARK: - 2. Studio Photo Pro: Side-by-Side Recto+Verso Merge, Dated Watermark & Vinted Lot Mosaic (#22, #30, #32)

enum UltraPhotoStudioProcessor {
    static func mergeRectoVerso(recto: UIImage, verso: UIImage) -> UIImage {
        let targetH: CGFloat = 1200
        let rW = targetH * (recto.size.width / max(1, recto.size.height))
        let vW = targetH * (verso.size.width / max(1, verso.size.height))
        let spacing: CGFloat = 24
        let totalSize = CGSize(width: rW + vW + spacing * 3, height: targetH + spacing * 2)
        let renderer = UIGraphicsImageRenderer(size: totalSize)
        return renderer.image { ctx in
            UIColor(red: 0.06, green: 0.07, blue: 0.10, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: totalSize))
            recto.draw(in: CGRect(x: spacing, y: spacing, width: rW, height: targetH))
            verso.draw(in: CGRect(x: spacing * 2 + rW, y: spacing, width: vW, height: targetH))
        }
    }

    static func buildLotMosaic(images: [UIImage]) -> UIImage? {
        guard !images.isEmpty else { return nil }
        let subset = Array(images.prefix(9))
        let cols = subset.count <= 2 ? subset.count : (subset.count <= 4 ? 2 : 3)
        let rows = Int(ceil(Double(subset.count) / Double(cols)))
        let tileW: CGFloat = 420
        let tileH: CGFloat = 580
        let pad: CGFloat = 18
        let size = CGSize(
            width: CGFloat(cols) * tileW + CGFloat(cols + 1) * pad,
            height: CGFloat(rows) * tileH + CGFloat(rows + 1) * pad
        )
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            UIColor(red: 0.05, green: 0.06, blue: 0.09, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            for (idx, img) in subset.enumerated() {
                let c = idx % cols
                let r = idx / cols
                let rect = CGRect(
                    x: pad + CGFloat(c) * (tileW + pad),
                    y: pad + CGFloat(r) * (tileH + pad),
                    width: tileW,
                    height: tileH
                )
                UIBezierPath(roundedRect: rect, cornerRadius: 16).addClip()
                img.draw(in: rect)
                ctx.cgContext.resetClip()
            }
        }
    }

    static func applyDatedWatermark(_ image: UIImage, handle: String) -> UIImage {
        let df = DateFormatter()
        df.dateFormat = "dd/MM/yyyy"
        let stamp = "\(handle.isEmpty ? "@PokeVault" : handle) • \(df.string(from: Date()))"
        return QoLImageProcessor.applyWatermark(image, handle: stamp)
    }
}

// MARK: - 3. Consumables Stock Store (#45)

struct ConsumableSupply: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var quantity: Int
    var lowThreshold: Int
    var unitCostEUR: Double
}

final class ConsumablesStore: ObservableObject {
    static let shared = ConsumablesStore()
    @Published var items: [ConsumableSupply] = []

    private var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            .appendingPathComponent("pokevault_consumables.json")
    }

    init() {
        load()
        if items.isEmpty {
            items = [
                ConsumableSupply(id: UUID(), name: "Sleeves souples", quantity: 200, lowThreshold: 50, unitCostEUR: 0.02),
                ConsumableSupply(id: UUID(), name: "Toploaders 35pt", quantity: 80, lowThreshold: 20, unitCostEUR: 0.14),
                ConsumableSupply(id: UUID(), name: "Enveloppes bulles", quantity: 40, lowThreshold: 10, unitCostEUR: 0.25),
                ConsumableSupply(id: UUID(), name: "Cartons colis scellés", quantity: 15, lowThreshold: 5, unitCostEUR: 0.85),
                ConsumableSupply(id: UUID(), name: "Étiquettes thermiques", quantity: 250, lowThreshold: 50, unitCostEUR: 0.02)
            ]
            save()
        }
    }

    func load() {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([ConsumableSupply].self, from: data) else { return }
        items = decoded
    }

    func save() {
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: url, options: .atomic)
        }
    }

    func adjust(id: UUID, delta: Int) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx].quantity = max(0, items[idx].quantity + delta)
        save()
    }
}

// MARK: - 4. Flea Market / Salon Journal (#74)

struct FleaMarketLogEntry: Codable, Identifiable, Equatable {
    let id: UUID
    let date: Date
    var location: String
    var travelCostEUR: Double
    var spentEUR: Double
    var estimatedValueEUR: Double
    var notes: String

    var netROI: Double {
        let totalIn = spentEUR + travelCostEUR
        guard totalIn > 0 else { return 0 }
        return ((estimatedValueEUR - totalIn) / totalIn) * 100
    }
}

final class FleaMarketJournalStore: ObservableObject {
    static let shared = FleaMarketJournalStore()
    @Published var entries: [FleaMarketLogEntry] = []

    private var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            .appendingPathComponent("pokevault_brocantes.json")
    }

    init() { load() }

    func load() {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([FleaMarketLogEntry].self, from: data) else { return }
        entries = decoded.sorted { $0.date > $1.date }
    }

    func add(_ entry: FleaMarketLogEntry) {
        entries.insert(entry, at: 0)
        persist()
    }

    func delete(id: UUID) {
        entries.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(entries) {
            try? data.write(to: url, options: .atomic)
        }
    }
}

// MARK: - 5. Shipping Weight, Tracking URL, Counter-Offer & Database Integrity Helpers (#37, #46, #47, #63, #94)

enum UltraBusinessCalculators {
    /// Estimates parcel weight in grams based on card & sealed item counts.
    static func estimatedParcelWeightGrams(cardsCount: Int, sealedCount: Int, withToploaders: Bool = true) -> Int {
        let packaging = 22
        let perCard = withToploaders ? 14 : 3
        let perSealed = 380
        return packaging + max(0, cardsCount) * perCard + max(0, sealedCount) * perSealed
    }

    /// Clickable 1-tap tracking URL for French & EU carriers.
    static func trackingURL(carrier: String, trackingNumber: String) -> URL? {
        let clean = trackingNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        let c = carrier.lowercased()
        if c.contains("mondial") {
            return URL(string: "https://www.mondialrelay.fr/suivi-de-colis/?numeroExpedition=\(clean)")
        } else if c.contains("chrono") {
            return URL(string: "https://www.chronopost.fr/tracking-no-cms/suivi-page?listeNumerosLT=\(clean)")
        } else if c.contains("ups") {
            return URL(string: "https://www.ups.com/track?tracknum=\(clean)")
        } else {
            return URL(string: "https://www.laposte.fr/outils/suivre-vos-envois?code=\(clean)")
        }
    }

    /// Computes net margin after buyer counter-offer discount, consumables cost, and URSSAF rate.
    static func counterOfferNetMargin(
        listedPriceEUR: Double,
        discountPercent: Double,
        purchasePriceEUR: Double,
        suppliesCostEUR: Double,
        urssafPercent: Double
    ) -> (offerPrice: Double, urssafFee: Double, netProfit: Double) {
        let offer = max(0, listedPriceEUR * (1.0 - discountPercent / 100.0))
        let urssaf = offer * (urssafPercent / 100.0)
        let net = offer - purchasePriceEUR - suppliesCostEUR - urssaf
        return ((offer * 100).rounded() / 100, (urssaf * 100).rounded() / 100, (net * 100).rounded() / 100)
    }

    /// Micro-entreprise French sales threshold tracker (188 700 € BIC vente de marchandises).
    static func microEnterpriseCapProgress(annualProRevenueEUR: Double, capEUR: Double = 188_700) -> (ratio: Double, alertLevel: String) {
        let ratio = min(1.0, max(0, annualProRevenueEUR / max(1, capEUR)))
        if ratio >= 0.95 { return (ratio, "Critique (>= 95 %)") }
        if ratio >= 0.85 { return (ratio, "Attention (>= 85 %)") }
        if ratio >= 0.70 { return (ratio, "Vigilance (>= 70 %)") }
        return (ratio, "Confortable")
    }

    /// Database integrity diagnostics report.
    struct IntegrityReport {
        let totalItems: Int
        let negativePRUCount: Int
        let zeroQtyStillListedCount: Int
        let missingPhotoCount: Int
        let linkedLabelsCount: Int
        let galleryPhotosCount: Int
        let documentsSizeMB: Double
    }

    static func runIntegrityAudit(items: [StockItem], labelsCount: Int, galleryCount: Int) -> IntegrityReport {
        let negPRU = items.filter { $0.purchasePriceUnit < 0 }.count
        let zeroListed = items.filter { $0.quantity == 0 && ($0.isListedOnVinted || $0.isListedOnCardmarket || $0.isListedOnLeboncoin) }.count
        let noPhoto = items.filter { ($0.localImageFilename ?? "").isEmpty && ($0.imageURLString ?? "").isEmpty }.count

        var bytes: Int64 = 0
        if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first,
           let enumerator = FileManager.default.enumerator(at: docs, includingPropertiesForKeys: [.fileSizeKey]) {
            for case let fileURL as URL in enumerator {
                if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                    bytes += Int64(size)
                }
            }
        }
        return IntegrityReport(
            totalItems: items.count,
            negativePRUCount: negPRU,
            zeroQtyStillListedCount: zeroListed,
            missingPhotoCount: noPhoto,
            linkedLabelsCount: labelsCount,
            galleryPhotosCount: galleryCount,
            documentsSizeMB: Double(bytes) / (1024 * 1024)
        )
    }

    /// Quick canned buyer replies for Vinted / Cardmarket / Leboncoin (#39).
    static let buyerQuickReplies: [(title: String, body: String)] = [
        ("Envoi rapide & protégé", "Bonjour ! La carte part sous sleeve + toploader + carton rigide dans une enveloppe bulle dès demain matin. Bonne journée !"),
        ("Photos HD supplémentaires", "Bonjour ! Je viens de vous préparer les photos gros plan Recto/Verso et des 4 coins sous bonne lumière, je vous les envoie de suite."),
        ("Contre-offre ferme", "Bonjour, merci pour votre offre ! Compte tenu de l'état et de la cote actuelle, je ne peux pas descendre en dessous de ce prix, mais l'envoi sera ultra soigné."),
        ("Retard Mondial Relay", "Bonjour, j'ai bien vérifié le suivi : le colis est toujours en cours d'acheminement chez Mondial Relay. Je garde la preuve photo d'emballage si besoin."),
        ("Lot personnalisé", "Bonjour ! Si plusieurs cartes vous intéressent, dites-moi lesquelles et je vous crée une annonce groupée avec frais de port uniques et une petite remise.")
    ]

    /// Vinted anti-scam checklist items (#40).
    static let vintedAntiScamChecklist: [String] = [
        "Profil acheteur vérifié (au moins 3 avis positifs récents)",
        "Photo preuve Recto/Verso + étiquette QR prise avant emballage",
        "Photo du colis fermé avec bordereau lisible (hash SHA-256 enregistré)",
        "Si montant > 100 € : vidéo continue d'emballage jusqu'au scellage",
        "Vérification que le numéro de carte correspond à l'étiquette scannée"
    ]
}
