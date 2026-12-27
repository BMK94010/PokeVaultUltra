import SwiftUI
import SwiftData

struct SuppliesListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var supplies: [SupplyItem]

    @State private var showAdd = false
    @State private var name = ""
    @State private var category: SupplyCategory = .sleeves
    @State private var quantity = 100
    @State private var threshold = 20
    @State private var unitCost = 0.05

    var body: some View {
        VStack {
            if supplies.isEmpty {
                EmptyStateView(
                    title: "Aucune fourniture",
                    message: "Suis tes sleeves, toploaders et enveloppes, avec une alerte quand il en reste peu.",
                    systemImage: "tray.2"
                )
            } else {
                List {
                    Group {
                    ForEach(supplies) { sup in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(sup.name).font(KardsFont.cardTitle)
                                Text("\(sup.category.label) • Coût \(sup.unitCostEUR.formattedEUR())/u")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .font(KardsFont.caption)
                                    .foregroundStyle(KardsTokens.textSecondary)
                            }
                            Spacer()
                            if sup.isLowStock {
                                StatusBadge(text: "Bas", color: KardsTokens.loss)
                            }
                            HStack(spacing: 8) {
                                Button {
                                    sup.quantity = max(0, sup.quantity - 1)
                                    KardsPersistence.save(modelContext)
                                } label: { Image(systemName: "minus.circle") }
                                .accessibilityLabel("Diminuer")
                                Text("\(sup.quantity)").monospacedDigit().font(.subheadline.bold())
                                Button {
                                    sup.quantity += 10
                                    KardsPersistence.save(modelContext)
                                } label: { Image(systemName: "plus.circle") }
                                .accessibilityLabel("Augmenter")
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .onDelete { idx in
                        for i in idx { modelContext.delete(supplies[i]) }
                        KardsPersistence.save(modelContext)
                    }
                }
                    .listRowBackground(KardsListRowBackground())
                }
                .kardsListStyle()
                .listStyle(.plain)
            }

            Button { showAdd = true } label: {
                Label("Ajouter une fourniture", systemImage: "plus").frame(maxWidth: .infinity)
            }
            .buttonStyle(KardsProminentStyle())
            .tint(KardsTokens.accent())
            .padding(.horizontal, KardsMetrics.s5)
            .padding(.bottom, KardsMetrics.dockClearance)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    Group {
                    TextField("Nom (ex: Toploaders Ultra Pro)", text: $name)
                    Picker("Catégorie", selection: $category) {
                        ForEach(SupplyCategory.allCases) { c in Text(c.label).tag(c) }
                    }
                    Stepper("Stock initial : \(quantity)", value: $quantity, in: 0...10000, step: 10)
                    Stepper("Seuil alerte : \(threshold)", value: $threshold, in: 1...500, step: 5)
                    TextField("Coût unitaire (€)", value: $unitCost, format: .number).keyboardType(.decimalPad)
                }
                    .listRowBackground(KardsListRowBackground())
                }
                .kardsListStyle()
                .navigationTitle("Nouvelle fourniture")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annuler") { showAdd = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Ajouter") {
                            modelContext.insert(SupplyItem(name: name, category: category, quantity: quantity, lowStockThreshold: threshold, unitCostEUR: unitCost))
                            KardsPersistence.save(modelContext)
                            name = ""
                            showAdd = false
                        }
                        .disabled(name.isEmpty)
                    }
                }
            }
        }
    }
}
