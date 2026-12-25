import SwiftUI

/// One thing to do now. The feed is computed from the store, never persisted.
struct NexusTask: Identifiable, Equatable {
    enum Kind: String {
        case ship, list, requote, devinRetry, gmail, payout
    }

    let kind: Kind
    let title: String
    let detail: String
    let count: Int
    let icon: String
    let tint: Color
    let actionTitle: String
    var id: String { kind.rawValue }
}

/// Builds the action feed: shipping, listings, quotes, Devin retries, Gmail import and payouts.
enum NexusFeedEngine {
    static let snoozeKey = "pv.nexus.snoozed.v1"

    static func tasks(items: [StockItem], parcels: [Parcel], sales: [SaleRecord], failedPhotos: Int,
                      lastGmailSync: Date?, workspace: WorkspaceScope, now: Date = Date()) -> [NexusTask] {
        var tasks: [NexusTask] = []
        let held = items.filter { $0.quantity > 0 && workspace.matches(isPersonal: $0.isPersonal) }

        let toShip = parcels.filter { $0.status == .toPrepare || $0.status == .packed }
        if !toShip.isEmpty {
            let late = toShip.filter { ($0.shipByDate ?? .distantFuture) < now }.count
            tasks.append(NexusTask(kind: .ship, title: "À expédier",
                                   detail: late > 0 ? "\(late) en retard · \(toShip.first?.recipientName ?? "")" : (toShip.first?.recipientName ?? "Colis prêts à partir"),
                                   count: toShip.count, icon: "shippingbox.fill", tint: late > 0 ? KardsTokens.loss : KardsTokens.warning,
                                   actionTitle: "Préparer"))
        }

        let unlisted = held.filter { !$0.isPersonal && !$0.isListedOnVinted && !$0.isListedOnCardmarket && $0.effectiveValuationUnit >= 5 }
        if !unlisted.isEmpty {
            let value = unlisted.reduce(0) { $0 + $1.totalMarketValue }
            tasks.append(NexusTask(kind: .list, title: "À mettre en vente", detail: "\(value.formattedEUR()) qui dorment en stock",
                                   count: unlisted.count, icon: "tag.fill", tint: KardsTokens.vinted, actionTitle: "Préparer les annonces"))
        }

        let stale = held.filter {
            !$0.isManualPriceOverride && ($0.marketQuoteUnit <= 0 || ($0.lastQuoteUpdate.map { now.timeIntervalSince($0) > 7 * 86_400 } ?? true))
        }
        if !stale.isEmpty {
            let sealed = stale.filter { $0.itemType == .sealedProduct }.count
            tasks.append(NexusTask(kind: .requote, title: "À recoter",
                                   detail: sealed > 0 ? "\(sealed) scellé(s) à corriger à la main" : "Cotes de plus de 7 jours ou absentes",
                                   count: stale.count, icon: "arrow.triangle.2.circlepath", tint: KardsTokens.info, actionTitle: "Recoter"))
        }

        if failedPhotos > 0 {
            tasks.append(NexusTask(kind: .devinRetry, title: "Photos Devin en échec", detail: "À renvoyer depuis Photos envoyées",
                                   count: failedPhotos, icon: "exclamationmark.arrow.circlepath", tint: KardsTokens.loss, actionTitle: "Ouvrir"))
        }

        if workspace != .perso, lastGmailSync.map({ now.timeIntervalSince($0) > 12 * 3600 }) ?? true {
            tasks.append(NexusTask(kind: .gmail, title: "Ventes Gmail", detail: lastGmailSync.map { "Dernier import \($0.formatted(.relative(presentation: .named)))" } ?? "Jamais importées",
                                   count: 0, icon: "envelope.badge.fill", tint: KardsTokens.accent(workspace), actionTitle: "Importer"))
        }

        let pending = sales.filter { $0.payoutStatusRaw == "pending" && !$0.isPersonal && now.timeIntervalSince($0.date) > 3 * 86_400 }
        if !pending.isEmpty, workspace != .perso {
            let amount = pending.reduce(0) { $0 + $1.grossAmountEUR }
            tasks.append(NexusTask(kind: .payout, title: "Paiements à confirmer", detail: "\(amount.formattedEUR()) en attente depuis plus de 3 jours",
                                   count: pending.count, icon: "banknote.fill", tint: KardsTokens.gain, actionTitle: "Vérifier"))
        }
        return tasks
    }

    static func snoozed(_ raw: String, now: Date = Date()) -> Set<String> {
        guard let data = raw.data(using: .utf8) else { return [] }
        do {
            let map = try JSONDecoder().decode([String: Double].self, from: data)
            return Set(map.filter { $0.value > now.timeIntervalSince1970 }.keys)
        } catch {
            return []
        }
    }

    static func snooze(_ id: String, in raw: String, hours: Double = 24) -> String {
        var map: [String: Double] = [:]
        if let data = raw.data(using: .utf8) {
            do { map = try JSONDecoder().decode([String: Double].self, from: data) } catch { map = [:] }
        }
        map[id] = Date().addingTimeInterval(hours * 3600).timeIntervalSince1970
        do {
            return String(decoding: try JSONEncoder().encode(map), as: UTF8.self)
        } catch {
            return raw
        }
    }
}
