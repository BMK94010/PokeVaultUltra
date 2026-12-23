import Foundation

extension StockItem {
    var stockBucket: StockBucket {
        get { StockBucket(rawValue: stockBucketRaw) ?? .binderFR }
        set { stockBucketRaw = newValue.rawValue }
    }

    var itemType: ItemType {
        get { ItemType(rawValue: itemTypeRaw) ?? .singleCard }
        set { itemTypeRaw = newValue.rawValue }
    }

    var language: CardLanguage {
        get { CardLanguage(rawValue: languageRaw) ?? .fr }
        set { languageRaw = newValue.rawValue }
    }

    var condition: CardCondition {
        get { CardCondition(rawValue: conditionRaw) ?? .nearMint }
        set { conditionRaw = newValue.rawValue }
    }

    var variant: CardVariant {
        get { CardVariant(rawValue: variantRaw) ?? .normal }
        set { variantRaw = newValue.rawValue }
    }

    var sealedCategory: SealedCategory? {
        get { sealedCategoryRaw.flatMap(SealedCategory.init(rawValue:)) }
        set { sealedCategoryRaw = newValue?.rawValue }
    }

    var gradingCompany: GradingCompany? {
        get { gradingCompanyRaw.flatMap(GradingCompany.init(rawValue:)) }
        set { gradingCompanyRaw = newValue?.rawValue }
    }

    var effectiveSalePriceUnit: Double {
        let base = targetSalePriceUnit > 0 ? targetSalePriceUnit : marketQuoteUnit
        guard discountPercent > 0 else { return base }
        return max(0, base * (1.0 - discountPercent / 100.0))
    }

    var effectiveValuationUnit: Double {
        if marketQuoteUnit > 0 { return marketQuoteUnit }
        if targetSalePriceUnit > 0 { return targetSalePriceUnit }
        return purchasePriceUnit
    }

    var totalPurchaseCost: Double { purchasePriceUnit * Double(max(0, quantity)) }
    var totalPotentialValue: Double { effectiveSalePriceUnit * Double(max(0, quantity)) }
    var totalMarketValue: Double { effectiveValuationUnit * Double(max(0, quantity)) }
    var unrealizedProfitTotal: Double { totalMarketValue - totalPurchaseCost }

    var unrealizedProfitPercent: Double {
        guard totalPurchaseCost > 0 else { return 0 }
        return (unrealizedProfitTotal / totalPurchaseCost) * 100.0
    }

    var quoteDeltaPercent: Double {
        guard marketQuoteUnit > 0, targetSalePriceUnit > 0 else { return 0 }
        return ((effectiveSalePriceUnit - marketQuoteUnit) / marketQuoteUnit) * 100.0
    }

    var activeListedPlatforms: [SaleChannel] {
        var result: [SaleChannel] = []
        if isListedOnVinted { result.append(.vinted) }
        if isListedOnCardmarket { result.append(.cardmarket) }
        if isListedOnLeboncoin { result.append(.leboncoin) }
        if isListedInShop { result.append(.boutique) }
        return result
    }

    var isDormant: Bool { quantity > 0 && purchaseDate.daysSince() >= 30 }

    var duplicateSignature: String {
        [
            name.normalizedForSearch,
            setName.normalizedForSearch,
            (cardNumber ?? "").normalizedForSearch,
            languageRaw,
            conditionRaw,
            variantRaw
        ].joined(separator: "|")
    }

    var vintedStatus: VintedListingStatus? {
        get {
            if let raw = vintedStatusRaw, let parsed = VintedListingStatus(rawValue: raw) {
                return parsed
            }
            return isListedOnVinted ? .online : nil
        }
        set {
            vintedStatusRaw = newValue?.rawValue
            isListedOnVinted = newValue?.isActiveOnVinted ?? false
        }
    }

    var effectiveVintedPriceEUR: Double {
        if let v = vintedPriceEUR, v > 0 { return v }
        if effectiveSalePriceUnit > 0 { return effectiveSalePriceUnit }
        return effectiveValuationUnit
    }

    var vintedAgeAnchorDate: Date { vintedLastRefreshAt ?? vintedListedAt ?? updatedAt }

    var vintedPriceHistoryPoints: [(date: Date, priceEUR: Double)] {
        vintedPriceHistoryRaw
            .split(separator: ";")
            .compactMap { entry -> (Date, Double)? in
                let parts = entry.split(separator: "|")
                guard parts.count == 2,
                      let ts = Double(parts[0]),
                      let price = Double(parts[1]) else { return nil }
                return (Date(timeIntervalSince1970: ts), price)
            }
            .sorted { $0.date < $1.date }
    }

    func recordVintedPrice(_ priceEUR: Double, at date: Date = Date()) {
        let rounded = (priceEUR * 100).rounded() / 100
        vintedPriceEUR = rounded
        let entry = "\(Int(date.timeIntervalSince1970))|\(String(format: "%.2f", rounded))"
        vintedPriceHistoryRaw = vintedPriceHistoryRaw.isEmpty ? entry : "\(vintedPriceHistoryRaw);\(entry)"
    }

    var cardmarketStatus: VintedListingStatus? {
        get {
            if let raw = cardmarketStatusRaw, let parsed = VintedListingStatus(rawValue: raw) {
                return parsed
            }
            return isListedOnCardmarket ? .online : nil
        }
        set {
            cardmarketStatusRaw = newValue?.rawValue
            isListedOnCardmarket = newValue?.isActiveOnVinted ?? false
        }
    }

    var effectiveCardmarketPriceEUR: Double {
        if let p = cardmarketPriceEUR, p > 0 { return p }
        return max(effectiveVintedPriceEUR, effectiveValuationUnit)
    }

    var resolvedSKU: String {
        if !sku.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return sku }
        return Self.generateSKU(language: language, setName: setName, cardNumber: cardNumber, id: id)
    }

    static func generateSKU(language: CardLanguage, setName: String, cardNumber: String?, id: UUID) -> String {
        let lang = language.rawValue.uppercased().prefix(2)
        let setClean = setName.uppercased().filter { $0.isLetter || $0.isNumber }
        let setCode = setClean.isEmpty ? "GEN" : String(setClean.prefix(4))
        let numClean = (cardNumber ?? "").uppercased().filter { $0.isLetter || $0.isNumber }
        let numCode = numClean.isEmpty ? "000" : String(numClean.prefix(4))
        let suffix = String(id.uuidString.prefix(4)).uppercased()
        return "KDS-\(lang)-\(setCode)-\(numCode)-\(suffix)"
    }
}
