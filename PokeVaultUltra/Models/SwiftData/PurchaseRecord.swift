import Foundation
import SwiftData

@Model
final class PurchaseRecord {
    var id: UUID = UUID()
    var date: Date = Date()
    var title: String = ""
    var supplier: String = ""
    var totalAmountEUR: Double = 0.0
    var itemCount: Int = 1
    var paymentMethod: String = "Carte bancaire"
    var receiptImageFilename: String?
    var isPersonal: Bool = false
    var notes: String = ""

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        title: String = "",
        supplier: String = "",
        totalAmountEUR: Double = 0.0,
        itemCount: Int = 1,
        paymentMethod: String = "Carte bancaire",
        receiptImageFilename: String? = nil,
        notes: String = ""
    ) {
        self.id = id
        self.date = date
        self.title = title
        self.supplier = supplier
        self.totalAmountEUR = totalAmountEUR
        self.itemCount = itemCount
        self.paymentMethod = paymentMethod
        self.receiptImageFilename = receiptImageFilename
        self.notes = notes
    }
}
