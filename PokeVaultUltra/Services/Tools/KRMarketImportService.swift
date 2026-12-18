import Foundation

// MARK: - Korean (KR) Market Card Database Importer (v7.0 · Strict Pro Scope)

struct KRMarketCardRecord: Codable, Identifiable, Equatable, Sendable {
    var id: String { listingId }
    let listingId: String
    let listingUrl: String
    let sellerName: String
    let language: String
    let authenticityFlag: String
    let isKrExclusive: Bool?
    let cardNameKr: String
    let cardNameEn: String?
    let cardNameFr: String?
    let setCode: String?
    let cardNumber: String?
    let rarity: String?
    let era: String?
    let conditionGrade: String
    let conditionConfidence: String
    let scoreEdges: Int?
    let scoreCorners: Int?
    let scoreSurface: Int?
    let scoreCentering: Int?
    let conditionNotes: String?
    let priceKrw: Int
    let fxRate: Double?
    let landedCostEur: Double
    let baseNmQuoteEur: Double
    let adjustedQuoteEur: Double
    let netProfitEur: Double
    let roiPercent: Double
    let liquidity: String?
    let buyDecision: String
    let photoFrontUrl: String?
    let photoBackUrl: String?
    let analyzedAt: String?
}

struct KRMarketImportReport: Equatable, Sendable {
    var totalRead: Int = 0
    var validKRCount: Int = 0
    var buyRecommendedCount: Int = 0
    var skippedNonKR: Int = 0
    var skippedSuspect: Int = 0
    var skippedDuplicates: Int = 0
    var totalEstimatedProfitEUR: Double = 0.0
}

enum KRMarketImportService {
    /// Decodes and strictly validates a JSON array produced by the KR photo-grading pipeline.
    nonisolated static func decodeAndValidate(from jsonData: Data) throws -> ([KRMarketCardRecord], KRMarketImportReport) {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let raw = try decoder.decode([KRMarketCardRecord].self, from: jsonData)

        var report = KRMarketImportReport(totalRead: raw.count)
        var seen = Set<String>()
        var valid: [KRMarketCardRecord] = []

        for item in raw {
            guard item.language.uppercased() == "KR" else {
                report.skippedNonKR += 1
                continue
            }
            guard item.authenticityFlag.uppercased() != "SUSPECT" else {
                report.skippedSuspect += 1
                continue
            }
            guard !seen.contains(item.listingId) else {
                report.skippedDuplicates += 1
                continue
            }
            seen.insert(item.listingId)
            valid.append(item)
            report.validKRCount += 1
            if item.buyDecision.uppercased() == "ACHETER" {
                report.buyRecommendedCount += 1
                report.totalEstimatedProfitEUR += max(0, item.netProfitEur)
            }
        }

        valid.sort { $0.netProfitEur > $1.netProfitEur }
        return (valid, report)
    }
}
