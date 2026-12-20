import Foundation
import SwiftData

/// Versioned JSON contract shared between KARDS, VintedBridgeView v2, KardsSafariExtension (iOS), and Chrome Desktop MV3.
struct KardsBridgeListingPayload: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let sku: String
    let name: String
    let title: String
    let description: String
    let priceEUR: Double
    let floorEUR: Double
    let platform: String // "vinted" | "cardmarket"
    let conditionCode: String
}

struct KardsBridgeReplyPayload: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let title: String
    let body: String
    let category: String
}

struct KardsBridgeOutgoing: Codable, Equatable, Sendable {
    var schemaVersion: Int = 1
    var updatedAt: Date = Date()
    var publishQueue: [KardsBridgeListingPayload]
    var quickReplies: [KardsBridgeReplyPayload]
    var dailyCap: Int
    var todayActions: Int
}

struct KardsBridgeIncomingEvent: Codable, Identifiable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable {
        case capturedListingURL
        case capturedSale
        case capturedOffer
        case capturedMetrics
    }
    var id: UUID = UUID()
    var kind: Kind
    var platform: String
    var stockItemId: UUID?
    var url: String?
    var title: String?
    var amountEUR: Double?
    var buyerName: String?
    var orderRef: String?
    var viewsCount: Int?
    var favoritesCount: Int?
    var capturedAt: Date = Date()
}

@MainActor
enum KardsBridgeProtocol {
    static let appGroupId = "group.com.pokevault.ultra"

    private static var sharedDirectory: URL {
        if let groupURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupId) {
            let dir = groupURL.appendingPathComponent("KardsBridge", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            return dir
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("KardsBridge", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static var outgoingFileURL: URL { sharedDirectory.appendingPathComponent("kards_bridge_outgoing.json") }
    static var incomingFileURL: URL { sharedDirectory.appendingPathComponent("kards_bridge_incoming.json") }

    @discardableResult
    static func syncOutgoing(
        items: [StockItem],
        workspace: WorkspaceScope,
        urssafRatePercent: Double,
        store: KardsSuiteStore = .shared,
        replies: [VintedReply]? = nil
    ) -> KardsBridgeOutgoing {
        let resolvedReplies = replies ?? VintedReplyLibrary.shared.replies
        let queueItems = items
            .filter { workspace.matches(isPersonal: $0.isPersonal) && $0.quantity > 0 && !$0.vintedExcludedFromQueue }
            .sorted { $0.effectiveValuationUnit > $1.effectiveValuationUnit }
            .prefix(25)

        var payloads: [KardsBridgeListingPayload] = []
        for item in queueItems {
            for platform in KardsResalePlatform.allCases {
                let draft = CrosslistEngine.buildDraft(for: item, platform: platform, templates: store.state.customTemplates)
                let floor = VintedOfferAdvisor.evaluate(
                    offerEUR: draft.suggestedPriceEUR,
                    listPriceEUR: draft.suggestedPriceEUR,
                    purchaseEUR: item.purchasePriceUnit,
                    urssafRatePercent: urssafRatePercent,
                    isPersonal: item.isPersonal
                ).floorEUR
                payloads.append(KardsBridgeListingPayload(
                    id: item.id,
                    sku: item.resolvedSKU,
                    name: item.name,
                    title: draft.title,
                    description: draft.body,
                    priceEUR: draft.suggestedPriceEUR,
                    floorEUR: floor,
                    platform: platform.rawValue,
                    conditionCode: draft.conditionCode
                ))
            }
        }

        let replyPayloads = resolvedReplies.map {
            KardsBridgeReplyPayload(id: $0.id, title: $0.title, body: $0.body, category: $0.category)
        }
        let outgoing = KardsBridgeOutgoing(
            publishQueue: payloads,
            quickReplies: replyPayloads,
            dailyCap: store.activeDailyCap,
            todayActions: store.todayActionCount()
        )
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(outgoing) {
            try? data.write(to: outgoingFileURL, options: .atomic)
        }
        return outgoing
    }

    static func outgoingJSONString() -> String {
        (try? String(contentsOf: outgoingFileURL, encoding: .utf8)) ?? "{\"schemaVersion\":1,\"publishQueue\":[],\"quickReplies\":[]}"
    }

    static func consumeIncomingEvents() -> [KardsBridgeIncomingEvent] {
        guard let data = try? Data(contentsOf: incomingFileURL) else { return [] }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let events = (try? dec.decode([KardsBridgeIncomingEvent].self, from: data)) ?? []
        try? FileManager.default.removeItem(at: incomingFileURL)
        return events
    }

    static func appendIncomingEvent(_ event: KardsBridgeIncomingEvent) {
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        var current: [KardsBridgeIncomingEvent] = []
        if let data = try? Data(contentsOf: incomingFileURL),
           let existing = try? dec.decode([KardsBridgeIncomingEvent].self, from: data) {
            current = existing
        }
        current.append(event)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        if let out = try? enc.encode(current) {
            try? out.write(to: incomingFileURL, options: .atomic)
        }
    }

    static func applyIncomingEvent(
        _ event: KardsBridgeIncomingEvent,
        items: [StockItem],
        context: ModelContext
    ) -> String? {
        switch event.kind {
        case .capturedListingURL:
            guard let id = event.stockItemId, let item = items.first(where: { $0.id == id }), let url = event.url else { return nil }
            if event.platform == KardsResalePlatform.cardmarket.rawValue {
                item.cardmarketURL = url
                item.cardmarketStatus = .online
                item.cardmarketListedAt = Date()
            } else {
                item.vintedListingURL = url
                item.vintedStatus = .online
                item.vintedListedAt = item.vintedListedAt ?? Date()
                item.vintedLastRefreshAt = Date()
            }
            item.updatedAt = Date()
            KardsPersistence.save(context)
            KardsSuiteStore.shared.recordDailyAction()
            return "Annonce \(event.platform.capitalized) liée à \(item.name)"

        case .capturedMetrics:
            guard let id = event.stockItemId, let item = items.first(where: { $0.id == id }) else { return nil }
            if let v = event.viewsCount { item.vintedViewsCount = v }
            if let f = event.favoritesCount { item.vintedFavoritesCount = f }
            item.updatedAt = Date()
            KardsPersistence.save(context)
            return "Stats mises à jour pour \(item.name)"

        case .capturedSale, .capturedOffer:
            return nil
        }
    }
}
