import Foundation
import SwiftData

@Model
final class PriceSnapshot {
    var id: UUID = UUID()
    var date: Date = Date()
    var valueEUR: Double = 0.0
    var costBasisEUR: Double = 0.0
    var isGlobalPortfolio: Bool = true
    var item: StockItem?

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        valueEUR: Double = 0.0,
        costBasisEUR: Double = 0.0,
        isGlobalPortfolio: Bool = true,
        item: StockItem? = nil
    ) {
        self.id = id
        self.date = date
        self.valueEUR = valueEUR
        self.costBasisEUR = costBasisEUR
        self.isGlobalPortfolio = isGlobalPortfolio
        self.item = item
    }
}
