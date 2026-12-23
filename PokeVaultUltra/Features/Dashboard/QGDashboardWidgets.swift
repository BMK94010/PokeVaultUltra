import SwiftUI

struct QGFlagshipCarouselView: View {
    @Environment(\.kards) private var k
    let flagships: [StockItem]
    let isBlurred: Bool
    let onSeeAll: () -> Void
    let onSelect: (StockItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsSection("Pièces maîtresses") {
                KardsSectionLink(title: "Tout voir", action: onSeeAll)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: KardsMetrics.s3) {
                    ForEach(flagships) { item in
                        Button {
                            Haptics.selection()
                            onSelect(item)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                ZStack(alignment: .topTrailing) {
                                    KardsCardImage(urlString: item.imageURLString, localFilename: item.localImageFilename,
                                                   name: item.name, size: .medium)
                                        .frame(width: 146)
                                    Text(item.language.shortCode)
                                        .font(.system(size: 10, weight: .bold, design: .rounded))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 3)
                                        .background(.ultraThinMaterial, in: Capsule())
                                        .padding(6)
                                }
                                Text(item.name)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(k.text)
                                    .lineLimit(1)
                                HStack {
                                    Text(isBlurred ? "•••" : formatCleanEUR(item.totalMarketValue))
                                        .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                                        .foregroundStyle(k.text)
                                    Spacer(minLength: 4)
                                    if !isBlurred && item.unrealizedProfitTotal != 0 {
                                        let pos = item.unrealizedProfitTotal > 0
                                        Text(item.unrealizedProfitTotal.formattedSignedEUR())
                                            .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                                            .foregroundStyle(pos ? k.gain : k.loss)
                                    }
                                }
                            }
                            .frame(width: 146, alignment: .leading)
                            .kardsCard(padding: 10)
                        }
                        .buttonStyle(KardsPressStyle())
                        .accessibilityElement(children: .combine)
                        .accessibilityHint("Ouvre la fiche")
                    }
                }
                .padding(.horizontal, KardsMetrics.s5)
            }
            .padding(.horizontal, -KardsMetrics.s5)
        }
    }

    private func formatCleanEUR(_ v: Double) -> String {
        abs(v) >= 1000 ? String(format: "%.0f €", v) : String(format: "%.2f €", v).replacingOccurrences(of: ".", with: ",")
    }
}

struct QGTodayTilesView: View {
    @Environment(\.kards) private var k
    let toList: Int
    let toShip: Int
    let risers: Int
    let isBlurred: Bool
    let onVinted: () -> Void
    let onSales: () -> Void
    let onTerminalWall: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsSection("Aujourd'hui")
            KardsAdaptiveStack {
                tile("À vendre", value: toList, detail: "hors ligne", icon: "tag.fill", tint: Color(kardsHex: 0x09B1BA), alert: false, action: onVinted)
                tile("À expédier", value: toShip, detail: "colis prêts", icon: "shippingbox.fill", tint: k.warn, alert: toShip > 0, action: onSales)
                tile("Hausses", value: risers, detail: "dernier relevé", icon: "chart.line.uptrend.xyaxis", tint: k.gain, alert: false, action: onTerminalWall)
            }
        }
    }

    private func tile(_ title: String, value: Int, detail: String, icon: String, tint: Color, alert: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(alert ? k.warn : tint)
                        .frame(width: 26, height: 26)
                        .background((alert ? k.warn : tint).opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    Spacer()
                }
                Text(isBlurred ? "••" : "\(value)")
                    .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(alert ? k.warn : k.text)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(k.text)
                        .lineLimit(1)
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(k.textMuted)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
            .kardsCard(padding: KardsMetrics.s3, tint: alert ? k.warn : nil)
        }
        .buttonStyle(KardsPressStyle())
        .accessibilityElement(children: .combine)
    }
}

struct QGShortcutsGridView: View {
    @Environment(\.kards) private var k
    let accent: Color
    let onOpenPortal: () -> Void
    let onVinted: () -> Void
    let onStudio: () -> Void
    let onQuickAdd: () -> Void
    let onQuickSale: () -> Void
    let onTerminalWall: () -> Void
    let onBinder: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsSection("Pôles rapides") {
                KardsSectionLink(title: "Tout ouvrir", action: onOpenPortal)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: KardsMetrics.s3), GridItem(.flexible(), spacing: KardsMetrics.s3)], spacing: KardsMetrics.s3) {
                KardsActionSquare(title: "Suite Vinted", icon: "tag.fill", tint: Color(kardsHex: 0x09B1BA), action: onVinted)
                KardsActionSquare(title: "Studio 9:16", icon: "video.badge.waveform.fill", tint: Color(kardsHex: 0xFF4557), action: onStudio)
                KardsActionSquare(title: "Ajouter au stock", icon: "plus", tint: accent, action: onQuickAdd)
                KardsActionSquare(title: "Vendre", icon: "eurosign", tint: k.gain, action: onQuickSale)
                KardsActionSquare(title: "Mur de cotes", icon: "tablecells", tint: k.info, action: onTerminalWall)
                KardsActionSquare(title: "Classeurs", icon: "book.pages", tint: k.warn, action: onBinder)
            }
        }
    }
}
