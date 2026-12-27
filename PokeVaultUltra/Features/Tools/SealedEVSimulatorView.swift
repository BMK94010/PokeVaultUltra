import SwiftUI

/// SOTA Sealed vs Opening EV Simulator (Expected Value vs Sealed CAGR)
struct SealedEVSimulatorView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var productPriceEUR: Double = 199.90
    @State private var boosterCount: Int = 36
    @State private var avgDoubleRareEUR: Double = 2.5
    @State private var avgIREUR: Double = 9.0
    @State private var avgSIREUR: Double = 65.0
    @State private var avgHyperRareEUR: Double = 32.0
    @State private var expectedSealedAnnualCAGR: Double = 18.0
    @State private var holdYears: Int = 2

    // Modern EV / ME average pull rates per booster
    private var expectedOpeningEV: Double {
        let b = Double(boosterCount)
        let evDoubleRare = b * (1.0 / 6.0) * avgDoubleRareEUR
        let evIR = b * (1.0 / 12.0) * avgIREUR
        let evSIR = b * (1.0 / 72.0) * avgSIREUR
        let evHyper = b * (1.0 / 130.0) * avgHyperRareEUR
        let bulkAndHolo = b * 0.45
        return evDoubleRare + evIR + evSIR + evHyper + bulkAndHolo
    }

    private var openingROI: Double {
        guard productPriceEUR > 0 else { return 0 }
        return ((expectedOpeningEV - productPriceEUR) / productPriceEUR) * 100.0
    }

    private var projectedSealedValue: Double {
        productPriceEUR * pow(1.0 + (expectedSealedAnnualCAGR / 100.0), Double(holdYears))
    }

    private var sealedNetGain: Double {
        projectedSealedValue - productPriceEUR
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section("Produit Scellé") {
                    HStack {
                        Text("Prix d'achat (€)")
                        Spacer()
                        TextField("199.90", value: $productPriceEUR, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                    }
                    Stepper("Boosters : \(boosterCount)", value: $boosterCount, in: 1...72)
                    Stepper("Horizon garde scellé : \(holdYears) an(s)", value: $holdYears, in: 1...10)
                    VStack(alignment: .leading) {
                        Text("CAGR Scellé estimé : +\(Int(expectedSealedAnnualCAGR)) % / an")
                            .font(KardsFont.caption)
                        Slider(value: $expectedSealedAnnualCAGR, in: 5...45, step: 1)
                            .tint(KardsTokens.gain)
                    }
                }

                Section("Cotes moyennes des hits de la série") {
                    priceRow("Double Rare (ex)", value: $avgDoubleRareEUR)
                    priceRow("Illustration Rare (IR)", value: $avgIREUR)
                    priceRow("Illustration Spéciale (SIR)", value: $avgSIREUR)
                    priceRow("Hyper Rare (Gold)", value: $avgHyperRareEUR)
                }

                Section("Verdict EV : Ouvrir vs Garder Scellé") {
                    LabeledContent("EV Ouverture estimée") {
                        Text("\(expectedOpeningEV.formattedEUR()) (\(String(format: "%+.0f", openingROI))%)")
                            .font(KardsFont.cardTitle)
                            .foregroundStyle(openingROI >= 0 ? KardsTokens.gain : KardsTokens.loss)
                    }
                    LabeledContent("Valeur Scellé à +\(holdYears) an(s)") {
                        Text("\(projectedSealedValue.formattedEUR()) (+\(sealedNetGain.formattedEUR()))")
                            .font(KardsFont.cardTitle)
                            .foregroundStyle(KardsTokens.gain)
                    }
                    Text(
                        projectedSealedValue > expectedOpeningEV
                        ? "Verdict : GARDER SCELLÉ — l'espérance de gain à l'ouverture est inférieure de \((projectedSealedValue - expectedOpeningEV).formattedEUR()) au rendement scellé."
                        : "Verdict : OUVERTURE FAVORABLE — la valeur moyenne des chases dépasse la projection scellée."
                    )
                    .font(KardsFont.caption)
                    .foregroundStyle(KardsTokens.textSecondary)
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Ouvrir ou garder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }

    private func priceRow(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 80)
            Text("€").foregroundStyle(KardsTokens.textSecondary)
        }
    }
}
