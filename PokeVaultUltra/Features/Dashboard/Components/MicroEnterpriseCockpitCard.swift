import SwiftUI

struct MicroEnterpriseCockpitCard: View {
    let summary: MicroEnterpriseSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Cockpit Micro-Entreprise", systemImage: "building.columns.fill")
                    .font(KardsFont.cardTitle)
                    .foregroundStyle(KardsTokens.text)
                Spacer()
                StatusBadge(
                    text: "URSSAF \(String(format: "%.1f", summary.urssafRatePercent))%",
                    color: KardsTokens.accent()
                )
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("CA du mois")
                        .font(KardsFont.micro)
                        .foregroundStyle(KardsTokens.textSecondary)
                    Text(summary.monthlyRevenueEUR.formattedEUR())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .font(.subheadline.bold())
                        .foregroundStyle(KardsTokens.text)
                        .currencyStyle()
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 2) {
                    Text("URSSAF mois")
                        .font(KardsFont.micro)
                        .foregroundStyle(KardsTokens.textSecondary)
                    Text(summary.monthlyURSSAFEUR.formattedEUR())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .font(.subheadline.bold())
                        .foregroundStyle(KardsTokens.warning)
                        .currencyStyle()
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 2) {
                    Text("CA annuel")
                        .font(KardsFont.micro)
                        .foregroundStyle(KardsTokens.textSecondary)
                    Text(summary.annualRevenueEUR.formattedEUR())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .font(.subheadline.bold())
                        .foregroundStyle(KardsTokens.gain)
                        .currencyStyle()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Plafond annuel achat-revente")
                        .font(KardsFont.micro)
                        .foregroundStyle(KardsTokens.textSecondary)
                    Spacer()
                    Text("\(String(format: "%.1f", summary.ceilingUsageRatio * 100)) %")
                        .font(KardsFont.micro)
                        .foregroundStyle(KardsTokens.text)
                }
                ProgressView(value: summary.ceilingUsageRatio)
                    .tint(summary.ceilingUsageRatio > 0.8 ? KardsTokens.warning : KardsTokens.accent())
            }
        }
        .kardsCard()
    }
}
