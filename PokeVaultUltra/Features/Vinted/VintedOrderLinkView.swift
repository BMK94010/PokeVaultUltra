import SwiftUI
import SwiftData

struct VintedOrderLinkView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppContainer.self) private var container
    let row: VintedWebRow
    let items: [StockItem]
    let scope: WorkspaceScope
    let completed: () -> Void
    @State private var search = ""
    @State private var selected: StockItem?
    @State private var price = ""
    @State private var carrier = ""
    @State private var buyer = ""
    @State private var ask = false
    @State private var notice: String?

    var body: some View {
        Form {
            Section("Vente à expédier · N° \(row.id)") {
                Text(row.title).kardsText(.bodyStrong)
                TextField("Montant reçu (€)", text: $price).keyboardType(.decimalPad)
                TextField("Transporteur", text: $carrier)
                TextField("Pseudo acheteur (facultatif)", text: $buyer).textInputAutocapitalization(.never)
                Text("Vérifie le prix hors frais acheteur. Une unité sera retirée du stock et un colis créé pour cette vente.").kardsText(.caption)
            }
            if let selected {
                Section("Fiche choisie · \(scope.shortLabel)") {
                    Text("\(selected.name) · \(selected.resolvedSKU)")
                    KardsButton("Enregistrer la vente et le colis", icon: "shippingbox") { ask = true }
                        .disabled(VintedDraftStep.amount(price) == nil || carrier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .confirmationDialog("Confirmer la vente de \(selected.name) à \(price) € ?", isPresented: $ask, titleVisibility: .visible) {
                            Button("Confirmer la vente et retirer une unité") { save(selected) }
                            Button("Annuler", role: .cancel) {}
                        }
                    Button("Changer de fiche") { self.selected = nil }.frame(minHeight: KardsMetrics.touch)
                }
            } else {
                Section("Choisis une unité · \(scope.shortLabel)") {
                    KardsSearchField(placeholder: "Nom, numéro ou référence", text: $search)
                    let key = search.normalizedForSearch
                    let choices = items.filter {
                        key.isEmpty || "\($0.name) \($0.setName) \($0.cardNumber ?? "") \($0.resolvedSKU)".normalizedForSearch.contains(key)
                    }
                    let suggested = row.suggestion(in: choices)
                    if let suggested { pick(suggested, prefix: "Suggestion : ") }
                    if choices.isEmpty { Text("Aucune fiche disponible.") }
                    ForEach(choices.filter { $0.id != suggested?.id }) { item in pick(item, prefix: "") }
                }
            }
            if let notice { Text(notice) }
        }
        .kardsListStyle()
        .navigationTitle("Stock et colis")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if price.isEmpty { price = String(format: "%.2f", row.price).replacingOccurrences(of: ".", with: ",") }
        }
    }

    private func pick(_ item: StockItem, prefix: String) -> some View {
        Button("\(prefix)\(item.name) · \(item.resolvedSKU) · ×\(item.quantity)") {
            selected = item
        }.frame(minHeight: KardsMetrics.touch)
    }

    private func save(_ card: StockItem) {
        guard let amount = VintedDraftStep.amount(price), container.activeWorkspace == scope else {
            notice = "Vérifie l’espace actif et le montant."
            return
        }
        do {
            _ = try Self.record(row, card: card, price: amount, carrier: carrier, buyer: buyer, scope: scope, context: context)
            completed()
            dismiss()
        } catch { notice = error.localizedDescription }
    }

    @MainActor static func record(_ row: VintedWebRow, card: StockItem, price: Double, carrier: String,
                                  buyer: String, scope: WorkspaceScope, context: ModelContext) throws -> VintedSaleUndoSnapshot {
        guard scope.holds(card), card.vintedStatus != .sold, card.modelContext === context,
              price.isFinite, price > 0, row.listing != nil, !carrier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { throw VintedSaleError.insufficientStock }
        let sales = try context.fetch(FetchDescriptor<SaleRecord>())
        let contacts = buyer.isEmpty ? [] : try context.fetch(FetchDescriptor<ClientContact>())
        if context.hasChanges { try context.save() }
        do {
            return try VintedSaleRecorder.record(item: card, priceEUR: price, buyerHandle: buyer,
                orderRef: row.id, carrier: carrier, existingSales: sales, existingClients: contacts, context: context)
        } catch {
            context.rollback()
            throw error
        }
    }
}
