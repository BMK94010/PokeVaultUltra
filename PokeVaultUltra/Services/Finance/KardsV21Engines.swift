import Foundation

// MARK: - Smart Repricing (Ajout #2)

/// Price-drop rule. Stored as JSON through `@AppStorage(RepricingRule.storageKey)`.
struct RepricingRule: Codable, Equatable, Sendable {
    static let storageKey = "pv.repricing.rule.v1"

    var firstDropAfterDays: Int = 14
    var firstDropPercent: Double = 8
    var secondDropAfterDays: Int = 30
    var secondDropPercent: Double = 15
    var minNetMarginPercent: Double = 10
    var packagingCostEUR: Double = 0.85
    var psychologicalRounding: Bool = true

    static func decode(_ data: Data) -> RepricingRule {
        guard !data.isEmpty else { return RepricingRule() }
        do {
            return try JSONDecoder().decode(RepricingRule.self, from: data)
        } catch {
            return RepricingRule()
        }
    }

    func encoded() -> Data {
        do {
            return try JSONEncoder().encode(self)
        } catch {
            return Data()
        }
    }
}

struct RepricingSuggestion: Identifiable {
    let item: StockItem
    let daysOnline: Int
    let currentPriceEUR: Double
    let floorPriceEUR: Double
    let suggestedPriceEUR: Double
    let hitFloor: Bool
    let expectedNetEUR: Double
    var id: UUID { item.id }
}

struct AutoLotSuggestion: Identifiable {
    /// Stable grouping key (`languageRaw|setName`) so ForEach keeps row identity across renders.
    let id: String
    let title: String
    let language: CardLanguage
    let items: [StockItem]
    let sumUnitPricesEUR: Double
    let lotPriceEUR: Double
    let expectedNetEUR: Double
}

enum SmartRepricingEngine {
    static func floorPrice(purchaseEUR: Double, rule: RepricingRule) -> Double {
        let cost = max(0, purchaseEUR) + max(0, rule.packagingCostEUR)
        return cost * (1 + max(0, rule.minNetMarginPercent) / 100)
    }

    /// < 10 € → x,50 or x,90 · otherwise x,90.
    static func psychologicalRound(_ value: Double) -> Double {
        guard value > 0 else { return 0 }
        let whole = value.rounded(.down)
        if value < 10 {
            return value - whole <= 0.5 ? max(1, whole + 0.5) : whole + 0.9
        }
        return whole + 0.9
    }

    static func currentPrice(of item: StockItem) -> Double {
        if let vinted = item.vintedPriceEUR, vinted > 0 { return vinted }
        return item.effectiveSalePriceUnit
    }

    static func daysOnline(_ item: StockItem, now: Date) -> Int {
        let start = item.vintedListedAt ?? item.purchaseDate
        return max(0, Calendar.current.dateComponents([.day], from: start, to: now).day ?? 0)
    }

    /// Never goes under the floor price (purchase + packaging + minimum margin).
    static func suggestions(items: [StockItem], rule: RepricingRule, now: Date = Date()) -> [RepricingSuggestion] {
        items.compactMap { item -> RepricingSuggestion? in
            guard item.quantity > 0, item.vintedStatus == .online else { return nil }
            let days = daysOnline(item, now: now)
            guard days >= rule.firstDropAfterDays else { return nil }
            let current = currentPrice(of: item)
            guard current > 0 else { return nil }
            let drop = days >= rule.secondDropAfterDays ? rule.secondDropPercent : rule.firstDropPercent
            let raw = current * (1 - drop / 100)
            let floor = floorPrice(purchaseEUR: item.purchasePriceUnit, rule: rule)
            let clamped = max(raw, floor)
            let rounded = rule.psychologicalRounding ? psychologicalRound(clamped) : (clamped * 100).rounded() / 100
            let suggested = max(rounded, floor)
            guard suggested < current - 0.10 else { return nil }
            return RepricingSuggestion(
                item: item,
                daysOnline: days,
                currentPriceEUR: current,
                floorPriceEUR: floor,
                suggestedPriceEUR: suggested,
                hitFloor: raw < floor,
                expectedNetEUR: suggested - item.purchasePriceUnit - rule.packagingCostEUR
            )
        }
        .sorted { $0.daysOnline > $1.daysOnline }
    }

