import Foundation
import SwiftData
import UserNotifications
import Observation
import UIKit

// MARK: - Single Vinted Sale Flow (Ideas 11, 13, 18)

enum VintedSaleError: LocalizedError {
    case duplicateOrderRef(String)
    case insufficientStock

    var errorDescription: String? {
        switch self {
        case .duplicateOrderRef(let ref): return "Commande \(ref) déjà enregistrée."
        case .insufficientStock: return "Stock insuffisant pour enregistrer cette vente."
        }
    }
}

struct VintedSaleUndoSnapshot {
    let sale: SaleRecord
    let parcel: Parcel
    let item: StockItem
    let previousQty: Int
    let previousStatusRaw: String?
    let previousIsListed: Bool
    let client: ClientContact?
    let clientWasCreated: Bool
    let previousClientSpend: Double
    let previousClientOrders: Int
    let previousClientLastOrder: Date?
}

enum VintedShippingPlanner {
    static func addBusinessDays(_ days: Int, to start: Date) -> Date {
        let cal = Calendar.current
        var remaining = max(0, days)
        var current = start
        while remaining > 0 {
            guard let next = cal.date(byAdding: .day, value: 1, to: current) else { break }
            current = next
            let weekday = cal.component(.weekday, from: current)
            if weekday != 1 && weekday != 7 { // exclude Sunday (1) & Saturday (7)
                remaining -= 1
            }
        }
        return current
    }

    static func scheduleShipReminder(for parcel: Parcel) {
        guard let shipBy = parcel.shipByDate else { return }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            let schedule = {
                let cal = Calendar.current
                let eve = cal.date(byAdding: .day, value: -1, to: shipBy) ?? shipBy
                var comps = cal.dateComponents([.year, .month, .day], from: eve)
                comps.hour = 18
                comps.minute = 0
                let content = UNMutableNotificationContent()
                content.title = "Colis Vinted à déposer demain"
                content.body = parcel.saleSummary.isEmpty ? "Pense à déposer ton colis Vinted avant la date limite." : parcel.saleSummary
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                let req = UNNotificationRequest(identifier: "vinted-ship-\(parcel.id.uuidString)", content: content, trigger: trigger)
                center.add(req)
            }
            if settings.authorizationStatus == .authorized {
                schedule()
            } else if settings.authorizationStatus == .notDetermined {
                center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
                    if granted { schedule() }
                }
            }
        }
    }

    static func cancelShipReminder(for parcelId: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["vinted-ship-\(parcelId.uuidString)"])
    }
}

