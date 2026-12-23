import Foundation
import SwiftData

/// Adds a Devin scan result (name + EUR price) straight to the stock, merging duplicates.
@MainActor
enum DevinStockAutoAdder {
    nonisolated static let enabledKey = "pv.devin.autoAddToStock.v1"
    private static let repeatWindow: TimeInterval = 20
    private static var lastSignature: String?
    private static var lastAddedAt: Date = .distantPast

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    struct Outcome {
        let item: StockItem
        let merged: Bool
        let undo: () -> Void
    }

    static func signature(of res: SuperAICardAnalysis, isPersonal: Bool) -> String {
        [res.cardName, res.setName, res.cardNumber, res.language, isPersonal ? "perso" : "pro"]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .joined(separator: "|")
    }

    /// True when the live scanner re-identifies the same card still held in front of the camera.
    static func isRepeatOfLastAdd(_ res: SuperAICardAnalysis, isPersonal: Bool) -> Bool {
        lastSignature == signature(of: res, isPersonal: isPersonal)
            && Date().timeIntervalSince(lastAddedAt) < repeatWindow
    }

    static func add(
        _ res: SuperAICardAnalysis,
        imageURL: String?,
        modelContext: ModelContext,
        isPersonal: Bool
    ) -> Outcome? {
        let name = res.cardName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }

        let lang = language(from: res.language)
        let price = max(0, res.estimatedMarketEUR)
        let items = (try? modelContext.fetch(FetchDescriptor<StockItem>())) ?? []

        let outcome: Outcome
        if let existing = items.first(where: { matches($0, res: res, lang: lang, isPersonal: isPersonal) }) {
            let previousQuote = existing.marketQuoteUnit
            existing.quantity += 1
            if price > 0 {
                existing.marketQuoteUnit = price
                existing.lastQuoteUpdate = Date()
            }
            outcome = Outcome(item: existing, merged: true) {
                existing.quantity = max(0, existing.quantity - 1)
                existing.marketQuoteUnit = previousQuote
                try? modelContext.save()
            }
        } else {
            let item = StockItem(
                stockBucket: lang == .jp ? .binderJP : .binderFR,
                name: name,
                setName: res.setName,
                cardNumber: res.cardNumber,
                rarity: res.rarity,
                imageURLString: imageURL,
                language: lang,
                condition: CardCondition.allCases.first { $0.code.uppercased() == res.conditionGrade.uppercased() } ?? .nearMint,
                quantity: 1,
                purchasePriceUnit: 0,
                targetSalePriceUnit: price,
                marketQuoteUnit: price,
                notes: "Analysé auto via Devin · \(res.defectsNote)"
            )
            item.isPersonal = isPersonal
            item.lastQuoteUpdate = Date()
            modelContext.insert(item)
            outcome = Outcome(item: item, merged: false) {
                modelContext.delete(item)
                try? modelContext.save()
            }
        }

        try? modelContext.save()
        lastSignature = signature(of: res, isPersonal: isPersonal)
        lastAddedAt = Date()
        return outcome
    }

    static func language(from code: String) -> CardLanguage {
        switch code.uppercased() {
        case "JP": return .jp
        case "EN": return .en
        default: return .fr
        }
    }

    private static func matches(_ item: StockItem, res: SuperAICardAnalysis, lang: CardLanguage, isPersonal: Bool) -> Bool {
        func norm(_ s: String?) -> String { (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        return item.itemType == .singleCard
            && item.isPersonal == isPersonal
            && item.language == lang
            && norm(item.name) == norm(res.cardName)
            && norm(item.setName) == norm(res.setName)
            && norm(item.cardNumber) == norm(res.cardNumber)
    }
}
