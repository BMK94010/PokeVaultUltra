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
            (2, "Prépa & Relance", "checklist", nil),
            (3, "Achats", "cart.fill", nil),
            (4, "Fournitures", "tray.full.fill", nil),
            (5, "Clients", "person.2.fill", nil)
        ]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                WorkspaceScopeBar()
                    .padding(.horizontal, 16)

                salesFunnel
                    .padding(.horizontal, 16)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(sections, id: \.id) { sec in
                            let isSelected = selectedSection == sec.id
                            Button {
                                withAnimation(PVTheme.snappySpring) {
                                    selectedSection = sec.id
                                }
                                Haptics.selection()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: sec.icon)
                                        .kardsFont(12, weight: .semibold)
                                    Text(sec.title)
                                        .font(.caption.weight(.semibold))
                                    if let badge = sec.badge {
                                        Text("\(badge)")
                                            .kardsFont(10, weight: .bold, design: .rounded)
                                            .monospacedDigit()
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(isSelected ? Color.white.opacity(0.22) : PVTheme.bgElevated)
                                            .clipShape(Capsule())
                                    }
                                }
                                .padding(.horizontal, 13)
                                .padding(.vertical, 8)
                                .foregroundStyle(isSelected ? KardsTokens.onAccent : PVTheme.textPrimary)
                                .background(isSelected ? PVTheme.accentPrimary : PVTheme.bgSurface)
                                .clipShape(Capsule())
                                .overlay(Capsule().strokeBorder(PVTheme.borderSubtle, lineWidth: isSelected ? 0 : 1))
                            }
                            .buttonStyle(PVScaleButtonStyle(scale: 0.96))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 2)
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
            .background(PVProAmbientBackdrop(accent: PVTheme.accentGold))
            .navigationTitle("Ventes & Business")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { showVintedBridge = true } label: { Image(systemName: "safari") }
                        .accessibilityLabel("Ouvrir Vinted")
                    Button { showEmailImport = true } label: { Image(systemName: "envelope.badge") }
                        .accessibilityLabel("Importer une vente depuis un e-mail")
                    Button { showQuickSale = true } label: { Image(systemName: "plus.circle.fill") }
                        .accessibilityLabel("Enregistrer une vente")
                }
            }
            .sheet(isPresented: $showQuickSale) { QuickSaleSheet(item: nil) }
            .sheet(isPresented: $showVintedBridge) { VintedBridgeView(item: nil) }
            .sheet(isPresented: $showEmailImport) { emailImportSheet }
        }
    }

    /// To list → online → sold this month, for the active workspace.
    private var salesFunnel: some View {
        let theme = container.surfaceTheme
        let scoped = stockItems.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) && $0.quantity > 0 }
        let toList = scoped.filter { $0.activeListedPlatforms.isEmpty }.count
        let online = scoped.count - toList
        let monthStart = Calendar.current.dateInterval(of: .month, for: Date())?.start ?? Date()
        let soldThisMonth = sales.filter {
            container.activeWorkspace.matches(isPersonal: $0.isPersonal) && $0.date >= monthStart
        }
        let soldTotal = soldThisMonth.reduce(0) { $0 + $1.grossAmountEUR }
        return HStack(spacing: 8) {
            funnelColumn("À lister", value: "\(toList)", detail: "articles", theme: theme)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(theme.textSecondary)
            funnelColumn("En ligne", value: "\(online)", detail: "articles", theme: theme)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(theme.textSecondary)
            funnelColumn("Vendu ce mois", value: "\(soldThisMonth.count)", detail: soldTotal.formattedEUR(), theme: theme)
        }
    }

    private func funnelColumn(_ title: String, value: String, detail: String, theme: KardsSurfaceTheme) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2.weight(.semibold)).foregroundStyle(theme.textSecondary).lineLimit(1)
            Text(value).font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(theme.textPrimary)
            Text(detail).font(.caption2).monospacedDigit().foregroundStyle(theme.textSecondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kardsCard(theme: theme, radius: 14, padding: 10)
        .accessibilityElement(children: .combine)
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
