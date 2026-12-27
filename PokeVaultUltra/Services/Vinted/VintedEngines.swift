import Foundation

// MARK: - Dressing Stats & Double-Sale Detection (Ideas 2, 9, 20)

struct VintedDressingSnapshot: Equatable {
    let onlineCount: Int
    let onlineValueEUR: Double
    let toPublishCount: Int
    let staleCount: Int
    let toShipCount: Int
    let doubleSaleCount: Int
    let monthRevenueEUR: Double
    let monthProfitEUR: Double
    let personalYearSalesCount: Int
    let personalYearRevenueEUR: Double

    static let empty = VintedDressingSnapshot(
        onlineCount: 0, onlineValueEUR: 0, toPublishCount: 0, staleCount: 0, toShipCount: 0,
        doubleSaleCount: 0, monthRevenueEUR: 0, monthProfitEUR: 0,
        personalYearSalesCount: 0, personalYearRevenueEUR: 0
    )
}

enum VintedDressingStats {
    static let dac7SalesLimit = 30
    static let dac7RevenueLimitEUR = 2000.0

    static func doubleSaleItems(items: [StockItem], workspace: WorkspaceScope) -> [StockItem] {
        items.filter {
            workspace.matches(isPersonal: $0.isPersonal)
            && $0.isListedOnVinted
            && $0.quantity == 0
        }
    }

    static func onlineItems(items: [StockItem], workspace: WorkspaceScope) -> [StockItem] {
        items.filter {
            workspace.matches(isPersonal: $0.isPersonal)
            && $0.isListedOnVinted
            && $0.quantity > 0
        }
    }

    static func toPublishItems(items: [StockItem], workspace: WorkspaceScope) -> [StockItem] {
        items.filter {
            workspace.matches(isPersonal: $0.isPersonal)
            && !$0.isListedOnVinted
            && !$0.vintedExcludedFromQueue
            && $0.quantity > 0
        }
        .sorted { $0.effectiveVintedPriceEUR > $1.effectiveVintedPriceEUR }
    }

    /// Articles en stock triés par prix Vinted décroissant (sélecteurs Favoris / Négociation).
    static func saleCandidates(items: [StockItem]) -> [StockItem] {
        items.filter { $0.quantity > 0 }
            .sorted { $0.effectiveVintedPriceEUR > $1.effectiveVintedPriceEUR }
    }

    static func staleItems(items: [StockItem], workspace: WorkspaceScope, thresholdDays: Int = 21, now: Date = Date()) -> [StockItem] {
        staleItems(fromOnline: onlineItems(items: items, workspace: workspace), thresholdDays: thresholdDays, now: now)
    }

    /// Same result as `staleItems(items:...)`, reusing an already computed `onlineItems` list.
    static func staleItems(fromOnline online: [StockItem], thresholdDays: Int = 21, now: Date = Date()) -> [StockItem] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -max(1, thresholdDays), to: now) ?? now
        return online
            .filter { $0.vintedAgeAnchorDate <= cutoff }
            .sorted { $0.vintedAgeAnchorDate < $1.vintedAgeAnchorDate }
    }

    static func snapshot(
        items: [StockItem],
        sales: [SaleRecord],
        parcels: [Parcel],
        workspace: WorkspaceScope,
        staleThresholdDays: Int = 21,
        now: Date = Date()
    ) -> VintedDressingSnapshot {
        let online = onlineItems(items: items, workspace: workspace)
        return snapshot(
            online: online,
            toPublish: toPublishItems(items: items, workspace: workspace),
            stale: staleItems(fromOnline: online, thresholdDays: staleThresholdDays, now: now),
            doubleSale: doubleSaleItems(items: items, workspace: workspace),
            sales: sales,
            parcels: parcels,
            workspace: workspace,
            now: now
        )
    }

    /// Builds the snapshot from lists already filtered for `workspace` (no extra pass on the inventory).
    static func snapshot(
        online: [StockItem],
        toPublish: [StockItem],
        stale: [StockItem],
        doubleSale: [StockItem],
        sales: [SaleRecord],
        parcels: [Parcel],
        workspace: WorkspaceScope,
        now: Date = Date()
    ) -> VintedDressingSnapshot {
        let onlineValue = online.reduce(0.0) { $0 + $1.effectiveVintedPriceEUR * Double(max(1, $1.quantity)) }

        let monthStart = Calendar.current.dateInterval(of: .month, for: now)?.start ?? now
        let monthSales = sales.filter {
            $0.channel == .vinted && workspace.matches(isPersonal: $0.isPersonal) && $0.date >= monthStart
        }
        let monthRev = monthSales.reduce(0.0) { $0 + $1.grossAmountEUR }
        let monthProfit = monthSales.reduce(0.0) { $0 + $1.netProfitBeforeTaxEUR }

        let yearStart = Calendar.current.dateInterval(of: .year, for: now)?.start ?? now
        let personalYear = sales.filter {
            $0.channel == .vinted && $0.isPersonal && $0.date >= yearStart
        }

        let toShip = parcels.filter { $0.status == .toPrepare || $0.status == .packed }.count

        return VintedDressingSnapshot(
            onlineCount: online.count,
            onlineValueEUR: (onlineValue * 100).rounded() / 100,
            toPublishCount: toPublish.count,
            staleCount: stale.count,
            toShipCount: toShip,
            doubleSaleCount: doubleSale.count,
            monthRevenueEUR: (monthRev * 100).rounded() / 100,
            monthProfitEUR: (monthProfit * 100).rounded() / 100,
            personalYearSalesCount: personalYear.count,
            personalYearRevenueEUR: (personalYear.reduce(0.0) { $0 + $1.grossAmountEUR } * 100).rounded() / 100
        )
    }
}

