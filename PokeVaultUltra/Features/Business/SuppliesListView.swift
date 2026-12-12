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
                    title: "Aucune fourniture suivie",
                    message: "Suivez vos sleeves, toploaders et enveloppes bulles avec alerte seuil bas.",
                    systemImage: "tray.2",
                    actionTitle: "Ajouter une fourniture"
                ) { showAdd = true }
            } else {
                List {
                    ForEach(supplies) { sup in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(sup.name).font(PVTypography.cardTitle)
                                Text("\(sup.category.label) • Coût \(sup.unitCostEUR.formattedEUR())/u")
                                    .font(PVTypography.caption)
                                    .foregroundStyle(PVTheme.textSecondary)
                            }
                            Spacer()
                            if sup.isLowStock {
                                StatusBadge(text: "Bas", color: PVTheme.negative)
                            }
                            HStack(spacing: 8) {
                                Button {
                                    sup.quantity = max(0, sup.quantity - 1)
                                    try? modelContext.save()
                                } label: { Image(systemName: "minus.circle") }
                                Text("\(sup.quantity)").monospacedDigit().font(.subheadline.bold())
                                Button {
                                    sup.quantity += 10
                                    try? modelContext.save()
                                } label: { Image(systemName: "plus.circle") }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .onDelete { idx in
                        for i in idx { modelContext.delete(supplies[i]) }
                        try? modelContext.save()
                    }
                }
                .listStyle(.plain)
            }

            Button { showAdd = true } label: {
                Label("Ajouter une fourniture", systemImage: "plus").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(PVTheme.accentPrimary)
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    TextField("Nom (ex: Toploaders Ultra Pro)", text: $name)
                    Picker("Catégorie", selection: $category) {
                        ForEach(SupplyCategory.allCases) { c in Text(c.label).tag(c) }
                    }
                    Stepper("Stock initial : \(quantity)", value: $quantity, in: 0...10000, step: 10)
                    Stepper("Seuil alerte : \(threshold)", value: $threshold, in: 1...500, step: 5)
                    TextField("Coût unitaire (€)", value: $unitCost, format: .number).keyboardType(.decimalPad)
                }
                .navigationTitle("Nouvelle fourniture")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annuler") { showAdd = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Ajouter") {
                            modelContext.insert(SupplyItem(name: name, category: category, quantity: quantity, lowStockThreshold: threshold, unitCostEUR: unitCost))
                            try? modelContext.save()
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
