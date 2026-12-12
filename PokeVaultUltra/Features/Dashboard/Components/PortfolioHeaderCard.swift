import SwiftUI

struct PortfolioHeaderCard: View {
    let totalValue: Double
    let totalCost: Double
    let unrealizedProfit: Double
    let unrealizedPercent: Double
    let monthlyNetProfit: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Valeur potentielle du coffre")
                        .font(PVTypography.caption)
                        .foregroundStyle(PVTheme.textSecondary)
                    Text(totalValue.formattedEUR())
                        .font(PVTypography.heroValue)
                        .foregroundStyle(PVTheme.textPrimary)
                        .currencyStyle()
                }
                Spacer()
                StatusBadge(
                    text: unrealizedPercent.formattedSignedPercent(),
                    color: unrealizedProfit >= 0 ? PVTheme.positive : PVTheme.negative,
                    icon: unrealizedProfit >= 0 ? "arrow.up.right" : "arrow.down.right"
                )
            }

            Divider().overlay(PVTheme.borderSubtle)

            HStack(spacing: 12) {
                statColumn(title: "Coût d'achat", value: totalCost.formattedEUR(), color: PVTheme.textPrimary)
                statColumn(
                    title: "Plus-value latente",
                    value: unrealizedProfit.formattedSignedEUR(),
                    color: unrealizedProfit >= 0 ? PVTheme.positive : PVTheme.negative
                )
                statColumn(
                    title: "Net du mois",
                    value: monthlyNetProfit.formattedSignedEUR(),
                    color: monthlyNetProfit >= 0 ? PVTheme.positive : PVTheme.negative
                )
            }
        }
        .pvCardSurface()
    }

    private func statColumn(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(PVTypography.micro)
                .foregroundStyle(PVTheme.textSecondary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .currencyStyle()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
