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

            VStack(spacing: 0) {
                alertRow(
                    icon: "shippingbox.fill",
                    title: "Colis à préparer",
                    count: parcelsToPrepare,
                    color: parcelsToPrepare > 0 ? PVTheme.warning : PVTheme.positive,
                    action: onOpenSales
                )
                rowDivider
                alertRow(
                    icon: "tray.full.fill",
                    title: "Fournitures sous le seuil",
                    count: lowSuppliesCount,
                    color: lowSuppliesCount > 0 ? PVTheme.negative : PVTheme.positive,
                    action: onOpenSales
                )
                rowDivider
                alertRow(
                    icon: "clock.badge.exclamationmark",
                    title: "Stock dormant (> 30 jours)",
                    count: dormantItemsCount,
                    color: dormantItemsCount > 0 ? PVTheme.warning : PVTheme.textSecondary,
                    action: onOpenStocks
                )
                rowDivider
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

    private var rowDivider: some View {
        Rectangle()
            .fill(PVTheme.borderSubtle.opacity(0.65))
            .frame(height: 1)
            .padding(.leading, 38)
    }

    private func alertRow(icon: String, title: String, count: Int, color: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(width: 28, height: 28)
                    .background(color.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                Text(title)
                    .font(PVTypography.body)
                    .foregroundStyle(PVTheme.textPrimary)

                Spacer()

                StatusBadge(text: "\(count)", color: color)

                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PVTheme.textSecondary.opacity(0.6))
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
