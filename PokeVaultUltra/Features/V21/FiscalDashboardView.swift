import SwiftData
import SwiftUI

/// Ajout #5 — net profit, DAC7 thresholds and CSV export. Indicative figures, not tax advice.
struct FiscalDashboardView: View {
    @Environment(AppContainer.self) private var container
    @Query(sort: \SaleRecord.date, order: .reverse) private var sales: [SaleRecord]
    @AppStorage("pv.fiscal.contributionRate.v1") private var contributionRate = FiscalEngine.defaultContributionRatePercent
    @State private var year = Calendar.current.component(.year, from: Date())
    @State private var exportURL: URL?
    @State private var errorMessage: String?
    @AppStorage("pv.fiscal.monthlyGoal.v1") private var monthlyGoal: Double = 500
    @AppStorage(KardsReminders.urssafKey) private var urssafReminder = false

    var body: some View {
        let workspace = container.activeWorkspace
        let summary = FiscalEngine.summary(sales: sales, year: year, workspace: workspace, contributionRatePercent: contributionRate)
        KardsScreen("Fiscalité & trésorerie") {
            let currentYear = Calendar.current.component(.year, from: Date())
            HStack(spacing: KardsMetrics.s2) {
                ForEach((currentYear - 2)...currentYear, id: \.self) { y in
                    KardsChip(String(y), isSelected: year == y) {
                        KardsMotion.animate(KardsMotion.quick) { year = y }
                    }
                    .accessibilityLabel("Année \(String(y))")
                }
                Spacer(minLength: 0)
                Text(workspace.fullLabel)
                    .kardsText(.caption)
                    .foregroundStyle(KardsTokens.textSecondary)
            }

            KardsHeroNumber(
                label: "Bénéfice net \(String(year))",
                value: euro(summary.netAfterContributionsEUR),
                caption: "\(summary.salesCount) vente\(summary.salesCount > 1 ? "s" : "") · après cotisations estimées"
            ) {
                KardsDelta(text: "\(euro(summary.grossEUR)) de CA",
                           direction: summary.netAfterContributionsEUR > 0 ? 1 : (summary.netAfterContributionsEUR < 0 ? -1 : 0))
            }
            VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                line("Ventes", "\(summary.salesCount)")
                line("Coût d'achat", euro(summary.purchaseCostEUR))
                line("Frais (plateforme, envoi, fournitures)", euro(summary.feesEUR))
                line("Bénéfice avant cotisations", euro(summary.netBeforeContributionsEUR))
                if workspace != .perso {
                    line("Cotisations estimées (\(String(format: "%.1f", contributionRate)) %)", euro(summary.contributionsEUR))
                    Stepper("Taux de cotisation", value: $contributionRate, in: 0...30, step: 0.1)
                        .kardsText(.caption)
                }
            }
            .kardsCard(padding: KardsMetrics.s3)

            if workspace != .perso {
                let monthGross = sales
                    .filter { !$0.isPersonal && Calendar.current.isDate($0.date, equalTo: Date(), toGranularity: .month) }
                    .reduce(0) { $0 + $1.grossAmountEUR }
                KardsSection("Objectif du mois", subtitle: "Chiffre d'affaires Pro")
                VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                    gauge("\(euro(monthGross)) / \(euro(monthlyGoal))", value: monthlyGoal > 0 ? monthGross / monthlyGoal : 0)
                    Stepper("Objectif : \(euro(monthlyGoal))", value: $monthlyGoal, in: 50...20_000, step: 50)
                        .kardsText(.caption)
                    Toggle("Rappel URSSAF chaque trimestre", isOn: $urssafReminder)
                        .kardsText(.caption)
                        .frame(minHeight: 44)
                        .onChange(of: urssafReminder) { _, enabled in
                            Task {
                                let scheduled = await KardsReminders.setURSSAFReminder(enabled)
                                if !scheduled {
                                    urssafReminder = false
                                    errorMessage = "Autorise les notifications de KARDS dans Réglages iOS pour le rappel URSSAF."
                                }
                            }
                        }
                }
                .kardsCard(padding: KardsMetrics.s3)
            }

