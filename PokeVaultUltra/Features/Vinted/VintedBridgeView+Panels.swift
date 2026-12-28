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
                case .stock: stockPicker
                case .settings: settings
                case .replies: replies
                case .compare: comparison
                case .sales: VintedWebSalesView(rows: rows, scope: scope)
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

    private var stockPicker: some View {
        let key = query.normalizedForSearch
        let options = allItems.filter {
            scope.holds($0) && (key.isEmpty || "\($0.name) \($0.setName) \($0.cardNumber ?? "") \($0.resolvedSKU)".normalizedForSearch.contains(key))
        }
        return Group {
            KardsSearchField(placeholder: "Nom, série, numéro ou référence", text: $query)
            if !pending.isEmpty {
                Button("Reprendre la série (\(pending.count))") { panel = nil; next() }
                    .frame(minHeight: KardsMetrics.touch)
            }
            Section("Stock · \(scope.shortLabel)") {
                if options.isEmpty { Text("Aucune fiche en stock pour cette recherche.") }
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
                                Text("\(current.effectiveVintedPriceEUR.formattedEUR()) · \(current.isListedOnVinted ? "En ligne" : "En stock")")
                                    .font(.subheadline)
                            }
                        }.frame(minHeight: KardsMetrics.touch)
                    }
                }
            }
        }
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
                Text("Le remplissage groupé conserve les champs déjà remplis. Pour remplacer un seul champ, utilise son bouton K.")
                    .font(.footnote)
            }
        }
        Section {
            TextField("Catégorie", text: $category)
            TextField("Marque", text: $brand)
            TextField("Format du colis", text: $packageSize)
        } header: { Text("Valeurs communes") } footer: {
            Text("Reprends les libellés exacts de Vinted. KARDS remplit les listes compatibles et te signale les choix à faire à la main. Laisse vide pour ignorer.")
        }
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

    @ViewBuilder private var comparison: some View {
        if rows.isEmpty { Text("Aucun prix reconnu. Affiche les articles et réessaie.") }
        if let selection { Text("Ta fiche : \(selection.name) · \(selection.effectiveVintedPriceEUR.formattedEUR())") }
        Section("Annonces visibles · prix demandés, pas vendus") {
            ForEach(rows) { row in
                Button {
                    panel = nil
                    browser.open("https://www.vinted.fr/items/\(row.id)")
                } label: {
                    VStack(alignment: .leading) {
                        Text(row.title)
                        Text(row.price.formattedEUR()).font(.headline)
                        if let selection {
                            Text("Écart : \((row.price - selection.effectiveVintedPriceEUR).formattedSignedEUR())").font(.caption)
                        }
                    }.frame(minHeight: KardsMetrics.touch)
                }
            }
        }
    }
}

struct VintedWebSalesView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let rows: [VintedWebRow]
    let scope: WorkspaceScope
    @State private var picked = Set<String>()
    @State private var personal = false
    @State private var notice: String?
    @State private var ask = false

    var body: some View {
        Section {
            if rows.isEmpty {
                Text("Aucune commande avec référence et prix visibles. Ouvre tes ventes et réessaie.")
            } else {
                Text("Coche uniquement tes ventes finalisées. Vérifie le prix et la référence : l’import enregistre une vente datée d’aujourd’hui, sans modifier le stock ni créer de colis.")
                if scope == .all { Toggle("Collection personnelle", isOn: $personal) }
                ForEach(rows) { row in
                    Button {
                        if !picked.insert(row.id).inserted { picked.remove(row.id) }
                    } label: {
                        Label("\(row.title) · \(row.price.formattedEUR())\nN° \(row.id)",
                              systemImage: picked.contains(row.id) ? "checkmark.circle.fill" : "circle")
                            .frame(minHeight: KardsMetrics.touch)
                    }.accessibilityValue(picked.contains(row.id) ? "Sélectionnée" : "Non sélectionnée")
                }
                KardsButton("Importer (\(picked.count))") { ask = true }.disabled(picked.isEmpty)
                    .confirmationDialog("Confirmer les ventes vérifiées ?", isPresented: $ask, titleVisibility: .visible) {
                        Button("Enregistrer les ventes") { save() }
                        Button("Annuler", role: .cancel) {}
                    }
            }
            if let notice { Text(notice) }
        }
    }

    private func save() {
        do {
            let count = try Self.store(rows.filter { picked.contains($0.id) },
                                       personal: scope == .perso || (scope == .all && personal), context: modelContext)
            notice = "Ventes ajoutées : \(count). Doublons ignorés : \(picked.count - count)."
            picked.removeAll()
        } catch { notice = "Échec de l’import. Aucune nouvelle vente enregistrée." }
    }

    @MainActor static func store(_ rows: [VintedWebRow], personal: Bool, context: ModelContext) throws -> Int {
        let batch = ModelContext(context.container)
        batch.autosaveEnabled = false
        let descriptor = FetchDescriptor<SaleRecord>(predicate: #Predicate { $0.vintedOrderRef != nil })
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