@MainActor
enum VintedSaleRecorder {
    static func record(
        item: StockItem,
        priceEUR: Double,
        quantity: Int = 1,
        buyerHandle: String = "",
        orderRef: String? = nil,
        carrier: String = "Mondial Relay",
        supplyCostEUR: Double = 0.40,
        businessDaysToShip: Int = 2,
        existingSales: [SaleRecord],
        existingClients: [ClientContact],
        context: ModelContext
    ) throws -> VintedSaleUndoSnapshot {
        let trimmedRef = orderRef?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let ref = trimmedRef, !ref.isEmpty,
           existingSales.contains(where: { ($0.vintedOrderRef ?? "").caseInsensitiveCompare(ref) == .orderedSame }) {
            throw VintedSaleError.duplicateOrderRef(ref)
        }
        guard item.quantity >= quantity, quantity > 0 else {
            throw VintedSaleError.insufficientStock
        }

        let prevQty = item.quantity
        let prevStatusRaw = item.vintedStatusRaw
        let prevIsListed = item.isListedOnVinted

        // Find or create buyer contact
        let cleanBuyer = buyerHandle.trimmingCharacters(in: .whitespacesAndNewlines)
        var client: ClientContact? = nil
        var clientCreated = false
        var prevSpend = 0.0
        var prevOrders = 0
        var prevLastOrder: Date? = nil

        if !cleanBuyer.isEmpty {
            let norm = cleanBuyer.normalizedForSearch
            if let existing = existingClients.first(where: {
                $0.handle.normalizedForSearch == norm || $0.name.normalizedForSearch == norm
            }) {
                client = existing
                prevSpend = existing.totalSpentEUR
                prevOrders = existing.orderCount
                prevLastOrder = existing.lastOrderAt
                existing.totalSpentEUR += priceEUR
                existing.orderCount += 1
                existing.lastOrderAt = Date()
            } else {
                let created = ClientContact(
                    name: cleanBuyer,
                    handle: cleanBuyer,
                    platform: .vinted,
                    totalSpentEUR: priceEUR,
                    orderCount: 1
                )
                created.lastOrderAt = Date()
                context.insert(created)
                client = created
                clientCreated = true
            }
        }

        // Create parcel
        let parcel = Parcel(
            trackingNumber: "",
            carrier: carrier,
            status: .toPrepare,
            recipientName: cleanBuyer,
            saleSummary: "\(item.name) · \(priceEUR.formattedEUR())",
            notes: trimmedRef.map { "Commande Vinted \($0)" } ?? "Vente Vinted"
        )
        parcel.shipByDate = VintedShippingPlanner.addBusinessDays(businessDaysToShip, to: Date())
        context.insert(parcel)

        // Create sale
        let year = Calendar.current.component(.year, from: Date())
        let sale = SaleRecord(
            receiptNumber: "VNT-\(year)-\(Int.random(in: 1000...9999))",
            date: Date(),
            itemId: item.id,
            itemName: item.name,
            setName: item.setName,
            quantitySold: quantity,
            grossAmountEUR: (priceEUR * 100).rounded() / 100,
            platformFeesEUR: 0.0,
            shippingCostEUR: 0.0,
            supplyCostEUR: supplyCostEUR,
            unitPurchaseCostEUR: item.purchasePriceUnit,
            channel: .vinted,
            buyerName: cleanBuyer,
            clientId: client?.id,
            parcelId: parcel.id,
            notes: "Vente Vinted"
        )
        sale.isPersonal = item.isPersonal
        sale.vintedOrderRef = trimmedRef
        context.insert(sale)
        parcel.saleRecordId = sale.id

        // Update stock
        item.quantity = max(0, item.quantity - quantity)
        if item.quantity == 0 {
            item.vintedStatus = .sold
        }
        item.updatedAt = Date()

        try context.save()
        VintedShippingPlanner.scheduleShipReminder(for: parcel)

        return VintedSaleUndoSnapshot(
            sale: sale,
            parcel: parcel,
            item: item,
            previousQty: prevQty,
            previousStatusRaw: prevStatusRaw,
            previousIsListed: prevIsListed,
            client: client,
            clientWasCreated: clientCreated,
            previousClientSpend: prevSpend,
            previousClientOrders: prevOrders,
            previousClientLastOrder: prevLastOrder
        )
    }

    static func undo(_ snap: VintedSaleUndoSnapshot, context: ModelContext) {
        VintedShippingPlanner.cancelShipReminder(for: snap.parcel.id)
        snap.item.quantity = snap.previousQty
        snap.item.vintedStatusRaw = snap.previousStatusRaw
        snap.item.isListedOnVinted = snap.previousIsListed
        snap.item.updatedAt = Date()

        if let client = snap.client {
            if snap.clientWasCreated {
                context.delete(client)
            } else {
                client.totalSpentEUR = snap.previousClientSpend
                client.orderCount = snap.previousClientOrders
                client.lastOrderAt = snap.previousClientLastOrder
            }
        }
        context.delete(snap.parcel)
        context.delete(snap.sale)
        KardsPersistence.save(context)
    }
}

// MARK: - Listing Matcher for Email Import (Idea 12)

