import Foundation
import CoreVideo
import CoreImage
import UIKit
import SwiftData

// MARK: - Scan tab -> Devin: one tap = one photo sent to the Devin session (never automatic)

@MainActor
final class LiveScannerDevinAutoPipeline: ObservableObject {
    @Published var isProcessing: Bool = false
    @Published var statusText: String = ""
    @Published var latestResult: SuperAICardAnalysis? = nil
    @Published var latestOfficialScanURL: String? = nil
    @Published var latestCapturedJPEG: Data? = nil
    @Published var lastError: String? = nil

    /// Called by the scan button: sends the current camera frame to Devin.
    func scan(
        image: UIImage,
        ocrHint: String,
        isSealed: Bool,
        forceJapanese: Bool,
        tcgdex: TCGdexService
    ) {
        guard !isProcessing else { return }
        latestResult = nil
        triggerDevinAnalysis(image: image, ocrHint: ocrHint, isSealed: isSealed, forceJapanese: forceJapanese, tcgdex: tcgdex)
    }

    private func triggerDevinAnalysis(
        image: UIImage,
        ocrHint: String,
        isSealed: Bool,
        forceJapanese: Bool,
        tcgdex: TCGdexService
    ) {
        isProcessing = true
        lastError = nil
        latestCapturedJPEG = image.jpegData(compressionQuality: 0.78)
        let channel = DevinAutoRouter.inferChannel(ocrText: ocrHint, isSealedProduct: isSealed, forceJapanese: forceJapanese)
        statusText = "Photo envoyée à Devin (\(channel.rawValue))…"

        Task {
            do {
                let res = try await DevinCardExpertService.shared.analyzeWithDevin(
                    image: image,
                    channel: channel,
                    extraNote: channel == .jp || channel == .sealedJP
                        ? "Carte japonaise (priorité série Méga-Évolution, TCGdex /ja/). Prix : TCGPlayer converti en EUR, sinon Cardmarket JP ; si aucun prix, estimatedMarketEUR = 0. Donne l'équivalent FR dans defectsNote et l'URL du scan officiel."
                        : "Cherche le prix EUR exact et retourne aussi l'URL du scan officiel de la carte."
                )

                // Resolve official high-res card scan URL (Devin URL or TCGdex fallback)
                var scanURL = res.cardImageURL?.trimmingCharacters(in: .whitespacesAndNewlines)
                if scanURL == nil || scanURL?.isEmpty == true {
                    let lang: CardLanguage = (channel == .jp || channel == .sealedJP) ? .jp : .fr
                    if let hit = try? await tcgdex.searchCards(query: res.cardName, language: lang).first {
                        scanURL = hit.highImageURL
                    }
                }

                await MainActor.run {
                    self.latestResult = res
                    self.latestOfficialScanURL = scanURL
                    self.isProcessing = false
                    self.statusText = DevinCardExpertService.shared.lastCacheHit
                        ? "Cache 0 crédit : \(res.cardName) · \(String(format: "%.2f €", res.estimatedMarketEUR))"
                        : "Devin : \(res.cardName) · \(String(format: "%.2f €", res.estimatedMarketEUR))"
                    Haptics.success()
                }
            } catch {
                await MainActor.run {
                    self.isProcessing = false
                    self.lastError = error.localizedDescription
                    self.statusText = ""
                }
            }
        }
    }

    func saveLatestToStock(modelContext: ModelContext, isPersonal: Bool) -> StockItem? {
        guard let res = latestResult else { return nil }
        let lang: CardLanguage = {
            switch res.language.uppercased() {
            case "JP", "JA": return .jp
            case "EN": return .en
            default: return .fr
            }
        }()
        let cond: CardCondition = CardCondition.allCases.first(where: { $0.code.uppercased() == res.conditionGrade.uppercased() }) ?? .nearMint
        let bucket: StockBucket = (lang == .jp) ? .binderJP : .binderFR
        let item = StockItem(
            stockBucket: bucket,
            name: res.cardName,
            setName: res.setName,
            cardNumber: res.cardNumber,
            rarity: res.rarity,
            imageURLString: latestOfficialScanURL,
            language: lang,
            condition: cond,
            quantity: 1,
            purchasePriceUnit: 0,
            targetSalePriceUnit: max(0, res.estimatedMarketEUR),
            marketQuoteUnit: max(0, res.estimatedMarketEUR),
            notes: "Analysé via Devin · \(res.defectsNote)"
        )
        item.isPersonal = isPersonal
        modelContext.insert(item)
        try? modelContext.save()
        Haptics.success()
        latestResult = nil
        return item
    }
}
