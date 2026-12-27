import SwiftUI
import SwiftData

struct OfferSimulatorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppContainer.self) private var container
    @Query private var items: [StockItem]

    @State private var selectedIds: Set<UUID> = []
    @State private var proposedOfferEUR: Double = 0
    @State private var channel: SaleChannel = .vinted
    @State private var supplyCostEUR: Double = 0.50

    private var selectedItems: [StockItem] {
        items.filter { selectedIds.contains($0.id) }
    }

    private var totalTargetPrice: Double {
        selectedItems.reduce(0) { $0 + $1.effectiveSalePriceUnit }
    }

    private var totalPRU: Double {
        selectedItems.reduce(0) { $0 + $1.purchasePriceUnit }
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section("Sélection des cartes (\(selectedItems.count))") {
                    ForEach(items.filter { $0.quantity > 0 }.prefix(30)) { item in
                        Button {
                            if selectedIds.contains(item.id) { selectedIds.remove(item.id) }
                            else { selectedIds.insert(item.id) }
                            proposedOfferEUR = totalTargetPrice
                            Haptics.selection()
                        } label: {
                            HStack {
                                Image(systemName: selectedIds.contains(item.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(KardsTokens.accent())
                                Text(item.name).foregroundStyle(KardsTokens.text)
                                Spacer()
                                Text(item.effectiveSalePriceUnit.formattedEUR())
                                    .foregroundStyle(KardsTokens.textSecondary)
                                    .currencyStyle()
                            }
                        }
                    }
                }

                Section("Offre acheteur") {
                    Picker("Canal", selection: $channel) {
                        ForEach(SaleChannel.allCases) { c in Text(c.label).tag(c) }
                    }
                    HStack {
                        Text("Offre reçue (€)")
                        Spacer()
                        TextField("0", value: $proposedOfferEUR, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("Coût fournitures (€)")
                        Spacer()
                        TextField("0,50", value: $supplyCostEUR, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                }

                Section("Résultat net réel") {
                    let discountPct = totalTargetPrice > 0 ? ((totalTargetPrice - proposedOfferEUR) / totalTargetPrice) * 100 : 0
                    let fees = proposedOfferEUR * (channel.defaultFeePercent / 100.0)
                    let urssaf = proposedOfferEUR * (container.effectiveTaxRatePercent / 100.0)
                    let netMargin = proposedOfferEUR - fees - supplyCostEUR - urssaf - totalPRU

                    LabeledContent("Prix affiché total", value: totalTargetPrice.formattedEUR())
                    LabeledContent("Remise accordée", value: String(format: "%.1f %%", discountPct))
                    LabeledContent("PRU total", value: totalPRU.formattedEUR())
                    LabeledContent("Frais + URSSAF", value: (fees + urssaf + supplyCostEUR).formattedEUR())
                    LabeledContent("Marge nette finale", value: netMargin.formattedSignedEUR())
                        .foregroundStyle(netMargin >= 0 ? KardsTokens.gain : KardsTokens.loss)
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Simuler une offre")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
        }
    }
}
