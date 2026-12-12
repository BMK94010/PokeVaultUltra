import Foundation
import CoreSpotlight
import UniformTypeIdentifiers

enum SpotlightIndexer {
    static func index(item: StockItem) {
        let attributes = CSSearchableItemAttributeSet(contentType: .content)
        attributes.title = item.name
        attributes.contentDescription = "\(item.setName) • \(item.condition.code) • \(item.storageLocation) • \(item.effectiveSalePriceUnit.formattedEUR())"
        attributes.keywords = [
            item.name,
            item.setName,
            item.storageLocation,
            item.cardNumber ?? "",
            item.stockBucket.label
        ].filter { !$0.isEmpty }

        let searchable = CSSearchableItem(
            uniqueIdentifier: "pokevault://item/\(item.id.uuidString)",
            domainIdentifier: "com.pokevault.ultra.stock",
            attributeSet: attributes
        )
        CSSearchableIndex.default().indexSearchableItems([searchable])
    }

    static func remove(itemId: UUID) {
        CSSearchableIndex.default().deleteSearchableItems(withIdentifiers: ["pokevault://item/\(itemId.uuidString)"])
    }
}
