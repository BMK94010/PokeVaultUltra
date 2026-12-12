import Foundation
import SwiftData

@Model
final class Binder {
    var id: UUID = UUID()
    var name: String = ""
    var setId: String?
    var setName: String?
    var totalCardsInSet: Int = 0
    var isMasterSet: Bool = false
    var notes: String = ""
    var createdAt: Date = Date()

    var items: [StockItem]?

    init(
        id: UUID = UUID(),
        name: String = "",
        setId: String? = nil,
        setName: String? = nil,
        totalCardsInSet: Int = 0,
        isMasterSet: Bool = false,
        notes: String = ""
    ) {
        self.id = id
        self.name = name
        self.setId = setId
        self.setName = setName
        self.totalCardsInSet = totalCardsInSet
        self.isMasterSet = isMasterSet
        self.notes = notes
    }

    var ownedUniqueCount: Int {
        let activeItems = (items ?? []).filter { $0.quantity > 0 }
        let uniqueKeys = Set(activeItems.map { "\($0.setId ?? $0.setName)|\($0.cardNumber ?? $0.name)" })
        return uniqueKeys.count
    }

    var completionRatio: Double {
        guard totalCardsInSet > 0 else { return 0 }
        return min(1.0, Double(ownedUniqueCount) / Double(totalCardsInSet))
    }

    var totalValue: Double {
        (items ?? []).reduce(0) { $0 + $1.totalMarketValue }
    }
}
