import Foundation
import SwiftData
import Observation

struct PricingSyncResult: Sendable {
    let updatedCount: Int
    let skippedManualCount: Int
    let failedCount: Int
}

@Observable
@MainActor
final class PricingService {
    var isSyncing: Bool = false
    var progress: Double = 0.0
    var statusDetail: String = ""

    private let tcgdex: TCGdexService
    private let pokemonTCG: PokemonTCGService
    private let currencyService: CurrencyService

    init(
        tcgdex: TCGdexService,
        pokemonTCG: PokemonTCGService,
        currencyService: CurrencyService
    ) {
        self.tcgdex = tcgdex
        self.pokemonTCG = pokemonTCG
        self.currencyService = currencyService
    }

    func refreshAllQuotes(items: [StockItem], context: ModelContext) async -> PricingSyncResult {
        guard !isSyncing else { return PricingSyncResult(updatedCount: 0, skippedManualCount: 0, failedCount: 0) }
        isSyncing = true
        progress = 0
        statusDetail = "Préparation…"
        defer {
            isSyncing = false
            progress = 1.0
        }

        let eligible = items.filter { !$0.isManualPriceOverride && $0.itemType != .sealedProduct }
        let skippedManual = items.filter(\.isManualPriceOverride).count
        guard !eligible.isEmpty else {
            return PricingSyncResult(updatedCount: 0, skippedManualCount: skippedManual, failedCount: 0)
        }

        var updated = 0
        var failed = 0
        var rises: [KardsRiseAlerts.Rise] = []
        let total = eligible.count
        let batchSize = 4

        for start in stride(from: 0, to: total, by: batchSize) {
            let end = min(start + batchSize, total)
            let batch = Array(eligible[start..<end])

            let results = await withTaskGroup(of: (UUID, Double?).self) { group in
                for item in batch {
                    let id = item.id
                    let apiCardId = item.apiCardId
                    let name = item.name
                    let number = item.cardNumber
                    let lang = item.language
                    let condition = item.condition
                    let variant = item.variant

                    group.addTask { [tcgdex, pokemonTCG, currencyService] in
                        let quote = await Self.fetchQuote(
                            apiCardId: apiCardId,
                            name: name,
                            cardNumber: number,
                            language: lang,
                            condition: condition,
                            variant: variant,
                            tcgdex: tcgdex,
                            pokemonTCG: pokemonTCG,
                            currencyService: currencyService
                        )
                        return (id, quote)
                    }
                }
                var collected: [(UUID, Double?)] = []
                for await pair in group {
                    collected.append(pair)
                }
                return collected
            }

            let now = Date()
            for (itemId, quote) in results {
                if let item = batch.first(where: { $0.id == itemId }), let quote, quote > 0 {
                    if let rise = KardsRiseAlerts.rise(name: item.name, oldEUR: item.marketQuoteUnit, newEUR: quote) {
                        rises.append(rise)
                    }
                    item.marketQuoteUnit = quote
                    item.lastQuoteUpdate = now
                    let snap = PriceSnapshot(
                        date: now,
                        valueEUR: quote,
                        costBasisEUR: item.purchasePriceUnit,
                        isGlobalPortfolio: false,
                        item: item
                    )
                    context.insert(snap)
                    updated += 1
                } else {
                    failed += 1
                }
            }

            progress = Double(end) / Double(total)
            statusDetail = "\(end)/\(total) cartes"
            try? await Task.sleep(nanoseconds: 150_000_000)
        }

        KardsRiseAlerts.notify(rises)

        // Save global portfolio snapshot
        let totalValue = items.reduce(0.0) { $0 + $1.totalMarketValue }
        let totalCost = items.reduce(0.0) { $0 + $1.totalPurchaseCost }
        context.insert(PriceSnapshot(
            date: Date(),
            valueEUR: totalValue,
            costBasisEUR: totalCost,
            isGlobalPortfolio: true
        ))
        try? context.save()

        return PricingSyncResult(
            updatedCount: updated,
            skippedManualCount: skippedManual,
            failedCount: failed
        )
    }

    /// Full quote (quick sale / market / mint + confidence) for one card, already adjusted to condition and variant.
    /// Order: live Cardmarket consensus, then the offline catalog. Korean prints only ever get the catalog estimate:
    /// no free feed publishes Korean prices, and an English quote would overstate them.
    static func fetchDetailedQuote(
        apiCardId: String?,
        name: String,
        cardNumber: String?,
        language: CardLanguage,
        condition: CardCondition,
        variant: CardVariant,
        tcgdex: TCGdexService
    ) async -> KardsQuote? {
        if language != .kr, let apiCardId, !apiCardId.isEmpty,
           let detail = try? await tcgdex.fetchCardDetail(cardId: apiCardId, language: language),
           let cardmarket = detail.pricing?.cardmarket,
           let live = KardsQuoteConsensus.quote(from: cardmarket) {
            return live.adjusted(condition: condition, variant: variant)
        }
        if language == .kr {
            let key = KardsKoreanPriceBook.key(cardId: apiCardId, name: name, number: cardNumber)
            if let own = await KardsKoreanPriceBook.shared.quote(for: key) {
                // The user's own observations already describe the card as he saw it: no condition scaling.
                return own
            }
        }
        let offline = await KardsCatalogEngine.shared.quote(
            apiCardId: apiCardId, name: name, cardNumber: cardNumber, language: language
        )
        return offline?.adjusted(condition: condition, variant: variant)
    }

    private static func fetchQuote(
        apiCardId: String?,
        name: String,
        cardNumber: String?,
        language: CardLanguage,
        condition: CardCondition,
        variant: CardVariant,
        tcgdex: TCGdexService,
        pokemonTCG: PokemonTCGService,
        currencyService: CurrencyService
    ) async -> Double? {
        if let quote = await fetchDetailedQuote(
            apiCardId: apiCardId, name: name, cardNumber: cardNumber,
            language: language, condition: condition, variant: variant, tcgdex: tcgdex
        ) {
            return quote.marketEUR
        }
        guard language != .kr else { return nil }

        if let cards = try? await pokemonTCG.searchCards(name: name, number: cardNumber),
           let first = cards.first {
            if let eur = first.bestCardmarketEUR {
                return (eur * condition.priceMultiplier * 100).rounded() / 100
            }
            if let usd = first.bestTCGPlayerUSD {
                let eur = await currencyService.convertToEUR(amount: usd, from: "USD")
                return (eur * condition.priceMultiplier * 100).rounded() / 100
            }
        }

        return nil
    }
}
