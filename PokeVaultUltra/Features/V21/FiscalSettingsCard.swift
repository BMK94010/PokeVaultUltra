import SwiftUI

/// Turn the tax module on or off and set its rate, for Pro and for Perso separately.
struct FiscalSettingsCard: View {
    @AppStorage(KardsFiscalSettings.proEnabledKey) private var proEnabled = true
    @AppStorage(KardsFiscalSettings.persoEnabledKey) private var persoEnabled = false
    @AppStorage(KardsFiscalSettings.proRateKey) private var proRate = FiscalEngine.defaultContributionRatePercent
    @AppStorage(KardsFiscalSettings.persoRateKey) private var persoRate = KardsFiscalSettings.defaultPersoRatePercent

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            Text("Fiscalité").kardsText(.section).foregroundStyle(KardsTokens.textSecondary)
            block(title: "Pro (micro-entreprise)", subtitle: "Cotisations URSSAF sur le chiffre d'affaires",
                  isOn: $proEnabled, rate: $proRate, range: 0...30)
            Divider().overlay(KardsTokens.hairline)
            block(title: "Perso (particulier)", subtitle: "Taxe sur les objets de collection, seulement pour une vente de plus de 5 000 €",
                  isOn: $persoEnabled, rate: $persoRate, range: 0...40)
            Text("Chiffres indicatifs, pas un conseil fiscal.")
                .kardsText(.micro)
                .foregroundStyle(KardsTokens.textTertiary)
        }
        .kardsCard(padding: KardsMetrics.s4)
    }

    private func block(title: String, subtitle: String, isOn: Binding<Bool>, rate: Binding<Double>,
                       range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            Toggle(isOn: isOn) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).kardsText(.bodyStrong).foregroundStyle(KardsTokens.text)
                    Text(subtitle).kardsText(.caption).foregroundStyle(KardsTokens.textSecondary)
                }
            }
            .tint(KardsTokens.accent())
            .frame(minHeight: 44)
            .accessibilityLabel("Fiscalité \(title)")
            if isOn.wrappedValue {
                Stepper(value: rate, in: range, step: 0.1) {
                    Text("Taux : \(String(format: "%.1f", rate.wrappedValue).replacingOccurrences(of: ".", with: ",")) %")
                        .kardsText(.callout)
                        .foregroundStyle(KardsTokens.text)
                }
                .frame(minHeight: 44)
                .accessibilityLabel("Taux \(title)")
            }
        }
    }
}
