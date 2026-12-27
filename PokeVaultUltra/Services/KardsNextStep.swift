import Foundation

/// What the user just finished: the start of the « étape suivante » chain.
enum KardsNextStepEvent: Equatable {
    case cardScanned(itemID: UUID)
    case photosLinked(itemID: UUID)
    case saleRecorded(saleID: UUID, parcelID: UUID?)
    case parcelCreated(parcelID: UUID)
    case labelPrinted(parcelID: UUID?)
    case pdfsImported(count: Int)
}

enum KardsNextStepAction: Equatable {
    case takePhoto(itemID: UUID)
    case prepareListing(itemID: UUID)
    case createParcel(saleID: UUID)
    case printLabel(parcelID: UUID)
    case markShipped(parcelID: UUID)
    case printPending(count: Int)
}

struct KardsNextStepSuggestion: Equatable, Identifiable {
    let done: String
    let title: String
    let icon: String
    let action: KardsNextStepAction

    var id: String { "\(done)|\(title)" }
}

/// Where a card stands between the scan and the shipped parcel.
enum KardsItemStage: Int, CaseIterable {
    case scanned, photographed, listed, sold, shipped

    var label: String {
        switch self {
        case .scanned: return "Ajoutée"
        case .photographed: return "Photographiée"
        case .listed: return "En vente"
        case .sold: return "Vendue"
        case .shipped: return "Expédiée"
        }
    }

    /// What to do to reach the next stage; nil once the parcel has left.
    var nextLabel: String? {
        switch self {
        case .scanned: return "Prendre la photo"
        case .photographed: return "Préparer l'annonce"
        case .listed: return "Enregistrer la vente"
        case .sold: return "Expédier le colis"
        case .shipped: return nil
        }
    }
}

enum KardsNextStep {
    static let enabledKey = "kards.nextStep.enabled"
    static let bannerSeconds = 8

    /// The single logical follow-up of an event; nil when there is nothing useful to propose.
    static func suggestion(after event: KardsNextStepEvent) -> KardsNextStepSuggestion? {
        switch event {
        case .cardScanned(let id):
            return .init(done: "Carte ajoutée", title: "Prendre la photo Vinted", icon: "camera.fill", action: .takePhoto(itemID: id))
        case .photosLinked(let id):
            return .init(done: "Photos associées", title: "Préparer l'annonce", icon: "doc.text", action: .prepareListing(itemID: id))
        case .saleRecorded(let saleID, let parcelID):
            if let parcelID {
                return .init(done: "Vente et colis enregistrés", title: "Imprimer le bordereau", icon: "printer.fill",
                             action: .printLabel(parcelID: parcelID))
            }
            return .init(done: "Vente enregistrée", title: "Créer le colis", icon: "shippingbox.fill", action: .createParcel(saleID: saleID))
        case .parcelCreated(let id):
            return .init(done: "Colis créé", title: "Imprimer le bordereau", icon: "printer.fill", action: .printLabel(parcelID: id))
        case .labelPrinted(let parcelID):
            guard let parcelID else { return nil }
            return .init(done: "Bordereau imprimé", title: "Marquer comme expédié", icon: "paperplane.fill",
                         action: .markShipped(parcelID: parcelID))
        case .pdfsImported(let count):
            guard count > 0 else { return nil }
            return .init(done: "\(count) bordereau\(count > 1 ? "x" : "") prêt\(count > 1 ? "s" : "")",
                         title: count > 1 ? "Imprimer les \(count) étiquettes" : "Imprimer l'étiquette",
                         icon: "printer.fill", action: .printPending(count: count))
        }
    }

    /// The furthest stage reached wins: a shipped card is « Expédiée » even without a photo.
    static func stage(hasPhoto: Bool, isListed: Bool, isSold: Bool, isShipped: Bool) -> KardsItemStage {
        if isShipped { return .shipped }
        if isSold { return .sold }
        if isListed { return .listed }
        if hasPhoto { return .photographed }
        return .scanned
    }
}
