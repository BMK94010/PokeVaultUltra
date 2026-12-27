import SwiftUI
import SwiftData

/// Section chips of the standalone sales hub; the sale and parcel counts are only observed while the chips are shown.
struct SalesHubSectionChips: View {
    @Query(sort: \SaleRecord.date, order: .reverse) private var sales: [SaleRecord]
    @Query(sort: \Parcel.createdAt, order: .reverse) private var parcels: [Parcel]
    @Binding var selectedSection: Int

    private var sections: [(id: Int, title: String, icon: String, badge: Int?)] {
        [
            (0, "Ventes", "eurosign.circle.fill", sales.count),
            (1, "Colis", "shippingbox.fill", parcels.count),
            (3, "Achats", "cart.fill", nil),
            (4, "Fournitures", "tray.full.fill", nil),
            (5, "Clients", "person.2.fill", nil)
        ]
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: KardsMetrics.s2) {
                ForEach(sections, id: \.id) { section in
                    KardsChip(section.badge.map { "\(section.title) \($0)" } ?? section.title,
                              isSelected: selectedSection == section.id) {
                        KardsMotion.animate(KardsMotion.quick) { selectedSection = section.id }
                    }
                }
            }
            .padding(.horizontal, KardsMetrics.s5)
        }
    }
}
