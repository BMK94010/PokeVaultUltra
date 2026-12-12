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
            if items.isEmpty {
                EmptyStateView(
                    title: "Wishlist vide",
                    message: "Ajoutez vos cartes recherchées avec un prix cible d'alerte.",
                    systemImage: "star",
                    actionTitle: "Ajouter à la Wishlist"
                ) { showAdd = true }
            } else {
                ForEach(items) { w in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(w.name).font(PVTypography.cardTitle)
                            Text("\(w.setName) • Cible : \(w.targetPriceEUR.formattedEUR())")
                                .font(PVTypography.caption)
                                .foregroundStyle(PVTheme.textSecondary)
                        }
                        Spacer()
                        if w.isTargetReached {
                            StatusBadge(text: "Prix atteint !", color: PVTheme.positive)
                        } else {
                            Text(w.currentMarketPriceEUR.formattedEUR())
                                .font(PVTypography.caption)
                                .currencyStyle()
                        }
                    }
                }
                .onDelete { idx in
                    for i in idx { modelContext.delete(items[i]) }
                    try? modelContext.save()
                }
            }
        }
        .navigationTitle("Wishlist")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    TextField("Nom de la carte / scellé", text: $name)
                    TextField("Extension", text: $setName)
                    TextField("Prix cible (€)", value: $targetPrice, format: .number).keyboardType(.decimalPad)
                    TextField("Cote actuelle (€)", value: $currentMarket, format: .number).keyboardType(.decimalPad)
                }
                .navigationTitle("Nouvel objectif Wishlist")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annuler") { showAdd = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Ajouter") {
                            modelContext.insert(WishlistItem(name: name, setName: setName, targetPriceEUR: targetPrice, currentMarketPriceEUR: currentMarket))
                            try? modelContext.save()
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
