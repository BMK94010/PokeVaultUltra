import SwiftUI

struct QuickAlertsSection: View {
    let parcelsToPrepare: Int
    let lowSuppliesCount: Int
    let dormantItemsCount: Int
    let wishlistHitsCount: Int
    let onOpenSales: () -> Void
    let onOpenStocks: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Alertes rapides")
                .font(PVTypography.cardTitle)
                .foregroundStyle(PVTheme.textPrimary)

            VStack(spacing: 8) {
                alertRow(
                    icon: "shippingbox.fill",
                    title: "Colis à préparer",
                    count: parcelsToPrepare,
                    color: parcelsToPrepare > 0 ? PVTheme.warning : PVTheme.positive,
                    action: onOpenSales
                )
                alertRow(
                    icon: "tray.full.fill",
                    title: "Fournitures sous le seuil",
                    count: lowSuppliesCount,
                    color: lowSuppliesCount > 0 ? PVTheme.negative : PVTheme.positive,
                    action: onOpenSales
                )
                alertRow(
                    icon: "clock.badge.exclamationmark",
                    title: "Stock dormant (> 30 jours)",
                    count: dormantItemsCount,
                    color: dormantItemsCount > 0 ? PVTheme.warning : PVTheme.textSecondary,
                    action: onOpenStocks
                )
                alertRow(
                    icon: "star.fill",
                    title: "Wishlist au prix cible",
                    count: wishlistHitsCount,
                    color: wishlistHitsCount > 0 ? PVTheme.positive : PVTheme.textSecondary,
                    action: onOpenStocks
                )
            }
        }
        .pvCardSurface()
    }

    private func alertRow(icon: String, title: String, count: Int, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(color)
                    .frame(width: 24)
                Text(title)
                    .font(PVTypography.body)
                    .foregroundStyle(PVTheme.textPrimary)
                Spacer()
                StatusBadge(text: "\(count)", color: color)
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
}
