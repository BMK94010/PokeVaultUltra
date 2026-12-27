import Foundation

/// One line of the « À faire aujourd'hui » card.
struct TodayTask: Identifiable, Equatable {
    enum Kind: String, CaseIterable {
        case parcelsToPack, labelsToPrint, lateParcels, salesWithoutParcel, missingPhotos, dormantListings
    }

    let kind: Kind
    let count: Int

    var id: String { kind.rawValue }

    var title: String {
        let many = count > 1
        switch kind {
        case .parcelsToPack: return "\(count) colis à emballer"
        case .labelsToPrint: return "\(count) bordereau\(many ? "x" : "") à imprimer"
        case .lateParcels: return "\(count) colis en retard"
        case .salesWithoutParcel: return "\(count) vente\(many ? "s" : "") sans colis"
        case .missingPhotos: return "\(count) annonce\(many ? "s" : "") sans photo"
        case .dormantListings: return "\(count) annonce\(many ? "s" : "") à relancer"
        }
    }

    var detail: String {
        switch kind {
        case .parcelsToPack: return "Ventes payées, pas encore emballées"
        case .labelsToPrint: return "Étiquettes 100×150 en attente"
        case .lateParcels: return "Expédiés depuis plus de \(TodayTasksEngine.lateParcelDays) jours, non livrés"
        case .salesWithoutParcel: return "Ventes récentes à expédier"
        case .missingPhotos: return "Cartes en vente sans photo associée"
        case .dormantListings: return "En ligne depuis plus de \(TodayTasksEngine.dormantDays) jours"
        }
    }

    var actionTitle: String {
        switch kind {
        case .parcelsToPack: return "Préparer"
        case .labelsToPrint: return "Imprimer (\(count))"
        case .lateParcels: return "Voir"
        case .salesWithoutParcel: return "Voir"
        case .missingPhotos: return "Ajouter"
        case .dormantListings: return "Réviser"
        }
    }

    var icon: String {
        switch kind {
        case .parcelsToPack: return "shippingbox.fill"
        case .labelsToPrint: return "printer.fill"
        case .lateParcels: return "clock.badge.exclamationmark.fill"
        case .salesWithoutParcel: return "eurosign.circle.fill"
        case .missingPhotos: return "camera.fill"
        case .dormantListings: return "arrow.triangle.2.circlepath"
        }
    }
}

/// Pure logic: turns counters taken from existing data into at most five prioritised tasks.
enum TodayTasksEngine {
    static let maxTasks = 5
    static let lateParcelDays = 7
    static let dormantDays = 21
    static let recentSaleDays = 14

    struct ParcelFact {
        let status: ParcelStatus
        let shippedAt: Date?
    }

    struct SaleFact {
        let date: Date
        let hasParcel: Bool
    }

    struct ListingFact {
        let hasPhoto: Bool
        let listedAt: Date?
    }

    static func tasks(parcels: [ParcelFact], pendingLabels: Int, sales: [SaleFact], listings: [ListingFact],
                      now: Date = Date(), calendar: Calendar = .current) -> [TodayTask] {
        func daysAgo(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -days, to: now) ?? now }
        let lateLimit = daysAgo(lateParcelDays)
        let dormantLimit = daysAgo(dormantDays)
        let saleLimit = daysAgo(recentSaleDays)
        let counts: [(TodayTask.Kind, Int)] = [
            (.parcelsToPack, parcels.filter { $0.status == .toPrepare }.count),
            (.labelsToPrint, pendingLabels),
            (.lateParcels, parcels.filter { $0.status == .shipped && ($0.shippedAt ?? now) < lateLimit }.count),
            (.salesWithoutParcel, sales.filter { !$0.hasParcel && $0.date >= saleLimit }.count),
            (.missingPhotos, listings.filter { !$0.hasPhoto }.count),
            (.dormantListings, listings.filter { ($0.listedAt ?? now) < dormantLimit }.count)
        ]
        return Array(counts.filter { $0.1 > 0 }.map { TodayTask(kind: $0.0, count: $0.1) }.prefix(maxTasks))
    }
}
