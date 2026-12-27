import Foundation
import SwiftData

@Model
final class SaleRecord {
    var id: UUID = UUID()
    var receiptNumber: String = ""
    var date: Date = Date()
    var itemId: UUID?
    var itemName: String = ""
    var setName: String = ""
    var quantitySold: Int = 1
    var grossAmountEUR: Double = 0.0
    var platformFeesEUR: Double = 0.0
    var shippingCostEUR: Double = 0.0
    var supplyCostEUR: Double = 0.0
    var unitPurchaseCostEUR: Double = 0.0
    var channelRaw: String = SaleChannel.vinted.rawValue
    var buyerName: String = ""
    var clientId: UUID?
    var parcelId: UUID?
    var isPersonal: Bool = false
    var vintedOrderRef: String? = nil
    var invoiceNumber: String? = nil
    var invoiceIssuedAt: Date? = nil
    var shopProfileId: UUID? = nil
    var buyerHandle: String? = nil
    var payoutStatusRaw: String = "pending"
    var transferredAt: Date? = nil
    var notes: String = ""

    init(
        id: UUID = UUID(),
        receiptNumber: String = "",
        date: Date = Date(),
        itemId: UUID? = nil,
        itemName: String = "",
        setName: String = "",
        quantitySold: Int = 1,
        grossAmountEUR: Double = 0.0,
        platformFeesEUR: Double = 0.0,
        shippingCostEUR: Double = 0.0,
        supplyCostEUR: Double = 0.0,
        unitPurchaseCostEUR: Double = 0.0,
        channel: SaleChannel = .vinted,
        buyerName: String = "",
        clientId: UUID? = nil,
        parcelId: UUID? = nil,
        notes: String = ""
    ) {
        self.id = id
        self.receiptNumber = receiptNumber
        self.date = date
        self.itemId = itemId
        self.itemName = itemName
        self.setName = setName
        self.quantitySold = quantitySold
        self.grossAmountEUR = grossAmountEUR
        self.platformFeesEUR = platformFeesEUR
        self.shippingCostEUR = shippingCostEUR
        self.supplyCostEUR = supplyCostEUR
        self.unitPurchaseCostEUR = unitPurchaseCostEUR
        self.channelRaw = channel.rawValue
        self.buyerName = buyerName
        self.clientId = clientId
        self.parcelId = parcelId
        self.notes = notes
    }

    var channel: SaleChannel {
        get { SaleChannel(rawValue: channelRaw) ?? .autre }
        set { channelRaw = newValue.rawValue }
    }

    var totalPurchaseCostEUR: Double {
        unitPurchaseCostEUR * Double(max(1, quantitySold))
    }

    var netRevenueBeforeTaxEUR: Double {
        grossAmountEUR - platformFeesEUR - shippingCostEUR - supplyCostEUR
    }

    var netProfitBeforeTaxEUR: Double {
        netRevenueBeforeTaxEUR - totalPurchaseCostEUR
    }

    func netProfitAfterURSSAF(ratePercent: Double) -> Double {
        let urssaf = grossAmountEUR * (ratePercent / 100.0)
        return netProfitBeforeTaxEUR - urssaf
    }
}

extension SaleRecord {
    func isInSameMonth(as reference: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(date, equalTo: reference, toGranularity: .month)
    }

    var isInCurrentMonth: Bool { isInSameMonth(as: Date()) }
}

extension Sequence where Element == SaleRecord {
    /// Ventes du mois de `reference` pour l'espace actif (définition unique de « vendu ce mois »).
    func inMonth(of reference: Date = Date(), workspace: WorkspaceScope, calendar: Calendar = .current) -> [SaleRecord] {
        filter { workspace.matches(isPersonal: $0.isPersonal) && $0.isInSameMonth(as: reference, calendar: calendar) }
    }
}
