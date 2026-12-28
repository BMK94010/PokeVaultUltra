import SwiftUI
import SwiftData

extension VintedWebRow {
    var listing: URL? {
        guard id.range(of: #"^[1-9][0-9]*$"#, options: .regularExpression) != nil else { return nil }
        return URL(string: "https://www.vinted.fr/items/\(id)")
    }

    static func median(_ rows: [Self]) -> Double? {
        let values = rows.map(\.price).filter { $0.isFinite && $0 > 0 }.sorted()
        guard !values.isEmpty else { return nil }
        let middle = values.count / 2
        return ((values[middle] + values[(values.count - 1) / 2]) * 50).rounded() / 100
    }

    func suggestion(in cards: [StockItem]) -> StockItem? {
        let line = " \(title.normalizedForSearch) "
        let candidates = cards.filter { card in
            let name = card.name.normalizedForSearch
            let number = card.cardNumber?.normalizedForSearch ?? ""
            return !name.isEmpty && line.contains(" \(name) ") &&
                (number.isEmpty || line.contains(" \(number) ") || line.contains(" \(number)/"))
        }
        return candidates.count == 1 ? candidates.first : nil
    }
}

extension VintedBridgeView {
    func amountLabel(_ value: Double) -> String {
        container.privacyManager.isBlurred ? "Montant masqué" : value.formattedEUR()
    }

    @ViewBuilder var offerPanel: some View {
        if let selection, scope.holds(selection), selection.vintedStatus != .sold {
            let price = selection.effectiveVintedPriceEUR
            Section("Vérifie l’article et le montant") {
                Text("\(selection.name) · \(selection.resolvedSKU)").kardsText(.bodyStrong)
                Text("Prix KARDS : \(amountLabel(price))")
                TextField("Offre reçue en euros", text: $offerText).keyboardType(.decimalPad)
                Picker("Négociation", selection: $offerRound) {
                    Text("1ʳᵉ offre").tag(1)
                    Text("Relance").tag(2)
                }.pickerStyle(.segmented)
            }
            if let offered = VintedDraftStep.amount(offerText), price.isFinite, price > 0 {
                let profile = KardsSuiteStore.shared.state.negotiationProfiles.first {
                    $0.minPriceEUR <= price && price < $0.maxPriceEUR
                } ?? VintedNegotiationProfile(name: "Standard", minPriceEUR: 0, maxPriceEUR: price)
                let result = VintedNegotiationEngine.evaluate(offerEUR: offered, listPriceEUR: price,
                    purchaseEUR: selection.purchasePriceUnit, round: offerRound, profile: profile,
                    urssafRatePercent: container.effectiveTaxRatePercent, isPersonal: selection.isPersonal)
                Section("Estimation · \(profile.name)") {
                    LabeledContent("Gain net estimé", value: amountLabel(result.netProfitEUR))
                    LabeledContent("Prix plancher", value: amountLabel(result.floorEUR))
                    if selection.purchasePriceUnit <= 0 { Text("Prix d’achat absent ou nul : vérifie le gain.") }
                    if result.floorEUR > price {
                        Text("Le plancher dépasse le prix affiché. Vérifie les coûts avant de négocier.")
                    } else {
                        let counter = min(price, result.counterEUR ?? price)
                        Text("Conseil : \(result.decision.rawValue)").kardsText(.bodyStrong)
                        if result.decision == .counter { Text("Proposition : \(amountLabel(counter))") }
                        KardsButton("Préparer une réponse", icon: "text.bubble") {
                            switch result.decision {
                            case .accept: reply = "Bonjour, votre proposition de \(offered.formattedEUR()) me convient. Merci !"
                            case .counter: reply = "Bonjour, merci pour votre offre. Je peux vous proposer \(counter.formattedEUR()). Est-ce que ça vous convient ?"
                            case .decline: reply = "Bonjour, merci pour votre intérêt. Je ne peux pas descendre à ce prix."
                            }
                            panel = .replies
                        }
                    }
                }
            } else {
                Text("Renseigne un prix Vinted positif sur la fiche et saisis l’offre reçue.")
            }
            Text("Aucune offre n’est acceptée et aucun message n’est envoyé automatiquement.").kardsText(.caption)
        } else { Text("Sélectionne une fiche disponible pour calculer le gain.") }
    }