    /// Lots of 4 to 10 cheap dormant cards, same language (FR or JP) and same set.
    static func dormantLots(items: [StockItem], rule: RepricingRule, now: Date = Date()) -> [AutoLotSuggestion] {
        let eligible = items.compactMap { item -> (item: StockItem, price: Double)? in
            guard item.quantity > 0, item.language == .fr || item.language == .jp else { return nil }
            let price = currentPrice(of: item)
            guard price > 0, price < 8, daysOnline(item, now: now) >= 21 else { return nil }
            return (item, price)
        }
        let groups = Dictionary(grouping: eligible) { "\($0.item.languageRaw)|\($0.item.setName)" }
        return groups.compactMap { key, group -> AutoLotSuggestion? in
            guard group.count >= 4, let first = group.first?.item else { return nil }
            let chunk = Array(group.prefix(10))
            let sum = chunk.reduce(0) { $0 + $1.price }
            let cost = chunk.reduce(0) { $0 + $1.item.purchasePriceUnit } + rule.packagingCostEUR
            let price = psychologicalRound(sum * 0.78)
            guard price > cost else { return nil }
            let languageLabel = first.language == .jp ? "Japonais (JP)" : "Français (FR)"
            return AutoLotSuggestion(
                id: key,
                title: "Lot \(chunk.count) cartes \(first.setName) · \(languageLabel)",
                language: first.language,
                items: chunk.map(\.item),
                sumUnitPricesEUR: sum,
                lotPriceEUR: price,
                expectedNetEUR: price - cost
            )
        }
        .sorted { $0.expectedNetEUR != $1.expectedNetEUR ? $0.expectedNetEUR > $1.expectedNetEUR : $0.id < $1.id }
    }
}

// MARK: - Master Sets & doublons (Ajout #3)

struct MasterSetProgressRow: Identifiable {
    let setName: String
    let language: CardLanguage
    let ownedDistinct: Int
    let totalInSet: Int?
    var id: String { "\(language.rawValue)|\(setName)" }
    var progress: Double {
        guard let totalInSet, totalInSet > 0 else { return 0 }
        return min(1, Double(ownedDistinct) / Double(totalInSet))
    }
    var missing: Int? { totalInSet.map { max(0, $0 - ownedDistinct) } }
}

struct DuplicateCandidate: Identifiable {
    let item: StockItem
    let sellableQuantity: Int
    var id: UUID { item.id }
    var sellableValueEUR: Double { Double(sellableQuantity) * item.effectiveValuationUnit }
}

enum MasterSetEngine {
    static func progress(items: [StockItem], catalogSets: [KardsCatalogSet]) -> [MasterSetProgressRow] {
        let cards = items.filter { $0.quantity > 0 && $0.itemType == .singleCard && ($0.language == .fr || $0.language == .jp) }
        let groups = Dictionary(grouping: cards) { "\($0.languageRaw)|\($0.setName)" }
        let totals = Dictionary(
            catalogSets.map { (setKey(language: $0.language, name: $0.name), $0.cardCount) },
            uniquingKeysWith: { first, _ in first }
        )
        return groups.values.compactMap { group -> MasterSetProgressRow? in
            guard let first = group.first, !first.setName.isEmpty else { return nil }
            let distinct = Set(group.map { ($0.cardNumber ?? $0.name).lowercased() }).count
            let total = totals[setKey(language: first.language, name: first.setName)]
            return MasterSetProgressRow(setName: first.setName, language: first.language, ownedDistinct: distinct, totalInSet: total)
        }
        .sorted { $0.progress == $1.progress ? $0.ownedDistinct > $1.ownedDistinct : $0.progress > $1.progress }
    }

    private static func setKey(language: CardLanguage, name: String) -> String {
        "\(language.rawValue)|\(name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil))"
    }

    /// Doubles worth at least 1 €. One copy is always kept for the collection.
    static func duplicates(items: [StockItem], minUnitValueEUR: Double = 1) -> [DuplicateCandidate] {
        items.compactMap { item -> DuplicateCandidate? in
            guard item.itemType == .singleCard, item.quantity > 1, item.effectiveValuationUnit >= minUnitValueEUR else { return nil }
            return DuplicateCandidate(item: item, sellableQuantity: item.quantity - 1)
        }
        .sorted { $0.sellableValueEUR > $1.sellableValueEUR }
    }
}

