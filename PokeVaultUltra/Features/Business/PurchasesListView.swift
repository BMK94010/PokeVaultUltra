import SwiftUI
import SwiftData

struct PurchasesListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Query(sort: \PurchaseRecord.date, order: .reverse) private var allPurchases: [PurchaseRecord]

    @State private var showAdd = false
    @State private var title = ""
    @State private var supplier = ""
    @State private var amount: Double = 0
    @State private var itemCount: Int = 1
    @State private var isPersonalPurchase = false

    private var purchases: [PurchaseRecord] {
        allPurchases.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) }
    }

    var body: some View {
        VStack {
            if purchases.isEmpty {
                EmptyStateView(
                    title: "Aucun achat",
                    message: "Note ici tes lots, brocantes et displays.",
                    systemImage: "cart"
                )
            } else {
                List {
                    Group {
                    ForEach(purchases) { p in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.title).font(KardsFont.cardTitle)
                                Text("\(p.date.formattedShortFR()) • \(p.supplier.isEmpty ? "Fournisseur" : p.supplier) • \(p.itemCount) art.")
                                    .font(KardsFont.caption)
                                    .foregroundStyle(KardsTokens.textSecondary)
                            }
                            Spacer()
                            Text(p.totalAmountEUR.formattedEUR())
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .font(.subheadline.bold())
                                .currencyStyle()
                        }
                    }
                    .onDelete { idx in
                        for i in idx { modelContext.delete(purchases[i]) }
                        KardsPersistence.save(modelContext)
                    }
                }
                    .listRowBackground(KardsListRowBackground())
                }
                .kardsListStyle()
                .listStyle(.plain)
            }

            Button { showAdd = true } label: {
                Label("Enregistrer un achat", systemImage: "plus").frame(maxWidth: .infinity)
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
                    Picker("Espace", selection: $isPersonalPurchase) {
                        Text("Pro · Revente").tag(false)
                        Text("Perso · Collection").tag(true)
                    }
                    .pickerStyle(.segmented)
                    TextField("Libellé (ex: Lot brocante 30 cartes)", text: $title)
                    TextField("Fournisseur / Vendeur", text: $supplier)
                    TextField("Montant total (€)", value: $amount, format: .number).keyboardType(.decimalPad)
                    Stepper("Nombre d'articles : \(itemCount)", value: $itemCount, in: 1...500)
                }
                    .listRowBackground(KardsListRowBackground())
                }
                .kardsListStyle()
                .onAppear {
                    isPersonalPurchase = (container.activeWorkspace == .perso)
                }
                .navigationTitle("Nouvel achat")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annuler") { showAdd = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Ajouter") {
                            let record = PurchaseRecord(title: title, supplier: supplier, totalAmountEUR: amount, itemCount: itemCount)
                            record.isPersonal = isPersonalPurchase
                            modelContext.insert(record)
                            KardsPersistence.save(modelContext)
                            title = ""; supplier = ""; amount = 0; itemCount = 1
                            showAdd = false
                        }
                        .disabled(title.isEmpty)
                    }
                }
            }
        }
    }
}
