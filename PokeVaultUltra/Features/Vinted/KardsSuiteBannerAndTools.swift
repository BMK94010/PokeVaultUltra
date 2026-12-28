import SwiftUI
import SwiftData
import UIKit

enum KardsSuiteTool: String, CaseIterable, Identifiable {
    case scheduler = "Planning"
    case crosslist = "Vinted ↔ Cardmarket"
    case templates = "Modèles d'annonce"
    case favoritesAB = "Messages aux favoris"
    case negotiation = "Négociation"
    case bulkReprice = "Prix en masse"
    case shippingCenter = "Bordereaux 100×150"
    case photoOrder = "Ordre des photos"
    case accounting = "Factures et registres"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .scheduler: return "calendar.badge.clock"
        case .crosslist: return "arrow.left.arrow.right.square.fill"
        case .templates: return "doc.text.fill"
        case .favoritesAB: return "heart.text.square.fill"
        case .negotiation: return "bubble.left.and.exclamationmark.bubble.right.fill"
        case .bulkReprice: return "slider.horizontal.3"
        case .shippingCenter: return "printer.filled.and.paper"
        case .photoOrder: return "photo.stack.fill"
        case .accounting: return "doc.richtext.fill"
        }
    }
}

/// Router sheet for all KARDS Suite v16 tools.
struct KardsSuiteToolSheet: View {
    let tool: KardsSuiteTool
    let items: [StockItem]
    let sales: [SaleRecord]
    let parcels: [Parcel]

    var body: some View {
        switch tool {
        case .scheduler:
            VintedSchedulerView(items: items)
        case .crosslist:
            CrosslistBoardView(items: items)
        case .templates:
            VintedTemplateEditorView(sampleItem: items.first)
        case .favoritesAB:
            VintedFavoritesStudioView(items: items)
        case .negotiation:
            VintedNegotiationView(items: items)
        case .bulkReprice:
            VintedBulkRepriceView(items: items)
        case .shippingCenter:
            VintedShippingCenterView(items: items, parcels: parcels)
        case .photoOrder:
            VintedPhotoOrderView(items: items)
        case .accounting:
            AccountingSuiteView(items: items, sales: sales)
        }
    }
}
