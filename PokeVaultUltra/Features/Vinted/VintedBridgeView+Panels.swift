import SwiftUI
import SwiftData

struct VintedWebRow: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let price: Double
}

extension VintedBridgeView {
    func panelView(_ current: Panel) -> some View {
        NavigationStack {
            List {
                switch current {
                case .stock: stockSelection.kardsFlat()
                case .series: seriesPanel.kardsFlat()
                case .settings: settings.kardsFlat()
                case .replies: replies.kardsFlat()
                case .offer: offerPanel.kardsFlat()
                case .compare: comparison.kardsFlat()
                case .sales: VintedWebSalesView(rows: rows, scope: scope, items: allItems.filter {
                    scope.holds($0) && $0.vintedStatus != .sold
                })
                }
            }
            .kardsListStyle()
            .navigationTitle(current.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { panel = nil } }
            }
        }
    }

    static func stockOptions(_ items: [StockItem], scope: WorkspaceScope, page: VintedWebPage,
                             unlistedWithPhotos: Bool, gallery: VaultPhotoGalleryStore, query: String) -> [StockItem] {
        let key = query.normalizedForSearch
        return items.filter { card in
            guard scope.holds(card) else { return false }
            if page == .create && unlistedWithPhotos && !card.isPhotographedForListing(in: gallery) { return false }
            return key.isEmpty || "\(card.name) \(card.setName) \(card.cardNumber ?? "") \(card.resolvedSKU)"
                .normalizedForSearch.contains(key)
        }
    }

    private var stockSelection: some View {
        let filtered = page == .create && unlistedWithPhotos
        let options = Self.stockOptions(allItems, scope: scope, page: page, unlistedWithPhotos: unlistedWithPhotos,
                                        gallery: gallery, query: query)
        return Group {
            Section {
                KardsSearchField(placeholder: "Nom, série, n° ou réf.", text: $query)
                    .accessibilityLabel("Rechercher par nom, série, numéro ou référence")
                if page == .create {
                    KardsToggleRow(title: "Mes photos", detail: "Cartes pas encore en vente", icon: "camera",
                                   isOn: $unlistedWithPhotos)
                        .accessibilityLabel("Cartes avec mes photos, pas encore en vente")
                        .accessibilityHint("Désactive ce filtre pour afficher tout le stock de cet espace.")
                }
            }
            if !pending.isEmpty {
                Button("Reprendre la série (\(pending.count))") { panel = nil; next() }
                    .frame(minHeight: KardsMetrics.touch)
            }
            Section("Stock · \(scope.shortLabel) · \(options.count) \(options.count == 1 ? "fiche" : "fiches")") {
                if options.isEmpty {
                    if filtered {
                        Text(query.isEmpty ? "Aucune carte hors vente avec tes photos dans cet espace." :
                                "Aucune carte avec tes photos hors vente ne correspond à ta recherche.")
                        Button("Tout afficher") { unlistedWithPhotos = false; query = "" }
                            .frame(minHeight: KardsMetrics.touch)
                    } else {
                        Text("Aucune fiche en stock pour cette recherche.")
                    }
                }
                ForEach(options) { current in
                    Button {
                        panel = nil
                        if selection?.id != current.id && (page == .create || page == .edit) && selection != nil {
                            confirmation = Confirmation(title: "Changer de fiche ?", details: "Un formulaire vierge sera ouvert. Les modifications non enregistrées sur Vinted seront perdues.", button: "Changer") {
                                choose(current)
                                browser.open(KardsResalePlatform.vinted.newListingURL)
                            }
                        } else { choose(current) }
                    } label: {
                        HStack {
                            KardsCardImage(urlString: current.imageURLString, localFilename: gallery.primaryPhoto(for: current),
                                           name: current.name, size: .thumb).frame(width: KardsMetrics.touch)
                            VStack(alignment: .leading) {
                                Text(current.name).font(.headline)
                                Text("\(current.setName) · \(current.cardNumber ?? current.resolvedSKU)").font(.caption)
                                Text(stockDetail(current, filtered: filtered)).font(.subheadline)
                            }
                        }.frame(minHeight: KardsMetrics.touch)
                    }
                }
            }
        }
    }

    private func stockDetail(_ card: StockItem, filtered: Bool) -> String {
        let detail: String
        if filtered {
            let count = gallery.photoFilenames(for: card).count
            detail = count == 1 ? "1 photo" : "\(count) photos"
        } else if card.vintedStatus == .sold {
            detail = "Vendu"
        } else {
            detail = card.isListedForSale ? "En vente" : "En stock"
        }
        return container.privacyManager.isBlurred ? detail : "\(card.effectiveVintedPriceEUR.formattedEUR()) · \(detail)"
    }

    private func choose(_ current: StockItem) {
        if selection?.id != current.id { inSeries = false; draftPending = nil }
        selection = current
        message = nil
        browser.update(context)
    }

    @ViewBuilder private var settings: some View {
        Section {
            Toggle("Brouillon automatique", isOn: $autoDraft)
        } footer: {
            Text("Pour une nouvelle annonce, « Remplir + brouillon » demande à Vinted de la garder en privé. Après confirmation, KARDS la classe « En ligne » et ouvre la fiche suivante. La publication publique reste manuelle.")
        }
        if let selection {
            let text = draft(for: selection)
            Section("Annonce · \(selection.name)") {
                if editedDraft == nil || selection.id != item?.id {
                    Toggle("Texte court pour les cartes", isOn: $useShortText)
                    Toggle("Marge de négociation (+10 % puis arrondi)", isOn: $markup)
                }
                copyButton("Titre", text.title)
                copyButton("Description", text.description)
                copyButton("Prix", text.price.formattedEUR())
                Text("Le remplissage groupé conserve les champs déjà remplis. Pour remplacer un seul champ, ouvre « Champs » dans le formulaire.")
                    .font(.footnote)
            }
        }
        profileSettings
    }

    private func copyButton(_ label: String, _ value: String) -> some View {
        Button {
            UIPasteboard.general.string = value
            panel = nil
            message = "\(label) : copie effectuée."
        } label: {
            Label("\(label) · \(value)", systemImage: "doc.on.doc").lineLimit(3).frame(minHeight: KardsMetrics.touch)
        }.accessibilityLabel("Copier : \(label)")
    }

    @ViewBuilder private var replies: some View {
        Section("Relis et adapte ton message") {
            TextField("Réponse", text: $reply, axis: .vertical).lineLimit(3...8)
            KardsButton("Insérer sans envoyer", icon: "text.insert", action: insertReply)
                .disabled(reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        Section("Mes modèles") {
            ForEach(VintedReplyLibrary.shared.replies) { template in
                Button(template.title) {
                    reply = VintedReplyLibrary.render(template, context: VintedReplyContext(
                        itemName: selection?.name ?? "cet article", priceEUR: selection?.effectiveVintedPriceEUR
                    ))
                }.frame(minHeight: KardsMetrics.touch)
            }
        }
    }

}

struct VintedWebSalesView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    let rows: [VintedWebRow]
    let scope: WorkspaceScope
    let items: [StockItem]
    @State private var recorded = Set<String>()
    @State private var picked = Set<String>()
    @State private var personal = false
    @State private var notice: String?
    @State private var ask = false

    var body: some View {
        Section {
            if rows.isEmpty {
                Text("Aucune commande avec référence et prix visibles. Ouvre tes ventes et réessaie.")
            } else {
                Text("Pour une vente à expédier, choisis « Stock et colis ». Pour l’historique, coche les ventes finalisées : l’import simple ne change pas le stock.")
                if scope == .all { Toggle("Collection personnelle", isOn: $personal) }
                ForEach(rows) { row in
                    if recorded.contains(row.id) {
                        Label("\(row.title) · N° \(row.id) déjà enregistrée", systemImage: "checkmark.circle")
                    } else {
                        Button {
                            if !picked.insert(row.id).inserted { picked.remove(row.id) }
                        } label: {
                            Label("\(row.title) · \(container.privacyManager.isBlurred ? "Montant masqué" : row.price.formattedEUR())\nN° \(row.id)",
                                  systemImage: picked.contains(row.id) ? "checkmark.circle.fill" : "circle")
                                .frame(minHeight: KardsMetrics.touch)
                        }.accessibilityValue(picked.contains(row.id) ? "Sélectionnée" : "Non sélectionnée")
                        NavigationLink {
                            VintedOrderLinkView(row: row, items: items, scope: scope) {
                                recorded.insert(row.id)
                                picked.remove(row.id)
                                notice = "Vente enregistrée · colis à préparer."
                            }
                        } label: {
                            Label("Stock et colis · N° \(row.id)", systemImage: "shippingbox")
                                .frame(minHeight: KardsMetrics.touch)
                        }
                    }
                }
                KardsButton("Importer sans colis (\(picked.count))") { ask = true }.disabled(picked.isEmpty)
                    .confirmationDialog("Confirmer les ventes vérifiées ?", isPresented: $ask, titleVisibility: .visible) {
                        Button("Enregistrer les ventes") { save() }
                        Button("Annuler", role: .cancel) {}
                    }
            }
            if let notice { Text(notice) }
        }.onAppear {
            do { recorded.formUnion(try modelContext.fetch(FetchDescriptor<SaleRecord>()).compactMap(\.vintedOrderRef)) }
            catch { notice = "Impossible de lire les ventes existantes." }
        }
    }

    private func save() {
        do {
            let count = try Self.store(rows.filter { picked.contains($0.id) },
                                       personal: scope == .perso || (scope == .all && personal), context: modelContext)
            notice = "Ventes ajoutées : \(count). Doublons ignorés : \(picked.count - count)."
            recorded.formUnion(picked)
            picked.removeAll()
        } catch { notice = "Échec de l’import. Aucune nouvelle vente enregistrée." }
    }

    @MainActor static func store(_ rows: [VintedWebRow], personal: Bool, context: ModelContext) throws -> Int {
        let batch = ModelContext(context.container)
        batch.autosaveEnabled = false
        let descriptor = FetchDescriptor<SaleRecord>()
        var seen = Set(try batch.fetch(descriptor).compactMap(\.vintedOrderRef))
        var count = 0
        for row in rows where row.price.isFinite && row.price > 0 && !row.id.isEmpty && row.id.allSatisfy(\.isNumber) {
            guard seen.insert(row.id).inserted else { continue }
            let sale = SaleRecord(receiptNumber: "VNT-\(row.id)", itemName: row.title, grossAmountEUR: row.price)
            sale.vintedOrderRef = row.id
            sale.isPersonal = personal
            batch.insert(sale)
            count += 1
        }
        try batch.save()
        return count
    }
}
