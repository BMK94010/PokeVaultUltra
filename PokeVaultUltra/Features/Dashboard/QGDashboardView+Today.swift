import SwiftUI
import SwiftData

extension QGDashboardView {
    // MARK: - Flagship cards

    func flagshipCarousel(_ flagships: [StockItem]) -> some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsSection("Pièces maîtresses") {
                KardsSectionLink(title: "Tout voir") {
                    KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .stocks }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: KardsMetrics.s3) {
                    ForEach(flagships) { item in
                        Button {
                            Haptics.selection()
                            selectedHolding = item
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                ZStack(alignment: .topTrailing) {
                                    KardsCardImage(urlString: item.imageURLString, localFilename: item.localImageFilename,
                                                   name: item.name, size: .medium)
                                        .frame(width: 146)
                                    Text(item.language.shortCode)
                                        .kardsFont(10, weight: .bold, design: .rounded)
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 3)
                                        .background(.ultraThinMaterial, in: Capsule())
                                        .padding(6)
                                }
                                Text(item.name)
                                    .kardsFont(13, weight: .semibold)
                                    .foregroundStyle(k.text)
                                    .lineLimit(1)
                                HStack {
                                    Text(privacyManager.isBlurred ? "•••" : item.totalMarketValue.formattedCleanEUR())
                                        .font(.system(.callout, design: .rounded, weight: .bold).monospacedDigit())
                                        .foregroundStyle(k.text)
                                    Spacer(minLength: 4)
                                    if !privacyManager.isBlurred && item.unrealizedProfitTotal != 0 {
                                        let pos = item.unrealizedProfitTotal > 0
                                        Text(item.unrealizedProfitTotal.formattedSignedEUR())
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.75)
                                            .font(.system(.caption2, design: .rounded, weight: .semibold).monospacedDigit())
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

    // MARK: - Today

    func todayTiles(scoped: [StockItem]) -> some View {
        let toList = scoped.filter { $0.activeListedPlatforms.isEmpty }.count
        let toShip = parcels.filter { $0.status == .toPrepare }.count
        let risers = risingItemCount(in: scoped)
        let monthStart = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()
        let monthSales = sales.filter { $0.date >= monthStart && container.activeWorkspace.matches(isPersonal: $0.isPersonal) }
        let monthProfit = monthSales.reduce(0) { $0 + $1.netProfitBeforeTaxEUR }
        return VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsSection("À faire aujourd'hui")
            VStack(spacing: 0) {
                todayTile("À vendre", value: toList, detail: "hors ligne", icon: "tag.fill", tint: KardsTokens.vinted, alert: false) {
                    KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .vinted }
                }
                todayTile("À expédier", value: toShip, detail: "colis prêts", icon: "shippingbox.fill", tint: k.warn, alert: toShip > 0) {
                    KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .sales }
                }
                todayTile("Hausses", value: risers, detail: "dernier relevé", icon: "chart.line.uptrend.xyaxis", tint: k.gain, alert: false) {
                    showTerminalWall = true
                }
                todayTile("Vendu ce mois", value: monthSales.count,
                          detail: privacyManager.isBlurred ? "bénéfice masqué" : "\(monthProfit.formattedSignedEUR(fractionDigits: 0)) net",
                          icon: "eurosign.circle.fill", tint: k.gain, alert: false) {
                    KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .sales }
                }
            }
            .background(k.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous).strokeBorder(k.line, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous))
        }
    }

    func todayTile(_ title: String, value: Int, detail: String, icon: String, tint: Color, alert: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: KardsMetrics.s3) {
                Image(systemName: icon)
                    .kardsFont(15, weight: .semibold)
                    .foregroundStyle(alert ? k.warn : tint)
                    .frame(width: 36, height: 36)
                    .background((alert ? k.warn : tint).opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .kardsFont(15, weight: .semibold)
                        .foregroundStyle(k.text)
                        .lineLimit(1)
                    Text(detail)
                        .kardsFont(12, weight: .medium)
                        .foregroundStyle(k.textMuted)
                        .lineLimit(1)
                }
                Spacer(minLength: KardsMetrics.s2)
                Text(privacyManager.isBlurred ? "••" : "\(value)")
                    .kardsFont(17, weight: .bold)
                    .monospacedDigit()
                    .foregroundStyle(alert ? k.warn : k.text)
                Image(systemName: "chevron.right")
                    .kardsFont(12, weight: .semibold)
                    .foregroundStyle(k.textFaint)
            }
            .padding(.horizontal, KardsMetrics.s4)
            .frame(maxWidth: .infinity, minHeight: 64)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { Rectangle().fill(k.line).frame(height: 1).padding(.leading, 64) }
        }
        .buttonStyle(KardsPressStyle())
        .accessibilityElement(children: .combine)
    }

    // MARK: - Shortcuts

    func shortcuts(accent: Color) -> some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsSection("Pôles rapides") {
                KardsSectionLink(title: "Tout ouvrir") { container.showUniversalPortal = true }
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: KardsMetrics.s3), GridItem(.flexible(), spacing: KardsMetrics.s3)], spacing: KardsMetrics.s3) {
                KardsActionSquare(title: "Suite Vinted", icon: "tag.fill", tint: KardsTokens.vinted) {
                    KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .vinted }
                }
                KardsActionSquare(title: "Studio 9:16", icon: "video.badge.waveform.fill", tint: KardsTokens.studio) {
                    KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .social }
                }
                KardsActionSquare(title: "Ajouter au stock", icon: "plus", tint: accent) { showQuickAdd = true }
                KardsActionSquare(title: "Vendre", icon: "eurosign", tint: k.gain) { showQuickSale = true }
                KardsActionSquare(title: "Mur de cotes", icon: "tablecells", tint: k.info) { showTerminalWall = true }
                KardsActionSquare(title: "Classeurs", icon: "book.pages", tint: k.warn) { showBinder = true }
            }
        }
    }
}