// MARK: - Smart Pricing, Offer Advisor, Bundle Builder, Relist Planner (Ideas 5, 6, 7, 10)

struct VintedPriceOption: Identifiable, Equatable {
    enum Kind: String {
        case quick = "Vente rapide"
        case market = "Marché"
        case patient = "Patient"
    }
    let kind: Kind
    let priceEUR: Double
    let netProfitEUR: Double
    let marginPercent: Double?
    var id: String { kind.rawValue }
}

enum VintedPricing {
    static func netProfit(
        priceEUR: Double,
        purchaseEUR: Double,
        supplyEUR: Double = 0.40,
        urssafRatePercent: Double = 12.3,
        isPersonal: Bool
    ) -> Double {
        let urssaf = isPersonal ? 0.0 : priceEUR * (urssafRatePercent / 100.0)
        return ((priceEUR - purchaseEUR - supplyEUR - urssaf) * 100).rounded() / 100
    }

    static func options(
        quickEUR: Double,
        marketEUR: Double,
        mintEUR: Double,
        purchaseEUR: Double,
        supplyEUR: Double = 0.40,
        urssafRatePercent: Double = 12.3,
        isPersonal: Bool
    ) -> [VintedPriceOption] {
        let baseMarket = max(0, marketEUR)
        let qBase = quickEUR > 0 ? quickEUR : baseMarket * 0.88
        let mBase = baseMarket
        let pBase = mintEUR > 0 ? mintEUR : baseMarket * 1.20

        let triples: [(VintedPriceOption.Kind, Double, Bool)] = [
            (.quick, qBase, false),
            (.market, mBase, true),
            (.patient, pBase, false)
        ]

        return triples.compactMap { kind, raw, addNego in
            guard raw > 0 else { return nil }
            let price = VintedScriptProvider.psychologicalPrice(from: raw, addNegotiationBuffer: addNego)
            let net = netProfit(priceEUR: price, purchaseEUR: purchaseEUR, supplyEUR: supplyEUR,
                                urssafRatePercent: urssafRatePercent, isPersonal: isPersonal)
            let margin: Double? = purchaseEUR > 0 ? ((net / max(0.01, price)) * 100).rounded() : nil
            return VintedPriceOption(kind: kind, priceEUR: price, netProfitEUR: net, marginPercent: margin)
        }
    }
}

struct VintedOfferVerdict: Equatable {
    enum Decision: String {
        case accept = "Accepter"
        case counter = "Contre-offre"
        case decline = "Refuser"
    }
    let decision: Decision
    let offeredEUR: Double
    let floorEUR: Double
    let counterEUR: Double?
    let netProfitEUR: Double
    let discountPercent: Double
}

enum VintedOfferAdvisor {
    static func evaluate(
        offerEUR: Double,
        listPriceEUR: Double,
        purchaseEUR: Double,
        supplyEUR: Double = 0.40,
        urssafRatePercent: Double = 12.3,
        isPersonal: Bool,
        minMarginPercent: Double = 15.0,
        listFloorRatio: Double = 0.80
    ) -> VintedOfferVerdict {
        let urssafRatio = isPersonal ? 0.0 : (urssafRatePercent / 100.0)
        let divisor = max(0.2, 1.0 - urssafRatio - (minMarginPercent / 100.0))
        let costFloor = (purchaseEUR + supplyEUR) / divisor
        let listFloor = listPriceEUR * listFloorRatio
        let floor = max(1.0, (max(costFloor, listFloor) * 100).rounded() / 100)

        let net = VintedPricing.netProfit(
            priceEUR: offerEUR,
            purchaseEUR: purchaseEUR,
            supplyEUR: supplyEUR,
            urssafRatePercent: urssafRatePercent,
            isPersonal: isPersonal
        )
        let discount = listPriceEUR > 0 ? max(0, ((listPriceEUR - offerEUR) / listPriceEUR) * 100.0) : 0

        if offerEUR >= floor && net >= 0 {
            return VintedOfferVerdict(decision: .accept, offeredEUR: offerEUR, floorEUR: floor,
                                      counterEUR: nil, netProfitEUR: net, discountPercent: discount)
        }

        let midpoint = (offerEUR + max(listPriceEUR, floor)) / 2.0
        let rawCounter = max(floor, VintedScriptProvider.psychologicalPrice(from: max(floor, midpoint)))
        let counter = (rawCounter * 100).rounded() / 100

        if offerEUR >= floor * 0.85 {
            return VintedOfferVerdict(decision: .counter, offeredEUR: offerEUR, floorEUR: floor,
                                      counterEUR: counter, netProfitEUR: net, discountPercent: discount)
        }
        return VintedOfferVerdict(decision: .decline, offeredEUR: offerEUR, floorEUR: floor,
                                  counterEUR: counter, netProfitEUR: net, discountPercent: discount)
    }
}

