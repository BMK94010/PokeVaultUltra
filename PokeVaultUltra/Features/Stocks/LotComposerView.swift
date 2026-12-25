import SwiftUI

/// Builds a resale lot from the stock with a suggested price (sum of quotes × discount) and a ready Vinted text.
struct LotComposerView: View {
    let items: [StockItem]
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<UUID> = []
    @State private var discount: Double = 15

    private var chosen: [StockItem] { items.filter { selected.contains($0.id) } }
    private var quoteTotal: Double { chosen.reduce(0) { $0 + $1.effectiveValuationUnit } }
    private var costTotal: Double { chosen.reduce(0) { $0 + $1.purchasePriceUnit } }
    private var suggested: Double { (quoteTotal * (1 - discount / 100)).rounded(.down) + 0.90 }

    static func lotText(_ items: [StockItem], price: Double) -> String {
        let lines = items.map { "• \($0.name) \($0.cardNumber ?? "") (\($0.language.shortCode))" }.joined(separator: "\n")
        return "Lot de \(items.count) cartes Pokémon\n\(lines)\n\nPrix du lot : \(price.formatted(.currency(code: "EUR")))"
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Cartes", value: "\(chosen.count)")
                    LabeledContent("Cote cumulée", value: quoteTotal.formatted(.currency(code: "EUR")))
                    LabeledContent("Coût d'achat", value: costTotal.formatted(.currency(code: "EUR")))
                    Stepper("Remise lot : \(Int(discount)) %", value: $discount, in: 0...50, step: 5)
                    LabeledContent("Prix conseillé", value: chosen.isEmpty ? "—" : suggested.formatted(.currency(code: "EUR")))
                        .font(.headline)
                    if !chosen.isEmpty {
                        ShareLink(item: Self.lotText(chosen, price: suggested)) {
                            Label("Copier / partager l'annonce du lot", systemImage: "square.and.arrow.up")
                        }
                        .frame(minHeight: 44)
                    }
                }
                Section("Choisir les cartes") {
                    ForEach(items) { item in
                        Button {
                            if selected.contains(item.id) { selected.remove(item.id) } else { selected.insert(item.id) }
                        } label: {
                            HStack {
                                Image(systemName: selected.contains(item.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected.contains(item.id) ? KardsTokens.gain : KardsTokens.textSecondary)
                                Text(item.name).lineLimit(1)
                                Spacer()
                                Text(item.effectiveValuationUnit.formatted(.currency(code: "EUR")))
                                    .monospacedDigit()
                                    .lineLimit(1)
                            }
                            .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(item.name)
                        .accessibilityAddTraits(selected.contains(item.id) ? .isSelected : [])
                    }
                }
            }
            .kardsListStyle()
            .navigationTitle("Composer un lot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
        }
    }
}
