import Foundation
import SwiftData

@Model
final class ClientContact {
    var id: UUID = UUID()
    var name: String = ""
    var handle: String = ""
    var platformRaw: String = SaleChannel.vinted.rawValue
    var email: String = ""
    var phone: String = ""
    var totalSpentEUR: Double = 0.0
    var orderCount: Int = 0
    var isBlocked: Bool = false
    var lastOrderAt: Date? = nil
    var tagsRaw: String = ""
    var preferredLanguageCode: String = "fr"
    var notes: String = ""
    var createdAt: Date = Date()

    init(
        id: UUID = UUID(),
        name: String = "",
        handle: String = "",
        platform: SaleChannel = .vinted,
        email: String = "",
        phone: String = "",
        totalSpentEUR: Double = 0.0,
        orderCount: Int = 0,
        notes: String = ""
    ) {
        self.id = id
        self.name = name
        self.handle = handle
        self.platformRaw = platform.rawValue
        self.email = email
        self.phone = phone
        self.totalSpentEUR = totalSpentEUR
        self.orderCount = orderCount
        self.notes = notes
    }

    var platform: SaleChannel {
        get { SaleChannel(rawValue: platformRaw) ?? .autre }
        set { platformRaw = newValue.rawValue }
    }
}