struct VintedBundleQuote: Equatable {
    let itemIDs: [UUID]
    let listTotalEUR: Double
    let discountPercent: Double
    let finalPriceEUR: Double
    let perItemPriceEUR: [UUID: Double]
    let netProfitEUR: Double
    let marginPercent: Double
}

enum VintedBundleBuilder {
    static let defaultTiers: [Int: Double] = [2: 5, 3: 10, 5: 15]

    static func suggestedDiscount(for count: Int, tiers: [Int: Double] = defaultTiers) -> Double {
        let matched = tiers.keys.filter { count >= $0 }.max()
        return matched.flatMap { tiers[$0] } ?? 0
    }

    static func hasMixedWorkspaces(_ items: [StockItem]) -> Bool {
        let personalCount = items.filter(\.isPersonal).count
        return personalCount > 0 && personalCount < items.count
    }

    static func quote(
        items: [StockItem],
        discountPercent: Double,
        supplyEUR: Double = 0.60,
        urssafRatePercent: Double = 12.3,
        isPersonal: Bool
    ) -> VintedBundleQuote {
        let listTotal = items.reduce(0.0) { $0 + $1.effectiveVintedPriceEUR }
        let rawFinal = max(0, listTotal * (1.0 - discountPercent / 100.0))
        let finalPrice = rawFinal > 0 ? VintedScriptProvider.psychologicalPrice(from: rawFinal) : 0
        let totalPurchase = items.reduce(0.0) { $0 + $1.purchasePriceUnit }

        var perItem: [UUID: Double] = [:]
        var allocatedCents = 0
        let targetCents = Int((finalPrice * 100).rounded())
        for (idx, item) in items.enumerated() {
            if idx == items.count - 1 {
                perItem[item.id] = Double(max(0, targetCents - allocatedCents)) / 100.0
            } else {
                let share = listTotal > 0 ? (item.effectiveVintedPriceEUR / listTotal) : (1.0 / Double(max(1, items.count)))
                let cents = Int((Double(targetCents) * share).rounded())
                allocatedCents += cents
                perItem[item.id] = Double(cents) / 100.0
            }
        }

        let net = VintedPricing.netProfit(
            priceEUR: finalPrice,
            purchaseEUR: totalPurchase,
            supplyEUR: supplyEUR,
            urssafRatePercent: urssafRatePercent,
            isPersonal: isPersonal
        )
        let margin = finalPrice > 0 ? (net / finalPrice) * 100.0 : 0

        return VintedBundleQuote(
            itemIDs: items.map(\.id),
            listTotalEUR: (listTotal * 100).rounded() / 100,
            discountPercent: discountPercent,
            finalPriceEUR: finalPrice,
            perItemPriceEUR: perItem,
            netProfitEUR: net,
            marginPercent: margin
        )
    }

    static func buyerMessage(for quote: VintedBundleQuote, items: [StockItem]) -> String {
        let lines = items.map { "• \($0.name)\($0.cardNumber.map { " #\($0)" } ?? "") (\($0.condition.code))" }
            .joined(separator: "\n")
        return """
        Bonjour ! Voici le récapitulatif de votre lot (\(items.count) articles) :
        \(lines)

        Remise lot appliquée : -\(Int(quote.discountPercent)) %
        Total proposé : \(quote.finalPriceEUR.formattedEUR()) (hors frais Vinted)
        Envoi groupé et protégé sous 24/48h !
        """
    }
}

enum VintedRelistPlanner {
    static func loweredPrice(currentEUR: Double, percent: Double, floorEUR: Double) -> Double {
        guard currentEUR > 0 else { return floorEUR }
        let reduced = VintedScriptProvider.psychologicalPrice(from: currentEUR * (1.0 - percent / 100.0))
        return max(floorEUR, reduced)
    }
}
