import SwiftUI
import SwiftData

/// Month revenue and listing funnel of the standalone sales hub: its queries only live while the overview is on screen.
struct SalesHubOverview: View {
    @Environment(AppContainer.self) private var container
    @Query private var monthSales: [SaleRecord]
    @Query(filter: #Predicate<StockItem> { $0.quantity > 0 }) private var heldItems: [StockItem]
    /// Every status other than the known later ones: like `Parcel.status`, an unknown raw value counts as « À emballer ».
    @Query(filter: #Predicate<Parcel> {
        $0.statusRaw != "packed" && $0.statusRaw != "shipped" && $0.statusRaw != "delivered" && $0.statusRaw != "issue"
    }) private var parcelsToShip: [Parcel]
    private let onShowParcels: () -> Void

    init(workspace: WorkspaceScope, monthStart: Date, onShowParcels: @escaping () -> Void) {
        _monthSales = Query(filter: Self.salesPredicate(workspace, since: monthStart))
        self.onShowParcels = onShowParcels
    }

    private static func salesPredicate(_ workspace: WorkspaceScope, since start: Date) -> Predicate<SaleRecord> {
        switch workspace {
        case .all: return #Predicate<SaleRecord> { $0.date >= start }
        case .pro: return #Predicate<SaleRecord> { $0.date >= start && $0.isPersonal == false }
        case .perso: return #Predicate<SaleRecord> { $0.date >= start && $0.isPersonal == true }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            monthHero
            salesFunnel
        }
    }

    /// Dominant figure of the screen: revenue of the current month.
    private var monthHero: some View {
        let sold = monthSales
        let revenue = sold.reduce(0) { $0 + $1.grossAmountEUR }
        let profit = sold.reduce(0) { $0 + $1.netProfitBeforeTaxEUR }
        return KardsHeroNumber(
            label: "Chiffre d'affaires du mois",
            value: revenue.formattedEUR(),
            caption: "\(sold.count) vente\(sold.count > 1 ? "s" : "")"
        ) {
            if !sold.isEmpty {
                KardsDelta(text: "\(profit.formattedSignedEUR()) de marge", direction: profit > 0 ? 1 : (profit < 0 ? -1 : 0))
            }
        }
    }

    /// To list → online → to ship, interactive 1-tap funnel for the active universe.
    private var salesFunnel: some View {
        let scoped = heldItems.filter { container.activeWorkspace.holds($0) }
        let toList = scoped.filter { $0.activeListedPlatforms.isEmpty }.count
        let online = scoped.count - toList
        let toShip = parcelsToShip.count
        return HStack(spacing: KardsMetrics.s2) {
            funnelColumn("À lister", value: toList, icon: "tag.fill", tint: KardsTokens.vinted) {
                KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .vinted }
            }
            funnelColumn("En ligne", value: online, icon: "checkmark.seal.fill", tint: KardsTokens.gain) {
                KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .vinted }
            }
            funnelColumn("À expédier", value: toShip, icon: "shippingbox.fill", tint: KardsTokens.warning, alert: toShip > 0) {
                KardsMotion.animate(KardsMotion.quick) { onShowParcels() }
            }
        }
    }

    private func funnelColumn(_ title: String, value: Int, icon: String, tint: Color, alert: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon)
                    .kardsText(.caption).fontWeight(.bold)
                    .foregroundStyle(alert ? KardsTokens.warning : tint)
                    .frame(width: 24, height: 24)
                    .background((alert ? KardsTokens.warning : tint).opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text("\(value)")
                    .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(alert ? KardsTokens.warning : KardsTokens.text)
                Text(title)
                    .kardsText(.caption).fontWeight(.medium)
                    .foregroundStyle(KardsTokens.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM, tint: alert ? KardsTokens.warning : nil)
        }
        .buttonStyle(KardsPressStyle())
        .accessibilityElement(children: .combine)
    }
}
