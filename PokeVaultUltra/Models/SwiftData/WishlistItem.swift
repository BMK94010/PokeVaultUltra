import Foundation
import SwiftData

@Model
final class WishlistItem {
    var id: UUID = UUID()
    var apiCardId: String?
    var name: String = ""
    var setName: String = ""
    var cardNumber: String?
    var imageURLString: String?
    var targetPriceEUR: Double = 0.0
    var currentMarketPriceEUR: Double = 0.0
    var sourceURL: String?
    var priority: Int = 2
    var notes: String = ""
    var createdAt: Date = Date()

    init(
        id: UUID = UUID(),
        apiCardId: String? = nil,
        name: String = "",
        setName: String = "",
        cardNumber: String? = nil,
        imageURLString: String? = nil,
        targetPriceEUR: Double = 0.0,
        currentMarketPriceEUR: Double = 0.0,
        sourceURL: String? = nil,
        priority: Int = 2,
        notes: String = ""
    ) {
        self.id = id
        self.apiCardId = apiCardId
        self.name = name
        self.setName = setName
        self.cardNumber = cardNumber
        self.imageURLString = imageURLString
        self.targetPriceEUR = targetPriceEUR
        self.currentMarketPriceEUR = currentMarketPriceEUR
        self.sourceURL = sourceURL
        self.priority = priority
        self.notes = notes
    }

    var isTargetReached: Bool {
        currentMarketPriceEUR > 0 && targetPriceEUR > 0 && currentMarketPriceEUR <= targetPriceEUR
    }
}