enum VintedListingMatcher {
    static func candidates(for queryTitle: String, in items: [StockItem], limit: Int = 3) -> [StockItem] {
        let tokens = Set(
            queryTitle.normalizedForSearch
                .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                .map(String.init)
                .filter { $0.count >= 2 }
        )
        guard !tokens.isEmpty else { return Array(items.prefix(limit)) }

        return items
            .filter { $0.quantity > 0 }
            .map { item -> (StockItem, Double) in
                let hay = "\(item.name) \(item.setName) \(item.cardNumber ?? "") \(item.condition.code)"
                    .normalizedForSearch
                let hayTokens = Set(hay.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
                let overlap = Double(tokens.intersection(hayTokens).count)
                var score = overlap / Double(max(1, tokens.count))
                if item.isListedOnVinted { score += 0.25 }
                if let num = item.cardNumber, !num.isEmpty, queryTitle.contains(num) { score += 0.4 }
                return (item, score)
            }
            .filter { $0.1 > 0.15 }
            .sorted { $0.1 > $1.1 }
            .prefix(limit)
            .map(\.0)
    }
}

// MARK: - Vinted Analytics (Idea 17)

struct VintedSetStat: Equatable, Identifiable {
    let setName: String
    let count: Int
    let revenueEUR: Double
    var id: String { setName }
}

struct VintedMonthlyStat: Equatable, Identifiable {
    let month: String
    let revenueEUR: Double
    let profitEUR: Double
    var id: String { month }
}

struct VintedAnalyticsSummary: Equatable {
    let totalSalesCount: Int
    let hasEnoughData: Bool
    let averageDaysToSell: Double?
    let sellThrough30dPercent: Double?
    let averageDiscountPercent: Double?
    let topSets: [VintedSetStat]
    let monthlyRevenue: [VintedMonthlyStat]
}

enum VintedSalesAnalytics {
    private static let monthFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "fr_FR")
        fmt.dateFormat = "MMM yy"
        return fmt
    }()

    private static let isoFormatter = ISO8601DateFormatter()

    static func compute(items: [StockItem], sales: [SaleRecord], workspace: WorkspaceScope) -> VintedAnalyticsSummary {
        let vSales = sales.filter { $0.channel == .vinted && workspace.matches(isPersonal: $0.isPersonal) }
        let itemsById = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })

        var daysList: [Double] = []
        var discounts: [Double] = []
        for s in vSales {
            if let id = s.itemId, let it = itemsById[id] {
                if let listedAt = it.vintedListedAt, s.date >= listedAt {
                    daysList.append(s.date.timeIntervalSince(listedAt) / 86400.0)
                }
                let listPrice = it.effectiveVintedPriceEUR
                if listPrice > 0 && s.grossAmountEUR <= listPrice {
                    discounts.append(((listPrice - s.grossAmountEUR) / listPrice) * 100.0)
                }
            }
        }

        let avgDays = daysList.isEmpty ? nil : (daysList.reduce(0, +) / Double(daysList.count))
        let avgDiscount = discounts.isEmpty ? nil : (discounts.reduce(0, +) / Double(discounts.count))

        let cutoff30 = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
        let listed30 = items.filter {
            workspace.matches(isPersonal: $0.isPersonal) && ($0.vintedListedAt ?? .distantPast) >= cutoff30
        }.count
        let sold30 = vSales.filter { $0.date >= cutoff30 }.count
        let sellThrough: Double? = (listed30 + sold30) > 0 ? (Double(sold30) / Double(max(1, listed30 + sold30))) * 100.0 : nil

        let bySet = Dictionary(grouping: vSales.filter { !$0.setName.isEmpty }) { $0.setName }
        let topSets = bySet.map { VintedSetStat(setName: $0.key, count: $0.value.count, revenueEUR: $0.value.reduce(0) { $0 + $1.grossAmountEUR }) }
            .sorted { $0.revenueEUR > $1.revenueEUR }
            .prefix(5)

        let fmt = monthFormatter
        let byMonth = Dictionary(grouping: vSales) { s -> Date in
            Calendar.current.dateInterval(of: .month, for: s.date)?.start ?? s.date
        }
        let monthly = byMonth.keys.sorted().suffix(6).map { d -> VintedMonthlyStat in
            let list = byMonth[d] ?? []
            return VintedMonthlyStat(
                month: fmt.string(from: d),
                revenueEUR: list.reduce(0) { $0 + $1.grossAmountEUR },
                profitEUR: list.reduce(0) { $0 + $1.netProfitBeforeTaxEUR }
            )
        }

        return VintedAnalyticsSummary(
            totalSalesCount: vSales.count,
            hasEnoughData: vSales.count >= 10,
            averageDaysToSell: avgDays,
            sellThrough30dPercent: sellThrough,
            averageDiscountPercent: avgDiscount,
            topSets: Array(topSets),
            monthlyRevenue: monthly
        )
    }

    static func dressingCSV(items: [StockItem], workspace: WorkspaceScope) -> String {
        var lines = ["Nom;Série;Numéro;Langue;État;Statut;Prix Vinted (€);Quantité;Mise en ligne;URL"]
        let df = isoFormatter
        for it in items where workspace.matches(isPersonal: it.isPersonal) && (it.isListedOnVinted || it.vintedStatus != nil) {
            let row = [
                it.name, it.setName, it.cardNumber ?? "", it.language.shortCode, it.condition.code,
                it.vintedStatus?.label ?? "En ligne",
                String(format: "%.2f", it.effectiveVintedPriceEUR),
                "\(it.quantity)",
                it.vintedListedAt.map { df.string(from: $0) } ?? "",
                it.vintedListingURL ?? ""
            ].map { $0.replacingOccurrences(of: ";", with: ",") }
            lines.append(row.joined(separator: ";"))
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Publish Flow Coordinator (Idea 3)

@Observable
@MainActor
final class VintedPublishFlow {
    static let shared = VintedPublishFlow()

    var pendingConfirmItemId: UUID? = nil
    var batchQueueIds: [UUID] = []
    var batchIndex: Int = 0

    func launchSingle(item: StockItem, kind: VintedTemplateKind = .auto, priceEUR: Double? = nil, editedText: String? = nil) {
        let price = priceEUR ?? item.effectiveVintedPriceEUR
        UIPasteboard.general.string = editedText ?? VintedListingTemplates.fullClipboardBlock(item: item, kind: kind, priceEUR: price)
        if let local = item.localImageFilename {
            Task {
                if let img = await ImageCacheManager.shared.loadLocalImage(filename: local) {
                    UIImageWriteToSavedPhotosAlbum(img, nil, nil, nil)
                }
            }
        }
        if item.vintedStatus == nil {
            item.vintedStatus = .draft
        }
        item.recordVintedPrice(price)
        item.updatedAt = Date()
        pendingConfirmItemId = item.id

        let urls = [URL(string: "vinted://items/new"), URL(string: "vinted://"), URL(string: "https://www.vinted.fr/items/new")].compactMap { $0 }
        for url in urls {
            if url.scheme == "https" || UIApplication.shared.canOpenURL(url) {
                UIApplication.shared.open(url)
                Haptics.success()
                return
            }
        }
    }

    func startBatch(items: [StockItem]) {
        batchQueueIds = items.prefix(5).map(\.id)
        batchIndex = 0
        if let first = items.first {
            launchSingle(item: first)
        }
    }

    func confirmPublished(item: StockItem, context: ModelContext) {
        item.vintedStatus = .online
        if item.vintedListedAt == nil { item.vintedListedAt = Date() }
        item.vintedLastRefreshAt = Date()
        if UIPasteboard.general.hasURLs, let url = UIPasteboard.general.url, url.absoluteString.lowercased().contains("vinted.") {
            item.vintedListingURL = url.absoluteString
        }
        item.updatedAt = Date()
        KardsPersistence.save(context)
        pendingConfirmItemId = nil
        Haptics.success()
    }
}
