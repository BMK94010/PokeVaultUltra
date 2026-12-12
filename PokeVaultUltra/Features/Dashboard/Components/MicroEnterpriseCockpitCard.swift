import SwiftUI

struct MicroEnterpriseCockpitCard: View {
    let summary: MicroEnterpriseSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Cockpit Micro-Entreprise", systemImage: "building.columns.fill")
                    .font(PVTypography.cardTitle)
                    .foregroundStyle(PVTheme.textPrimary)
                Spacer()
                StatusBadge(
                    text: "URSSAF \(String(format: "%.1f", summary.urssafRatePercent))%",
                    color: PVTheme.accentPrimary
                )
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("CA du mois")
                        .font(PVTypography.micro)
                        .foregroundStyle(PVTheme.textSecondary)
                    Text(summary.monthlyRevenueEUR.formattedEUR())
                        .font(.subheadline.bold())
                        .foregroundStyle(PVTheme.textPrimary)
                        .currencyStyle()
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 2) {
                    Text("URSSAF mois")
                        .font(PVTypography.micro)
                        .foregroundStyle(PVTheme.textSecondary)
                    Text(summary.monthlyURSSAFEUR.formattedEUR())
                        .font(.subheadline.bold())
                        .foregroundStyle(PVTheme.warning)
                        .currencyStyle()
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 2) {
                    Text("CA annuel")
                        .font(PVTypography.micro)
                        .foregroundStyle(PVTheme.textSecondary)
                    Text(summary.annualRevenueEUR.formattedEUR())
                        .font(.subheadline.bold())
                        .foregroundStyle(PVTheme.positive)
                        .currencyStyle()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Plafond annuel achat-revente")
                        .font(PVTypography.micro)
                        .foregroundStyle(PVTheme.textSecondary)
                    Spacer()
                    Text("\(String(format: "%.1f", summary.ceilingUsageRatio * 100)) %")
                        .font(PVTypography.micro)
                        .foregroundStyle(PVTheme.textPrimary)
                }
                ProgressView(value: summary.ceilingUsageRatio)
                    .tint(summary.ceilingUsageRatio > 0.8 ? PVTheme.warning : PVTheme.accentPrimary)
            }
        }
        .pvCardSurface()
    }
}
