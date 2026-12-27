import SwiftUI
import SwiftData

struct BinderListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Binder.createdAt, order: .reverse) private var binders: [Binder]

    @State private var showAdd = false
    @State private var name = ""
    @State private var setId = ""
    @State private var setName = ""
    @State private var totalCards = 165
    @State private var isMasterSet = true

    var body: some View {
        List {
            Group {
            if binders.isEmpty {
                EmptyStateView(
                    title: "Aucun classeur / Master Set",
                    message: "Créez un classeur lié à une extension TCGdex pour suivre vos cartes manquantes.",
                    systemImage: "books.vertical",
                    actionTitle: "Créer un classeur"
                ) { showAdd = true }
            } else {
                ForEach(binders) { binder in
                    NavigationLink {
                        BinderDetailView(binder: binder)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(binder.name).font(KardsFont.cardTitle)
                                Spacer()
                                if binder.isMasterSet {
                                    StatusBadge(text: "Master Set", color: KardsTokens.accent())
                                }
                            }
                            if binder.totalCardsInSet > 0 {
                                ProgressView(value: binder.completionRatio)
                                    .tint(KardsTokens.gain)
                                Text("\(binder.ownedUniqueCount) / \(binder.totalCardsInSet) cartes (\(Int(binder.completionRatio * 100)) %)")
                                    .font(KardsFont.micro)
                                    .foregroundStyle(KardsTokens.textSecondary)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .onDelete { idx in
                    for i in idx { modelContext.delete(binders[i]) }
                    KardsPersistence.save(modelContext)
                }
            }
        }
            .listRowBackground(KardsListRowBackground())
        }
        .kardsListStyle()
        .navigationTitle("Classeurs")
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
                    TextField("Nom (ex: Master Set 151)", text: $name)
                    TextField("ID Set TCGdex (ex: sv03.5)", text: $setId)
                    TextField("Nom extension", text: $setName)
                    Stepper("Total cartes du set : \(totalCards)", value: $totalCards, in: 1...500)
                    Toggle("Objectif Master Set", isOn: $isMasterSet)
                }
                    .listRowBackground(KardsListRowBackground())
                }
                .kardsListStyle()
                .navigationTitle("Nouveau classeur")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annuler") { showAdd = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Créer") {
                            modelContext.insert(Binder(
                                name: name,
                                setId: setId.isEmpty ? nil : setId,
                                setName: setName.isEmpty ? nil : setName,
                                totalCardsInSet: totalCards,
                                isMasterSet: isMasterSet
                            ))
                            KardsPersistence.save(modelContext)
                            name = ""; setId = ""; setName = ""
                            showAdd = false
                        }
                        .disabled(name.isEmpty)
                    }
                }
            }
        }
    }
}
