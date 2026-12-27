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

/// Prominent banner + quick-launch grid placed right at the top of the Vinted tab.
struct KardsSuiteBannerCard: View {
    @Environment(\.kards) private var k
    @Environment(AppContainer.self) private var container

    let todayActions: Int
    let dailyCap: Int
    let lifecycleCount: Int
    let onOpenBridge: (KardsResalePlatform) -> Void
    let onOpenTool: (KardsSuiteTool) -> Void

    var body: some View {
        let vintedTeal = KardsTokens.vinted
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            HStack(alignment: .top, spacing: KardsMetrics.s3) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.shield.fill").accessibilityHidden(true)
                            .foregroundStyle(vintedTeal)
                        Text("VINTED ET CARDMARKET")
                            .kardsFont(11, weight: .heavy)
                            .tracking(0.6)
                            .foregroundStyle(vintedTeal)
                    }
                    Text("Préparer mes annonces")
                        .kardsText(.title2)
                        .foregroundStyle(k.text)
                    Text("\(todayActions) action\(todayActions > 1 ? "s" : "") sur \(dailyCap) aujourd'hui\(lifecycleCount > 0 ? " · \(lifecycleCount) relance(s) à faire" : ""). Tu publies toujours toi-même.")
                        .fixedSize(horizontal: false, vertical: true)
                        .kardsText(.caption)
                        .foregroundStyle(k.textMuted)
                }
                Spacer()
            }

            HStack(spacing: KardsMetrics.s2) {
                Button {
                    Haptics.impact(.medium)
                    onOpenBridge(.vinted)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "safari.fill")
                        Text("Extension Vinted")
                    }
                    .kardsFont(14, weight: .bold)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        LinearGradient(
                            colors: [vintedTeal, KardsTokens.vinted.opacity(0.75)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .shadow(color: vintedTeal.opacity(0.32), radius: 10, y: 4)
                }
                .buttonStyle(KardsPressStyle())

                KardsButton("Cardmarket", icon: "globe", kind: .secondary) {
                    onOpenBridge(.cardmarket)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: KardsMetrics.s2) {
                    ForEach(KardsSuiteTool.allCases) { tool in
                        Button {
                            Haptics.selection()
                            onOpenTool(tool)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: tool.icon)
                                    .kardsFont(13, weight: .semibold)
                                    .foregroundStyle(vintedTeal)
                                Text(tool.rawValue)
                                    .kardsFont(12, weight: .semibold)
                                    .foregroundStyle(k.text)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(k.surface, in: Capsule())
                            .overlay(Capsule().strokeBorder(k.lineStrong, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .kardsCard(padding: KardsMetrics.s4, radius: KardsMetrics.rL, tint: vintedTeal)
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
