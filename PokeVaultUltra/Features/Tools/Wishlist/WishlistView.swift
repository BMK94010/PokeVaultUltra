import SwiftUI
import SwiftData

struct WishlistView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WishlistItem.priority) private var items: [WishlistItem]

    @State private var showAdd = false
    @State private var name = ""
    @State private var setName = ""
    @State private var targetPrice: Double = 50
    @State private var currentMarket: Double = 65

    var body: some View {
        List {
            Group {
            if items.isEmpty {
                EmptyStateView(
                    title: "Aucune envie",
                    message: "Choisis une carte et le prix que tu veux payer.",
                    systemImage: "star",
                    actionTitle: "Ajouter une envie"
                ) { showAdd = true }
            } else {
                ForEach(items) { w in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(w.name).font(KardsFont.cardTitle)
                            Text("\(w.setName) • Cible : \(w.targetPriceEUR.formattedEUR())")
                                .font(KardsFont.caption)
                                .foregroundStyle(KardsTokens.textSecondary)
                        }
                        Spacer()
                        if w.isTargetReached {
                            StatusBadge(text: "Prix atteint !", color: KardsTokens.gain)
                        } else {
                            Text(w.currentMarketPriceEUR.formattedEUR())
                                .font(KardsFont.caption)
                                .currencyStyle()
                        }
                    }
                }
                .onDelete { idx in
                    for i in idx { modelContext.delete(items[i]) }
                    KardsPersistence.save(modelContext)
                }
            }
        }
            .listRowBackground(KardsListRowBackground())
        }
        .kardsListStyle()
        .navigationTitle("Mes envies")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
                .accessibilityLabel("Ajouter")
            }
        }
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    Group {
                    TextField("Nom de la carte / scellé", text: $name)
                    TextField("Extension", text: $setName)
                    TextField("Prix cible (€)", value: $targetPrice, format: .number).keyboardType(.decimalPad)
                    TextField("Cote actuelle (€)", value: $currentMarket, format: .number).keyboardType(.decimalPad)
                }
                    .listRowBackground(KardsListRowBackground())
                }
                .kardsListStyle()
                .navigationTitle("Nouvel objectif")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annuler") { showAdd = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Ajouter") {
                            modelContext.insert(WishlistItem(name: name, setName: setName, targetPriceEUR: targetPrice, currentMarketPriceEUR: currentMarket))
                            KardsPersistence.save(modelContext)
                            name = ""; setName = ""
                            showAdd = false
                        }
                        .disabled(name.isEmpty)
                    }
                }
            }
        }
    }
}
