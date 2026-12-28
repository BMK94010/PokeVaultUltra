import SwiftUI
import SwiftData
import Charts
import PhotosUI
import UIKit

extension ItemDetailView {
    var figures: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsHeroNumber(label: "Prix de vente", value: item.effectiveSalePriceUnit.formattedEUR()) {
                if item.purchasePriceUnit > 0 {
                    KardsDelta(
                        text: "\(item.unrealizedProfitTotal.formattedSignedEUR()) · \(item.unrealizedProfitPercent.formattedSignedPercent())",
                        direction: item.unrealizedProfitTotal > 0 ? 1 : (item.unrealizedProfitTotal < 0 ? -1 : 0)
                    )
                }
            }
            KardsAdaptiveStack {
                KardsStatTile(label: "Prix d'achat", value: item.purchasePriceUnit.formattedEUR())
                if item.itemType == .sealedProduct {
                    KardsStatTile(label: "Cote", value: item.marketQuoteUnit > 0 ? item.marketQuoteUnit.formattedEUR() : "Pas de cote")
                }
            }
            if item.itemType != .singleCard {
                let days = Calendar.current.dateComponents([.day], from: item.purchaseDate, to: Date()).day ?? 0
                Text("Acheté le \(item.purchaseDate.formatted(date: .abbreviated, time: .omitted)) · gardé \(days) j\(item.purchasePriceUnit > 0 ? " · plus-value \(item.unrealizedProfitTotal.formattedSignedEUR())" : "")")
                    .font(.footnote)
                    .foregroundStyle(KardsTokens.textSecondary)
            }
        }
    }

    @ViewBuilder var priceHistory: some View {
        if let history = item.priceHistory, history.count >= 2 {
            VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                KardsSection("Historique de cote")
                Chart(history.sorted { $0.date < $1.date }) { snapshot in
                    LineMark(x: .value("Date", snapshot.date), y: .value("Cote", snapshot.valueEUR))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(KardsTokens.accent())
                    AreaMark(x: .value("Date", snapshot.date), y: .value("Cote", snapshot.valueEUR))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(LinearGradient(colors: [KardsTokens.accent().opacity(0.25), .clear],
                                                        startPoint: .top, endPoint: .bottom))
                }
                .frame(height: 160)
                .accessibilityLabel("Courbe de l'historique de cote")
            }
        }
    }

    var gradingSimulator: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            Picker("Société", selection: $gradingCompany) {
                ForEach(GradingCompany.allCases) { company in Text(company.label).tag(company) }
            }
            .pickerStyle(.segmented)

            HStack {
                Text("Valeur estimée une fois gradée")
                    .kardsText(.callout)
                    .foregroundStyle(k.textMuted)
                Spacer()
                TextField("0", value: $estimatedGradedPrice, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .kardsText(.amountS)
                    .padding(.horizontal, KardsMetrics.s3)
                    .frame(width: 110, height: KardsMetrics.touch)
                    .background(k.surfaceRaised, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                    .accessibilityLabel("Valeur estimée une fois gradée, en euros")
            }

            let roi = GradingROICalculator.evaluate(
                rawValueEUR: item.effectiveValuationUnit,
                estimatedGradedValueEUR: estimatedGradedPrice,
                company: gradingCompany
            )
            HStack {
                Text("Gain net estimé : \(roi.netGainEUR.formattedSignedEUR())")
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .kardsText(.bodyStrong)
                    .foregroundStyle(roi.isWorthGrading ? k.gain : k.loss)
                    .currencyStyle()
                Spacer()
                KardsPill(text: roi.isWorthGrading ? "Rentable" : "À éviter", tint: roi.isWorthGrading ? k.gain : k.loss)
            }
        }
    }
}
