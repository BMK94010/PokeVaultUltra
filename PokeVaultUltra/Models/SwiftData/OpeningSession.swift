import Foundation
import SwiftData

@Model
final class OpeningSession {
    var id: UUID = UUID()
    var date: Date = Date()
    var productName: String = ""
    var setName: String = ""
    var sealedCostEUR: Double = 0.0
    var packsOpened: Int = 0
    var hitsSummary: String = ""
    var hitsTotalValueEUR: Double = 0.0
    var notes: String = ""

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        productName: String = "",
        setName: String = "",
        sealedCostEUR: Double = 0.0,
        packsOpened: Int = 0,
        hitsSummary: String = "",
        hitsTotalValueEUR: Double = 0.0,
        notes: String = ""
    ) {
        self.id = id
        self.date = date
        self.productName = productName
        self.setName = setName
        self.sealedCostEUR = sealedCostEUR
        self.packsOpened = packsOpened
        self.hitsSummary = hitsSummary
        self.hitsTotalValueEUR = hitsTotalValueEUR
        self.notes = notes
    }

    var netResultEUR: Double {
        hitsTotalValueEUR - sealedCostEUR
    }

    var roiPercent: Double {
        guard sealedCostEUR > 0 else { return 0 }
        return (netResultEUR / sealedCostEUR) * 100.0
    }
}
