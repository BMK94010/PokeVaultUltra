import Foundation

// MARK: - Live Booster & Quotes Profitability State

struct OBSLiveHit: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let cardName: String
    let setName: String
    let quoteEUR: Double
    let timestamp: Date
}

struct OBSLiveOverlayState: Codable, Equatable, Sendable {
    var boosterTitle: String = "Booster 30e Anniversaire"
    var boosterStartPriceEUR: Double = 5.50
    var boostersCount: Int = 1
    var hits: [OBSLiveHit] = []
    var soundEnabled: Bool = true
    var updatedAt: Date = Date()

    var totalCostEUR: Double {
        max(0, boosterStartPriceEUR) * Double(max(1, boostersCount))
    }

    var totalQuotesEUR: Double {
        hits.reduce(0) { $0 + max(0, $1.quoteEUR) }
    }

    var netProfitEUR: Double {
        totalQuotesEUR - totalCostEUR
    }

    var isProfitable: Bool {
        netProfitEUR >= 0
    }

    var roiPercent: Double {
        guard totalCostEUR > 0 else { return 0 }
        return (netProfitEUR / totalCostEUR) * 100.0
    }

    var progressToBreakEven: Double {
        guard totalCostEUR > 0 else { return totalQuotesEUR > 0 ? 1.0 : 0.0 }
        return min(1.0, max(0.0, totalQuotesEUR / totalCostEUR))
    }

    var topHits: [OBSLiveHit] {
        Array(hits.sorted { $0.quoteEUR > $1.quoteEUR }.prefix(3))
    }

    var recapText: String {
        let sign = netProfitEUR >= 0 ? "+" : ""
        let verdict = isProfitable ? "RENTABLE" : "PAS RENTABLE"
        let topStr = topHits.isEmpty
            ? "Aucun hit majeur"
            : topHits.map { "• \($0.cardName) : \(String(format: "%.2f €", $0.quoteEUR))" }.joined(separator: "\n")
        return """
        RECAP OUVERTURE POKEPOKA — \(boosterTitle) ×\(boostersCount)
        Coût départ : \(String(format: "%.2f €", totalCostEUR))
        Total cotes : \(String(format: "%.2f €", totalQuotesEUR))
        Bilan : \(sign)\(String(format: "%.2f €", netProfitEUR)) (\(String(format: "%.0f%%", roiPercent))) — \(verdict)

        Top Hits :
        \(topStr)

        pokepoka.com · FR · JP · Scellés
        """
    }
}
