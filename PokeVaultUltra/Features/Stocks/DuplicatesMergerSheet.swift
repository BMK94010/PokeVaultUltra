import SwiftUI
import SwiftData

struct DuplicatesMergerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let groups: [[StockItem]]
    let onMerge: ([StockItem]) -> Void

    var body: some View {
        NavigationStack {
            Group {
                if groups.isEmpty {
                    EmptyStateView(
                        title: "Aucun doublon détecté",
                        message: "Votre inventaire est propre : aucun article identique en double.",
                        systemImage: "checkmark.seal.fill"
                    )
                } else {
                    List {
                        Group {
                        ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                            if let first = group.first {
                                let totalQty = group.reduce(0) { $0 + $1.quantity }
                                let weightedCost = group.reduce(0.0) { $0 + Double($1.quantity) * $1.purchasePriceUnit }
                                let newPRU = totalQty > 0 ? weightedCost / Double(totalQty) : 0

                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(first.name).font(KardsFont.cardTitle)
                                            Text("\(first.setName) • \(first.condition.code) • \(first.language.shortCode)")
                                                .font(KardsFont.caption)
                                                .foregroundStyle(KardsTokens.textSecondary)
                                        }
                                        Spacer()
                                        StatusBadge(text: "\(group.count) fiches → ×\(totalQty)", color: KardsTokens.warning)
                                    }

                                    HStack {
                                        Text("PRU pondéré après fusion : \(newPRU.formattedEUR())")
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.75)
                                            .font(KardsFont.caption)
                                            .foregroundStyle(KardsTokens.accent())
                                            .currencyStyle()
                                        Spacer()
                                        Button("Fusionner") {
                                            onMerge(group)
                                        }
                                        .buttonStyle(KardsProminentStyle())
                                        .tint(KardsTokens.accent())
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                        .listRowBackground(KardsListRowBackground())
                    }
                    .kardsListStyle()
                }
            }
            .navigationTitle("Doublons (\(groups.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}
