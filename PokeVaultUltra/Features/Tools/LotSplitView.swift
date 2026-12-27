import SwiftUI

struct LotSplitView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var totalLotCostEUR: Double = 120
    @State private var items: [LotSplitInputItem] = [
        LotSplitInputItem(name: "Dracaufeu ex 199/165", marketQuoteEUR: 145),
        LotSplitInputItem(name: "Tortank ex 200/165", marketQuoteEUR: 58),
        LotSplitInputItem(name: "Florizarre ex 198/165", marketQuoteEUR: 52)
    ]
    @State private var newName = ""
    @State private var newQuote: Double = 10

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section("Coût total du lot / ouverture") {
                    HStack {
                        Text("Prix d'achat total (€)")
                        Spacer()
                        TextField("120", value: $totalLotCostEUR, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                }

                Section("Ajouter une carte au lot") {
                    TextField("Nom de la carte", text: $newName)
                    HStack {
                        Text("Cote unitaire (€)")
                        Spacer()
                        TextField("10", value: $newQuote, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    Button("Ajouter au calcul") {
                        guard !newName.isEmpty else { return }
                        items.append(LotSplitInputItem(name: newName, marketQuoteEUR: newQuote))
                        newName = ""
                        newQuote = 10
                    }
                }

                Section("PRU calculés au prorata des cotes") {
                    let results = LotSplitCalculator.split(totalLotCostEUR: totalLotCostEUR, items: items)
                    ForEach(results) { row in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.name).font(KardsFont.cardTitle)
                                Text("Cote : \(row.marketQuoteUnitEUR.formattedEUR()) • Poids \(String(format: "%.1f", row.weightPercent)) %")
                                    .font(KardsFont.micro)
                                    .foregroundStyle(KardsTokens.textSecondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing) {
                                Text("PRU").font(KardsFont.micro).foregroundStyle(KardsTokens.textSecondary)
                                Text(row.allocatedPRUUnitEUR.formattedEUR())
                                    .font(.subheadline.bold())
                                    .foregroundStyle(KardsTokens.accent())
                            }
                        }
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Dégroupage de lot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
        }
    }
}
