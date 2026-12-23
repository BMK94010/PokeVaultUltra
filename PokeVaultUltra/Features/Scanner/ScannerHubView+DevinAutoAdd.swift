import SwiftUI
import SwiftData
import PhotosUI
import UIKit

extension ScannerHubView {
    /// Devin returned a card + price: add it to the active workspace stock right away (Undo available).
    func autoAddDevinResult(_ res: SuperAICardAnalysis) {
        let isPersonal = container.activeWorkspace == .perso
        guard !DevinStockAutoAdder.isRepeatOfLastAdd(res, isPersonal: isPersonal) else {
            devinAuto.latestResult = nil
            showToast("\(res.cardName) déjà ajouté · change de carte pour la suivante")
            return
        }
        guard let outcome = devinAuto.saveLatestToStock(modelContext: modelContext, isPersonal: isPersonal) else {
            return
        }
        let price = String(format: "%.2f €", res.estimatedMarketEUR).replacingOccurrences(of: ".", with: ",")
        let qty = outcome.merged ? " (×\(outcome.item.quantity))" : ""
        showUndo(message: "\(outcome.item.name) · \(price) ajouté au stock\(qty)", action: outcome.undo)
    }

    func handleDevinResult() {
        guard let res = devinAuto.latestResult else { return }
        if DevinStockAutoAdder.isEnabled {
            autoAddDevinResult(res)
            return
        }
        guard let store = validationStore else { return }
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
        store.enqueue(mapped)
    }

    func registerScannedParcel(_ tracking: String?) {
        if let tracking, !tracking.isEmpty {
            let parcel = Parcel(trackingNumber: tracking, carrier: "Scan Bordereau", status: .shipped)
            modelContext.insert(parcel)
            try? modelContext.save()
            showToast("Colis \(tracking) enregistré")
            viewModel.detectedParcelTracking = nil
        }
    }

    func processPickedPhoto(_ item: PhotosPickerItem?) {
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
}
