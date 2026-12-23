import SwiftUI
import SwiftData

struct SalesHubView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Query(sort: \SaleRecord.date, order: .reverse) private var sales: [SaleRecord]
    @Query(sort: \Parcel.createdAt, order: .reverse) private var parcels: [Parcel]
    @Query private var stockItems: [StockItem]

    @State private var selectedSection: Int = 0
    @State private var showQuickSale = false
    @State private var showVintedBridge = false
    @State private var showEmailImport = false
    @State private var pastedEmailText = ""
    @State private var emailImportResult: String?

    private var sections: [(id: Int, title: String, icon: String, badge: Int?)] {
        [
            (0, "Recettes", "eurosign.circle.fill", sales.count),
            (1, "Colis", "shippingbox.fill", parcels.count),
            (2, "À préparer", "checklist", nil),
            (3, "Achats", "cart.fill", nil),
            (4, "Fournitures", "tray.full.fill", nil),
            (5, "Clients", "person.2.fill", nil)
        ]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: KardsMetrics.s3) {
                VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                    WorkspaceScopeBar()
                    monthHero
                    salesFunnel
                }
                .padding(.horizontal, KardsMetrics.s5)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: KardsMetrics.s2) {
                        ForEach(sections, id: \.id) { section in
                            KardsChip(section.badge.map { "\(section.title) \($0)" } ?? section.title,
                                      isSelected: selectedSection == section.id) {
                                KardsMotion.animate(KardsMotion.quick) { selectedSection = section.id }
                            }
                        }
                    }
                    .padding(.horizontal, KardsMetrics.s5)
                }

                Group {
                    switch selectedSection {
                    case 0: ReceiptsBookView()
                    case 1: ParcelsListView()
                    case 2: ReListingAndPickListView()
                    case 3: PurchasesListView()
                    case 4: SuppliesListView()
                    default: ClientsListView()
                    }
                }
                .transition(.opacity)
            }
            .background(KardsBackdrop(accent: KardsTokens.warning))
            .navigationTitle("Ventes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { showVintedBridge = true } label: { Image(systemName: "safari") }
                        .accessibilityLabel("Ouvrir Vinted")
                    Button { showEmailImport = true } label: { Image(systemName: "envelope.badge") }
                        .accessibilityLabel("Importer une vente depuis un e-mail")
                    Button { showQuickSale = true } label: { Image(systemName: "plus") }
                        .accessibilityLabel("Enregistrer une vente")
                }
            }
            .sheet(isPresented: $showQuickSale) { QuickSaleSheet(item: nil) }
            .sheet(isPresented: $showVintedBridge) { VintedBridgeView(item: nil) }
            .sheet(isPresented: $showEmailImport) { emailImportSheet }
        }
    }

    private var soldThisMonth: [SaleRecord] {
        let monthStart = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()
        return sales.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) && $0.date >= monthStart }
    }

    /// Dominant figure of the screen: revenue of the current month.
    private var monthHero: some View {
        let sold = soldThisMonth
        let revenue = sold.reduce(0) { $0 + $1.grossAmountEUR }
        let profit = sold.reduce(0) { $0 + $1.netProfitBeforeTaxEUR }
        return KardsHeroNumber(
            label: "Chiffre d'affaires du mois",
            value: revenue.formattedEUR(),
            caption: "\(sold.count) vente\(sold.count > 1 ? "s" : "")"
        ) {
            if !sold.isEmpty {
                KardsDelta(text: "\(profit.formattedSignedEUR()) de marge", direction: profit > 0 ? 1 : (profit < 0 ? -1 : 0))
            }
        }
    }

    /// To list → online → to ship, interactive 1-tap funnel for the active universe.
    private var salesFunnel: some View {
        let scoped = stockItems.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) && $0.quantity > 0 }
        let toList = scoped.filter { $0.activeListedPlatforms.isEmpty }.count
        let online = scoped.count - toList
        let toShip = parcels.filter { $0.status == .toPrepare }.count
        return HStack(spacing: KardsMetrics.s2) {
            funnelColumn("À lister", value: toList, icon: "tag.fill", tint: Color(kardsHex: 0x09B1BA)) {
                KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .vinted }
            }
            funnelColumn("En ligne", value: online, icon: "checkmark.seal.fill", tint: KardsTokens.gain) {
                KardsMotion.animate(KardsMotion.standard) { container.selectedTab = .vinted }
            }
            funnelColumn("À expédier", value: toShip, icon: "shippingbox.fill", tint: KardsTokens.warning, alert: toShip > 0) {
                KardsMotion.animate(KardsMotion.quick) { selectedSection = 1 }
            }
        }
    }

    private func funnelColumn(_ title: String, value: Int, icon: String, tint: Color, alert: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(alert ? KardsTokens.warning : tint)
                    .frame(width: 24, height: 24)
                    .background((alert ? KardsTokens.warning : tint).opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text("\(value)")
                    .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(alert ? KardsTokens.warning : KardsTokens.text)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(KardsTokens.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM, tint: alert ? KardsTokens.warning : nil)
        }
        .buttonStyle(KardsPressStyle())
        .accessibilityElement(children: .combine)
    }

    private var emailImportSheet: some View {
        NavigationStack {
            Form {
                Group {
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
                    Section { Text(emailImportResult).font(KardsFont.caption) }
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Importer un e-mail")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { showEmailImport = false } }
            }
        }
    }
}
