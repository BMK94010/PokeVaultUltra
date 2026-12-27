import SwiftUI
import SwiftData
import UniformTypeIdentifiers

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
    @State private var showSalesCSVImporter = false
    @State private var gmailInterval = GmailSalesSyncService.shared.intervalHours
    private let gmailSync = GmailSalesSyncService.shared
    /// Ordres already shows the month figures above: the embedded hub drops its own overview so the lists keep room to scroll.
    private let showsOverview: Bool

    /// Set by Vendre, which owns the tabs: the hub then shows that single list, without its own chips.
    private let fixedSection: Int?

    init(showsOverview: Bool = true, section: Int? = nil) {
        self.showsOverview = showsOverview
        self.fixedSection = section
        _selectedSection = State(initialValue: section ?? 0)
    }

    private var sections: [(id: Int, title: String, icon: String, badge: Int?)] {
        [
            (0, "Ventes", "eurosign.circle.fill", sales.count),
            (1, "Colis", "shippingbox.fill", parcels.count),
            (3, "Achats", "cart.fill", nil),
            (4, "Fournitures", "tray.full.fill", nil),
            (5, "Clients", "person.2.fill", nil)
        ]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: KardsMetrics.s3) {
                if showsOverview {
                    VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                        WorkspaceScopeBar()
                        monthHero
                        salesFunnel
                        gmailCard
                    }
                    .padding(.horizontal, KardsMetrics.s5)
                }

                if fixedSection == 0 {
                    addSaleButton.padding(.horizontal, KardsMetrics.s5)
                }
                if fixedSection == nil {
                HStack(spacing: 0) {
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
                    if !showsOverview { addMenu.padding(.trailing, KardsMetrics.s5) }
                }
                }

                Group {
                    switch selectedSection {
                    case 0: ReceiptsBookView()
                    case 1: ParcelsListView()
                    case 3: PurchasesListView()
                    case 4: SuppliesListView()
                    default: ClientsListView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .transition(.opacity)
            }
            .background(KardsBackdrop(accent: KardsTokens.warning))
            .navigationTitle("Ventes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(showsOverview ? .visible : .hidden, for: .navigationBar)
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
            .onChange(of: fixedSection) { _, new in if let new { selectedSection = new } }
            .task { await gmailSync.runCycle(context: modelContext) }
        }
    }

    /// The single way to record a sale: by hand, from Vinted, or from Gmail or a file.
    private var addSaleButton: some View {
        Menu {
            Button { showQuickSale = true } label: { Label("Vente rapide", systemImage: "bolt.fill") }
            Button { showVintedBridge = true } label: { Label("Depuis Vinted", systemImage: "safari") }
            Button { showEmailImport = true } label: { Label("Depuis Gmail ou un fichier", systemImage: "envelope.badge") }
        } label: {
            Label("Ajouter une vente", systemImage: "plus")
                .kardsText(.callout)
                .fontWeight(.semibold)
                .foregroundStyle(KardsTokens.onAccentColor(for: container.activeWorkspace))
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(KardsTokens.accent(container.activeWorkspace), in: Capsule())
        }
        .accessibilityLabel("Ajouter une vente")
        .accessibilityHint("Vente rapide, depuis Vinted, ou depuis Gmail ou un fichier")
    }

    /// Embedded in Ordres there is no navigation bar: the three entry points live in one menu next to the chips.
    private var addMenu: some View {
        Menu {
            Button { showQuickSale = true } label: { Label("Enregistrer une vente", systemImage: "plus") }
            Button { showEmailImport = true } label: { Label("Importer depuis un e-mail", systemImage: "envelope.badge") }
            Button { showVintedBridge = true } label: { Label("Ouvrir Vinted", systemImage: "safari") }
        } label: {
            Image(systemName: "plus")
                .font(.body.weight(.semibold))
                .foregroundStyle(KardsTokens.onAccentColor(for: container.activeWorkspace))
                .frame(width: 44, height: 44)
                .background(KardsTokens.accent(container.activeWorkspace), in: Circle())
        }
        .accessibilityLabel("Ajouter une vente")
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

    /// Gmail ↔ Devin import status, one tap to read the Vinted mails now.
    private var gmailCard: some View {
        let detail: String = {
            if let status = gmailSync.status { return status }
            let cadence = gmailInterval == 0 ? "Lecture auto désactivée" : "Auto toutes les \(gmailInterval) h"
            guard let last = gmailSync.lastSync else { return cadence }
            return "\(cadence) · dernier import \(last.kardsRelative)"
        }()
        return HStack(spacing: KardsMetrics.s3) {
            Image(systemName: "envelope.open.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(KardsTokens.vinted)
                .frame(width: 36, height: 36)
                .background(KardsTokens.vinted.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Import Gmail via Devin")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(KardsTokens.text)
                Text(detail)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(KardsTokens.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: KardsMetrics.s2)
            Button {
                Haptics.impact(.light)
                Task { await gmailSync.syncNow(context: modelContext) }
            } label: {
                if gmailSync.isSyncing {
                    ProgressView().tint(KardsTokens.vinted)
                } else {
                    Text("Importer").font(.subheadline.weight(.semibold))
                }
            }
            .frame(minWidth: 88, minHeight: 44)
            .background(KardsTokens.vinted.opacity(0.14), in: Capsule())
            .foregroundStyle(KardsTokens.vinted)
            .disabled(gmailSync.isSyncing)
            .accessibilityLabel("Importer mes ventes Vinted depuis Gmail maintenant")
        }
        .kardsCard(padding: KardsMetrics.s3)
        .contentShape(Rectangle())
        .onTapGesture { showEmailImport = true }
        .accessibilityAction(named: "Réglages d'import") { showEmailImport = true }
    }

    /// To list → online → to ship, interactive 1-tap funnel for the active universe.
    private var salesFunnel: some View {
        let scoped = stockItems.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) && $0.quantity > 0 }
        let toList = scoped.filter { $0.activeListedPlatforms.isEmpty }.count
        let online = scoped.count - toList
        let toShip = parcels.filter { $0.status == .toPrepare }.count
        return HStack(spacing: KardsMetrics.s2) {
            funnelColumn("À lister", value: toList, icon: "tag.fill", tint: KardsTokens.vinted) {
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
                    .kardsText(.caption).fontWeight(.bold)
                    .foregroundStyle(alert ? KardsTokens.warning : tint)
                    .frame(width: 24, height: 24)
                    .background((alert ? KardsTokens.warning : tint).opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text("\(value)")
                    .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(alert ? KardsTokens.warning : KardsTokens.text)
                Text(title)
                    .kardsText(.caption).fontWeight(.medium)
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
                            KardsPersistence.save(modelContext)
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
                Section {
                    Button {
                        Task { await gmailSync.syncNow(context: modelContext) }
                    } label: {
                        Label(gmailSync.isSyncing ? "Devin lit tes e-mails…" : "Importer mes ventes Gmail maintenant", systemImage: "envelope.open")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .disabled(gmailSync.isSyncing)
                    .accessibilityLabel("Importer mes ventes Vinted depuis Gmail avec Devin")
                    Picker("Lecture automatique", selection: $gmailInterval) {
                        ForEach(GmailSalesSyncService.intervalChoices, id: \.self) { hours in
                            Text(hours == 0 ? "Désactivée" : "Toutes les \(hours) h").tag(hours)
                        }
                    }
                    .frame(minHeight: 44)
                    .onChange(of: gmailInterval) { _, value in gmailSync.intervalHours = value }
                    if let status = gmailSync.status {
                        Text(status).font(KardsFont.caption)
                    } else if let last = gmailSync.lastSync {
                        Text("Dernier import : \(last.formatted(date: .abbreviated, time: .shortened))").font(KardsFont.caption)
                    }
                } header: {
                    Text("Gmail via Devin")
                } footer: {
                    Text("Ta session Devin lit tes e-mails Vinted reçus depuis la première synchro (jamais les anciens) : KARDS ajoute les nouvelles ventes et range les bons de livraison PDF dans le dossier Vinted du jour, même app fermée quand iOS le permet. Les ventes hors Pokémon sont classées en perso. Chaque lecture consomme un peu de crédits Devin.")
                }
                Section {
                    Button {
                        showSalesCSVImporter = true
                    } label: {
                        Label("Importer un fichier de ventes (CSV)", systemImage: "doc.text")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .accessibilityLabel("Importer un fichier CSV de ventes")
                } header: {
                    Text("Plusieurs ventes d'un coup")
                } footer: {
                    Text("Colonnes : date;article;montant;acheteur;commande;plateforme. Devin peut créer ce fichier à partir de tes e-mails Vinted. Une vente déjà présente n'est pas importée deux fois.")
                }
                if let emailImportResult {
                    Section { Text(emailImportResult).font(KardsFont.caption) }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .fileImporter(isPresented: $showSalesCSVImporter, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
                importSalesCSV(result)
            }
            .navigationTitle("Importer un e-mail")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { showEmailImport = false } }
            }
        }
    }

    private func importSalesCSV(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let rows = SalesCSVService.parse(try String(contentsOf: url, encoding: .utf8))
            let outcome = SalesCSVService.importRows(rows, existing: sales, context: modelContext)
            emailImportResult = "\(outcome.added) vente\(outcome.added > 1 ? "s" : "") importée\(outcome.added > 1 ? "s" : "") · \(outcome.skipped) déjà présente\(outcome.skipped > 1 ? "s" : "")"
            Haptics.notification(outcome.added > 0 ? .success : .warning)
        } catch {
            emailImportResult = "Import impossible : \(error.localizedDescription)"
            Haptics.notification(.error)
        }
    }
}