    @ViewBuilder var comparison: some View {
        let sample = rows.filter { compared.contains($0.id) }
        if rows.isEmpty { Text("Aucun prix reconnu. Affiche les articles et réessaie.") }
        else {
            Section("Prix demandés · pas des ventes") {
                if let selection { Text("\(selection.name) · \(amountLabel(selection.effectiveVintedPriceEUR))") }
                if let median = VintedWebRow.median(sample) {
                    LabeledContent("Médiane sur \(sample.count)", value: amountLabel(median))
                    if let selection, scope.holds(selection), selection.vintedStatus != .sold {
                        KardsButton("Utiliser ce prix dans KARDS") { proposePrice(median, for: selection) }
                    }
                    Button("Effacer la sélection") { compared = [] }.frame(minHeight: KardsMetrics.touch)
                } else { Text("Coche les annonces comparables pour calculer leur prix médian.") }
            }
            if page == .dressing {
                Section("Dressing · \(scope.shortLabel)") {
                    Text("Ne lie que tes propres annonces. Vérifie la référence de chaque suggestion.")
                }
            }
            Section("Annonces visibles") {
                ForEach(rows) { row in
                    if let address = row.listing {
                        HStack {
                            Button {
                                if !compared.insert(row.id).inserted { compared.remove(row.id) }
                            } label: {
                                Label {
                                    VStack(alignment: .leading) {
                                        Text(row.title)
                                        Text(amountLabel(row.price)).kardsText(.bodyStrong)
                                        if let selection, !container.privacyManager.isBlurred {
                                            Text("Écart : \((row.price - selection.effectiveVintedPriceEUR).formattedSignedEUR())").kardsText(.caption)
                                        }
                                    }
                                } icon: { Image(systemName: compared.contains(row.id) ? "checkmark.circle.fill" : "circle") }
                            }.buttonStyle(.borderless).frame(minHeight: KardsMetrics.touch)
                                .accessibilityValue(compared.contains(row.id) ? "Retenue" : "Non retenue")
                            Spacer()
                            KardsIconButton("arrow.up.right", label: "Ouvrir \(row.title)") {
                                panel = nil
                                browser.open(address.absoluteString)
                            }
                        }
                        if page == .dressing { linkOptions(row, address: address) }
                    }
                }
            }
        }
    }

    @ViewBuilder private func linkOptions(_ row: VintedWebRow, address: URL) -> some View {
        let linked = allItems.first { $0.vintedListingURL.flatMap { VintedWebPage.canonicalListing(URL(string: $0)) } == address }
        if let linked {
            Label(scope.matches(isPersonal: linked.isPersonal) ? "Liée · \(linked.resolvedSKU)" : "Déjà liée dans un autre espace",
                  systemImage: "link").kardsText(.caption)
        } else {
            let available = allItems.filter { scope.holds($0) && $0.vintedStatus != .sold && ($0.vintedListingURL ?? "").isEmpty }
            let suggested = row.suggestion(in: available)
            if let suggested { linkButton(suggested, row: row, address: address) }
            if let selection, selection.id != suggested?.id, available.contains(where: { $0.id == selection.id }) {
                linkButton(selection, row: row, address: address)
            }
            if suggested == nil && selection == nil {
                Button("Choisir une fiche") { query = ""; panel = .stock }.frame(minHeight: KardsMetrics.touch)
            }
        }
    }

    private func linkButton(_ card: StockItem, row: VintedWebRow, address: URL) -> some View {
        Button("Lier à \(card.name) · \(card.resolvedSKU)") {
            panel = nil
            confirmation = Confirmation(title: "C’est bien ton annonce ?",
                details: "\(row.title) · \(amountLabel(row.price))\n→ \(card.name) · \(card.resolvedSKU)\nLa fiche passera en ligne dans KARDS.",
                button: "Lier") {
                guard browser.valid(comparisonRevision), page == .dressing, (card.vintedListingURL ?? "").isEmpty,
                      !VintedWebPage.alreadyLinked(address, excluding: card.id, items: allItems),
                      queue.markOnline(card, link: address, scope: scope, context: modelContext) else {
                    message = "Lien non enregistré. Vérifie la fiche et le dressing."
                    return
                }
                if draftPending == card.id { draftPending = nil }
                if inSeries && selection?.id == card.id { inSeries = false }
                message = "Annonce liée à \(card.name)."
            }
        }.frame(minHeight: KardsMetrics.touch)
    }

    private func proposePrice(_ price: Double, for card: StockItem) {
        panel = nil
        let oldPrice = card.effectiveVintedPriceEUR
        confirmation = Confirmation(title: "Changer le prix dans KARDS ?", details:
            "\(card.name) · \(amountLabel(oldPrice)) → \(amountLabel(price))\nAucun changement sur le site Vinted.", button: "Appliquer") {
            guard browser.valid(comparisonRevision), card.modelContext === modelContext, scope.holds(card),
                  card.vintedStatus != .sold, card.effectiveVintedPriceEUR == oldPrice else {
                message = "Fiche ou page modifiée. Vérifie le prix."
                return
            }
            let previous = (card.vintedPriceEUR, card.vintedPriceHistoryRaw, card.updatedAt)
            card.recordVintedPrice(price)
            card.updatedAt = Date()
            guard KardsPersistence.save(modelContext) else {
                (card.vintedPriceEUR, card.vintedPriceHistoryRaw, card.updatedAt) = previous
                message = "Prix non enregistré."
                return
            }
            let draft = draft(for: card)
            corrections[card.id] = VintedWebDraft(title: draft.title, description: draft.description, price: price)
            message = "Prix mis à jour dans KARDS uniquement."
        }
    }
}
