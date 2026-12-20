import SwiftUI

struct PortfolioHeaderCard: View {
    let totalValue: Double
    let totalCost: Double
    let unrealizedProfit: Double
    let unrealizedPercent: Double
    let monthlyNetProfit: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(KardsTokens.gain)
                            .frame(width: 6, height: 6)
                        Text("VALEUR DU COFFRE")
                            .kardsFont(10, weight: .bold)
                            .tracking(0.8)
                            .foregroundStyle(KardsTokens.textSecondary)
                    }
                    Text(totalValue.formattedEUR())
                        .kardsFont(36, weight: .bold, design: .rounded)
                        .foregroundStyle(KardsTokens.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .contentTransition(.numericText())
                        .currencyStyle()
                }
                Spacer(minLength: 8)
                StatusBadge(
                    text: unrealizedPercent.formattedSignedPercent(),
                    color: unrealizedProfit >= 0 ? KardsTokens.gain : KardsTokens.loss,
                    icon: unrealizedProfit >= 0 ? "arrow.up.right" : "arrow.down.right"
                )
            }

            Rectangle()
                .fill(KardsTokens.hairline.opacity(0.8))
                .frame(height: 1)

            HStack(spacing: 0) {
                statColumn(title: "Coût d'achat", value: totalCost.formattedEUR(), color: KardsTokens.text)
                verticalDivider
                statColumn(
                    title: "Plus-value",
                    value: unrealizedProfit.formattedSignedEUR(),
                    color: unrealizedProfit >= 0 ? KardsTokens.gain : KardsTokens.loss
                )
                verticalDivider
                statColumn(
                    title: "Net du mois",
                    value: monthlyNetProfit.formattedSignedEUR(),
                    color: monthlyNetProfit >= 0 ? KardsTokens.gain : KardsTokens.loss
                )
            }
        }
        .kardsCard(.hero, padding: KardsMetrics.s5)
    }

    private var verticalDivider: some View {
        Rectangle()
            .fill(KardsTokens.hairline.opacity(0.7))
            .frame(width: 1, height: 28)
            .padding(.horizontal, 10)
    }

    private func statColumn(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(KardsFont.micro)
                .foregroundStyle(KardsTokens.textSecondary)
                .lineLimit(1)
            Text(value)
                .kardsFont(14, weight: .semibold, design: .rounded)
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .contentTransition(.numericText())
                .currencyStyle()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
