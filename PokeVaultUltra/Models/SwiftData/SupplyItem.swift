import Foundation
import SwiftData

@Model
final class SupplyItem {
    var id: UUID = UUID()
    var name: String = ""
    var categoryRaw: String = SupplyCategory.sleeves.rawValue
    var quantity: Int = 0
    var lowStockThreshold: Int = 20
    var unitCostEUR: Double = 0.05
    var supplier: String = ""
    var updatedAt: Date = Date()

    init(
        id: UUID = UUID(),
        name: String = "",
        category: SupplyCategory = .sleeves,
        quantity: Int = 0,
        lowStockThreshold: Int = 20,
        unitCostEUR: Double = 0.05,
        supplier: String = ""
    ) {
        self.id = id
        self.name = name
        self.categoryRaw = category.rawValue
        self.quantity = quantity
        self.lowStockThreshold = lowStockThreshold
        self.unitCostEUR = unitCostEUR
        self.supplier = supplier
    }

    var category: SupplyCategory {
        get { SupplyCategory(rawValue: categoryRaw) ?? .autre }
        set { categoryRaw = newValue.rawValue }
    }

    var isLowStock: Bool {
        quantity <= lowStockThreshold
    }
}
