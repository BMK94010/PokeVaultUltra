import Foundation

struct PokePokaSyncPayloadDTO: Codable, Sendable {
    var exportedAt: Date?
    var stockItems: [PokePokaStockItemDTO]
    var sales: [PokePokaSaleDTO]
    var purchases: [PokePokaPurchaseDTO]
    var parcels: [PokePokaParcelDTO]
    var supplies: [PokePokaSupplyDTO]
    var clients: [PokePokaClientDTO]

    init(
        exportedAt: Date? = Date(),
        stockItems: [PokePokaStockItemDTO] = [],
        sales: [PokePokaSaleDTO] = [],
        purchases: [PokePokaPurchaseDTO] = [],
        parcels: [PokePokaParcelDTO] = [],
        supplies: [PokePokaSupplyDTO] = [],
        clients: [PokePokaClientDTO] = []
    ) {
        self.exportedAt = exportedAt
        self.stockItems = stockItems
        self.sales = sales
        self.purchases = purchases
        self.parcels = parcels
        self.supplies = supplies
        self.clients = clients
    }
}

struct PokePokaStockItemDTO: Codable, Sendable {
    let remoteId: String?
    let name: String
    let setName: String
    let cardNumber: String?
    let rarity: String?
    let stockBucket: String?
    let itemType: String?
    let language: String?
    let condition: String?
    let variant: String?
    let storageLocation: String?
    let quantity: Int
    let purchasePriceUnit: Double
    let targetSalePriceUnit: Double
    let marketQuoteUnit: Double
    let imageURLString: String?
    let notes: String?
}

struct PokePokaSaleDTO: Codable, Sendable {
    let receiptNumber: String?
    let date: Date?
    let itemName: String
    let setName: String?
    let quantitySold: Int
    let grossAmountEUR: Double
    let platformFeesEUR: Double?
    let shippingCostEUR: Double?
    let unitPurchaseCostEUR: Double?
    let channel: String?
    let buyerName: String?
}

struct PokePokaPurchaseDTO: Codable, Sendable {
    let date: Date?
    let title: String
    let supplier: String?
    let totalAmountEUR: Double
    let itemCount: Int?
}

struct PokePokaParcelDTO: Codable, Sendable {
    let trackingNumber: String
    let carrier: String?
    let status: String?
    let recipientName: String?
    let saleSummary: String?
}

struct PokePokaSupplyDTO: Codable, Sendable {
    let name: String
    let category: String?
    let quantity: Int
    let lowStockThreshold: Int?
    let unitCostEUR: Double?
}

struct PokePokaClientDTO: Codable, Sendable {
    let name: String
    let handle: String?
    let platform: String?
    let email: String?
    let totalSpentEUR: Double?
    let orderCount: Int?
}