            KardsSection("Seuils DAC7", subtitle: "Déclaration par Vinted dès 30 ventes ou 2 000 € par an")
            VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                gauge("Ventes : \(summary.salesCount) / 30", value: summary.dac7SalesRatio)
                gauge("Montant : \(euro(summary.grossEUR)) / 2 000 €", value: summary.dac7RevenueRatio)
                if summary.reachesDAC7 {
                    Label("Seuil atteint : tes ventes seront déclarées au fisc.", systemImage: "exclamationmark.triangle.fill")
                        .kardsText(.caption)
                        .foregroundStyle(KardsTokens.warning)
                } else if summary.nearsDAC7 {
                    Label("Bientôt : encore \(max(0, 30 - summary.salesCount)) ventes ou \(euro(max(0, 2_000 - summary.grossEUR))) avant la déclaration DAC7.",
                          systemImage: "bell.badge.fill")
                        .kardsText(.caption)
                        .foregroundStyle(KardsTokens.warning)
                }
            }
            .kardsCard(padding: KardsMetrics.s3)

            if workspace != .perso {
                KardsSection("Plafond micro-entreprise", subtitle: "Achat-revente, valeur indicative")
                gauge("\(euro(summary.grossEUR)) / \(euro(FiscalEngine.microEnterpriseCeilingEUR))",
                      value: summary.grossEUR / FiscalEngine.microEnterpriseCeilingEUR)
                    .kardsCard(padding: KardsMetrics.s3)
            }

            if let errorMessage {
                Text(errorMessage).kardsText(.callout).foregroundStyle(KardsTokens.loss)
            }
            Button {
                exportCSV(workspace: workspace)
            } label: {
                Label("Exporter le livre des recettes (CSV)", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(KardsTokens.accent())
            .accessibilityLabel(Text("Exporter le livre des recettes \(String(year)) en CSV"))
            Button {
                exportPDF(summary: summary, workspace: workspace)
            } label: {
                Label("Exporter le bilan annuel (PDF)", systemImage: "doc.richtext")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(Text("Exporter le bilan fiscal \(String(year)) en PDF"))
            if let exportURL {
                ShareLink(item: exportURL) {
                    Label("Partager le fichier", systemImage: "doc.text")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
            }
            Text("Montants indicatifs calculés sur tes ventes enregistrées. Vérifie avec l'URSSAF ou un comptable.")
                .kardsText(.caption)
                .foregroundStyle(KardsTokens.textSecondary)
        }
    }

    private func line(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).kardsText(.callout).foregroundStyle(KardsTokens.textSecondary)
            Spacer()
            Text(value).kardsText(.bodyStrong).monospacedDigit().foregroundStyle(KardsTokens.text)
        }
        .accessibilityElement(children: .combine)
    }

    private func gauge(_ title: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s1) {
            Text(title).kardsText(.caption).foregroundStyle(KardsTokens.text)
            KardsProgress(value: value, tint: value >= 1 ? KardsTokens.warning : KardsTokens.gain)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text("\(Int(min(value, 9.99) * 100)) %"))
    }

    private func exportCSV(workspace: WorkspaceScope) {
        let csv = FiscalEngine.receiptsCSV(sales: sales, year: year, workspace: workspace)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("KARDS_Livre_Recettes_\(year).csv")
        do {
            try csv.write(to: url, atomically: true, encoding: .utf8)
            exportURL = url
            errorMessage = nil
            Haptics.success()
        } catch {
            errorMessage = "Export impossible : \(error.localizedDescription)"
        }
    }

    private func exportPDF(summary: FiscalSummary, workspace: WorkspaceScope) {
        let data = FiscalReportPDF.render(summary: summary, sales: sales, workspace: workspace)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("KARDS_Bilan_\(year).pdf")
        do {
            try data.write(to: url, options: .atomic)
            exportURL = url
            errorMessage = nil
            Haptics.success()
        } catch {
            errorMessage = "Export PDF impossible : \(error.localizedDescription)"
        }
    }

    private func euro(_ value: Double) -> String {
        value.formatted(.currency(code: "EUR"))
    }
}
