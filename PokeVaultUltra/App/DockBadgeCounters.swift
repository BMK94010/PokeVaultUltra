import SwiftUI
import SwiftData

// MARK: - Dock badges: filtered queries isolated from the root view

enum DockBadge: Hashable {
    case none
    case overdueParcels
    case vintedPending
}

/// Parcels still to prepare, without tracking number, created more than 24 h ago.
struct OverdueParcelsCounter<Content: View>: View {
    @Query(filter: #Predicate<Parcel> { $0.statusRaw == "toPrepare" }) private var parcelsToPrepare: [Parcel]
    private let content: (Int) -> Content

    init(@ViewBuilder content: @escaping (Int) -> Content) {
        self.content = content
    }

    var body: some View {
        let cutoff = Date().addingTimeInterval(-86400)
        content(parcelsToPrepare.filter {
            $0.createdAt < cutoff && $0.trackingNumber.trimmingCharacters(in: .whitespaces).isEmpty
        }.count)
    }
}

/// Double-sale items of the active workspace plus parcels to prepare.
struct VintedPendingCounter<Content: View>: View {
    @Query(filter: #Predicate<Parcel> { $0.statusRaw == "toPrepare" }) private var parcelsToPrepare: [Parcel]
    @Query private var doubleSaleItems: [StockItem]
    private let content: (Int) -> Content

    init(workspace: WorkspaceScope, @ViewBuilder content: @escaping (Int) -> Content) {
        _doubleSaleItems = Query(filter: Self.doubleSalePredicate(for: workspace))
        self.content = content
    }

    var body: some View {
        content(doubleSaleItems.count + parcelsToPrepare.count)
    }

    /// Mirrors `VintedDressingStats.doubleSaleItems`.
    private static func doubleSalePredicate(for workspace: WorkspaceScope) -> Predicate<StockItem> {
        switch workspace {
        case .all:
            return #Predicate<StockItem> { $0.isListedOnVinted && $0.quantity == 0 }
        case .pro:
            return #Predicate<StockItem> { $0.isListedOnVinted && $0.quantity == 0 && !$0.isPersonal }
        case .perso:
            return #Predicate<StockItem> { $0.isListedOnVinted && $0.quantity == 0 && $0.isPersonal }
        }
    }
}