// MARK: - Fiscal & trésorerie (Ajout #5)

struct FiscalSummary: Equatable {
    let year: Int
    let salesCount: Int
    let grossEUR: Double
    let purchaseCostEUR: Double
    let feesEUR: Double
    let netBeforeContributionsEUR: Double
    let contributionsEUR: Double
    var netAfterContributionsEUR: Double { netBeforeContributionsEUR - contributionsEUR }
    /// DAC7 platform reporting thresholds: 30 sales or 2 000 € per year.
    var dac7SalesRatio: Double { Double(salesCount) / 30 }
    var dac7RevenueRatio: Double { grossEUR / 2_000 }
    var reachesDAC7: Bool { salesCount >= 30 || grossEUR >= 2_000 }
    /// Early warning from 80 % of either DAC7 threshold.
    var nearsDAC7: Bool { !reachesDAC7 && (dac7SalesRatio >= 0.8 || dac7RevenueRatio >= 0.8) }
}

enum FiscalEngine {
    /// Indicative values, editable in the screen.
    static let defaultContributionRatePercent = 12.3
    static let microEnterpriseCeilingEUR = 188_700.0

    static func summary(sales: [SaleRecord], year: Int, workspace: WorkspaceScope, contributionRatePercent: Double) -> FiscalSummary {
        let calendar = Calendar.current
        let filtered = sales.filter {
            calendar.component(.year, from: $0.date) == year && workspace.matches(isPersonal: $0.isPersonal)
        }
        let gross = filtered.reduce(0) { $0 + $1.grossAmountEUR }
        let purchase = filtered.reduce(0) { $0 + $1.totalPurchaseCostEUR }
        let fees = filtered.reduce(0) { $0 + $1.platformFeesEUR + $1.shippingCostEUR + $1.supplyCostEUR }
        let net = filtered.reduce(0) { $0 + $1.netProfitBeforeTaxEUR }
        let contributions = filtered.reduce(0) {
            $0 + $1.grossAmountEUR * KardsFiscalSettings.rate(isPersonal: $1.isPersonal, proRate: contributionRatePercent, grossAmount: $1.grossAmountEUR) / 100
        }
        return FiscalSummary(
            year: year,
            salesCount: filtered.count,
            grossEUR: gross,
            purchaseCostEUR: purchase,
            feesEUR: fees,
            netBeforeContributionsEUR: net,
            contributionsEUR: contributions
        )
    }

    /// Livre des recettes, CSV UTF-8 with BOM and ';' separator (Excel FR).
    static func receiptsCSV(sales: [SaleRecord], year: Int, workspace: WorkspaceScope) -> String {
        let calendar = Calendar.current
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "fr_FR")
        formatter.dateFormat = "dd/MM/yyyy"
        func amount(_ value: Double) -> String {
            String(format: "%.2f", value).replacingOccurrences(of: ".", with: ",")
        }
        func quoted(_ value: String) -> String {
            "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        var rows = ["\u{FEFF}Numero;Date;Canal;Client;Nature;Montant_Brut_EUR;Cout_Achat_EUR;Frais_EUR;Benefice_Net_EUR"]
        let filtered = sales
            .filter { calendar.component(.year, from: $0.date) == year && workspace.matches(isPersonal: $0.isPersonal) }
            .sorted { $0.date < $1.date }
        for sale in filtered {
            rows.append([
                quoted(sale.receiptNumber),
                formatter.string(from: sale.date),
                quoted(sale.channel.label),
                quoted(sale.buyerName),
                quoted(sale.itemName),
                amount(sale.grossAmountEUR),
                amount(sale.totalPurchaseCostEUR),
                amount(sale.platformFeesEUR + sale.shippingCostEUR + sale.supplyCostEUR),
                amount(sale.netProfitBeforeTaxEUR)
            ].joined(separator: ";"))
        }
        return rows.joined(separator: "\n") + "\n"
    }
}
