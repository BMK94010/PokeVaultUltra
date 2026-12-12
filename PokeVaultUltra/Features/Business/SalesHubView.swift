import SwiftUI
import SwiftData

struct SalesHubView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Query(sort: \SaleRecord.date, order: .reverse) private var sales: [SaleRecord]
    @Query(sort: \Parcel.createdAt, order: .reverse) private var parcels: [Parcel]

    @State private var selectedSection: Int = 0
    @State private var showQuickSale = false
    @State private var showVintedBridge = false
    @State private var showEmailImport = false
    @State private var pastedEmailText = ""
    @State private var emailImportResult: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                Picker("Module", selection: $selectedSection) {
                    Text("Recettes (\(sales.count))").tag(0)
                    Text("Colis (\(parcels.count))").tag(1)
                    Text("Achats").tag(2)
                    Text("Fournitures").tag(3)
                    Text("Clients").tag(4)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                switch selectedSection {
                case 0: ReceiptsBookView()
                case 1: ParcelsListView()
                case 2: PurchasesListView()
                case 3: SuppliesListView()
                default: ClientsListView()
                }
            }
            .background(PVTheme.bgPrimary)
            .navigationTitle("Ventes & Business")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { showVintedBridge = true } label: { Image(systemName: "safari") }
                    Button { showEmailImport = true } label: { Image(systemName: "envelope.badge") }
                    Button { showQuickSale = true } label: { Image(systemName: "plus.circle.fill") }
                }
            }
            .sheet(isPresented: $showQuickSale) { QuickSaleSheet(item: nil) }
            .sheet(isPresented: $showVintedBridge) { VintedBridgeView(item: nil) }
            .sheet(isPresented: $showEmailImport) { emailImportSheet }
        }
    }

    private var emailImportSheet: some View {
        NavigationStack {
            Form {
                Section("Coller un e-mail de vente Vinted / Cardmarket") {
                    TextEditor(text: $pastedEmailText).frame(minHeight: 160)
                    Button("Analyser et enregistrer la vente") {
                        if let parsed = EmailSaleParserService.parse(emailText: pastedEmailText) {
                            let year = Calendar.current.component(.year, from: Date())
                            let rec = String(format: "REC-%d-%04d", year, sales.count + 1)
                            modelContext.insert(SaleRecord(
                                receiptNumber: rec,
                                date: Date(),
                                itemName: parsed.itemName,
                                grossAmountEUR: parsed.amountEUR,
                                channel: parsed.channel,
                                buyerName: parsed.buyerName
                            ))
                            try? modelContext.save()
                            emailImportResult = "Importé : \(parsed.itemName) — \(parsed.amountEUR.formattedEUR()) (\(parsed.channel.label))"
                            pastedEmailText = ""
                            Haptics.notification(.success)
                        } else {
                            emailImportResult = "Aucun montant détecté dans le texte."
                            Haptics.notification(.error)
                        }
                    }
                    .disabled(pastedEmailText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if let emailImportResult {
                    Section { Text(emailImportResult).font(PVTypography.caption) }
                }
            }
            .navigationTitle("Mail → Vente")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { showEmailImport = false } }
            }
        }
    }
}
