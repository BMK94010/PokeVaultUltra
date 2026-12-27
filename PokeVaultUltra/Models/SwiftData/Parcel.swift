import Foundation
import SwiftData

@Model
final class Parcel {
    var id: UUID = UUID()
    var trackingNumber: String = ""
    var carrier: String = "Mondial Relay"
    var statusRaw: String = ParcelStatus.toPrepare.rawValue
    var recipientName: String = ""
    var saleRecordId: UUID?
    var saleSummary: String = ""
    var createdAt: Date = Date()
    var shippedAt: Date?
    var deliveredAt: Date?
    var shipByDate: Date? = nil
    var proofHash: String? = nil
    var labelPDFFilename: String? = nil
    var postSaleStageRaw: String = "none"
    var photoProofFilenamesRaw: String = ""
    var suppliesDeducted: Bool = false
    var notes: String = ""

    init(
        id: UUID = UUID(),
        trackingNumber: String = "",
        carrier: String = "Mondial Relay",
        status: ParcelStatus = .toPrepare,
        recipientName: String = "",
        saleRecordId: UUID? = nil,
        saleSummary: String = "",
        notes: String = ""
    ) {
        self.id = id
        self.trackingNumber = trackingNumber
        self.carrier = carrier
        self.statusRaw = status.rawValue
        self.recipientName = recipientName
        self.saleRecordId = saleRecordId
        self.saleSummary = saleSummary
        self.notes = notes
    }

    var status: ParcelStatus {
        get { ParcelStatus(rawValue: statusRaw) ?? .toPrepare }
        set { statusRaw = newValue.rawValue }
    }
}

extension Parcel {
    /// Colis non livrés, triés par date limite d'envoi (sans date en dernier).
    static func pendingSorted(_ parcels: [Parcel]) -> [Parcel] {
        parcels.filter { $0.status != .delivered }
            .sorted { ($0.shipByDate ?? .distantFuture) < ($1.shipByDate ?? .distantFuture) }
    }
}
