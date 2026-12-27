import SwiftUI
import SwiftData

// MARK: - Predictive Dynamic Command Bar (Idea #1 · v8.0)

enum PredictiveChipAction: Identifiable, Equatable, Sendable {
    case prepareParcels(count: Int)
    case editLatestVideo(videoID: UUID)
    case raiseUnderpricedCards(count: Int)
    case openDevinScanner(channel: DevinCardChannel)
    case openBrocanteStealth

    var id: String {
        switch self {
        case .prepareParcels(let c): return "parcels_\(c)"
        case .editLatestVideo(let id): return "vid_\(id.uuidString)"
        case .raiseUnderpricedCards(let c): return "arb_\(c)"
        case .openDevinScanner(let ch): return "devin_\(ch.rawValue)"
        case .openBrocanteStealth: return "brocante"
        }
    }

    var title: String {
        switch self {
        case .prepareParcels(let c): return "Préparer \(c) colis"
        case .editLatestVideo: return "Monter vidéo 9:16"
        case .raiseUnderpricedCards(let c): return "Arbitrage +\(c) cartes"
        case .openDevinScanner(let ch): return "Devin \(ch.rawValue)"
        case .openBrocanteStealth: return "Mode Brocante"
        }
    }

    var icon: String {
        switch self {
        case .prepareParcels: return "shippingbox.fill"
        case .editLatestVideo: return "wand.and.stars"
        case .raiseUnderpricedCards: return "bolt.badge.a.fill"
        case .openDevinScanner: return "sparkles"
        case .openBrocanteStealth: return "banknote.fill"
        }
    }
}

enum PredictiveChipEngine {
    nonisolated static func topChips(
        pendingParcels: Int,
        underpricedCount: Int,
        latestUneditedVideoID: UUID?,
        preferJapaneseChannel: Bool
    ) -> [PredictiveChipAction] {
        var result: [PredictiveChipAction] = []
        if pendingParcels > 0 { result.append(.prepareParcels(count: pendingParcels)) }
        if underpricedCount > 0 { result.append(.raiseUnderpricedCards(count: underpricedCount)) }
        if let vid = latestUneditedVideoID { result.append(.editLatestVideo(videoID: vid)) }
        result.append(.openDevinScanner(channel: preferJapaneseChannel ? .jp : .fr))
        result.append(.openBrocanteStealth)
        return Array(result.prefix(3))
    }
}
