import SwiftUI
import SwiftData
import UIKit

extension VintedHubView {

    // MARK: - 4. Offres, Lots & Réponses rapides (Ideas 6, 7, 8)

    @ViewBuilder
    var dealsSection: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s5) {
            offerAdvisorCard
            bundleBuilderCard
            quickRepliesCard
        }
    }

    private var offerAdvisorCard: some View {
        let candidates = onlineItems.isEmpty ? toPublishItems : onlineItems
        let activeItem = candidates.first(where: { $0.id == offerItemId }) ?? candidates.first
        let offerValue = Double(offerAmountText.replacingOccurrences(of: ",", with: ".")) ?? 0

        return VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsSection("Simulateur d'offre", subtitle: "Décide en 1 seconde sans vendre à perte")
            VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                if let item = activeItem {
                    Picker("Article", selection: Binding(
                        get: { offerItemId ?? item.id },
                        set: { offerItemId = $0 }
                    )) {
                        ForEach(candidates.prefix(30)) { it in
                            Text("\(it.name) (\(it.effectiveVintedPriceEUR.formattedEUR()))").tag(it.id)
                        }
                    }
                    .pickerStyle(.menu)

                    HStack {
                        Text("Offre reçue (€)").kardsText(.callout).foregroundStyle(k.textMuted)
                        Spacer()
                        TextField("0,00", text: $offerAmountText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .kardsText(.amountM)
                            .frame(width: 110)
                    }

                    if offerValue > 0 {
                        let verdict = VintedOfferAdvisor.evaluate(
                            offerEUR: offerValue,
                            listPriceEUR: item.effectiveVintedPriceEUR,
                            purchaseEUR: item.purchasePriceUnit,
                            urssafRatePercent: container.effectiveTaxRatePercent,
                            isPersonal: item.isPersonal
                        )
                        let tint: Color = verdict.decision == .accept ? k.gain : (verdict.decision == .counter ? k.warn : k.loss)
                        let icon: String = verdict.decision == .accept ? "checkmark.circle.fill" : (verdict.decision == .counter ? "arrow.left.arrow.right.circle.fill" : "xmark.circle.fill")

                        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                            HStack(spacing: KardsMetrics.s2) {
                                Image(systemName: icon).foregroundStyle(tint)
                                Text(verdict.decision == .counter && verdict.counterEUR != nil
                                     ? "Contre-offre à \(verdict.counterEUR!.formattedEUR())"
                                     : verdict.decision.rawValue)
                                    .kardsText(.title2).foregroundStyle(tint)
                            }
                            Text("Bénéfice net : \(verdict.netProfitEUR.formattedSignedEUR()) · Plancher : \(verdict.floorEUR.formattedEUR()) · Remise −\(Int(verdict.discountPercent)) %")
                                .kardsText(.caption).foregroundStyle(k.textMuted)

                            Button("Copier la réponse adaptée") {
                                let targetTitle = verdict.decision == .accept ? "Accepter une offre" : "Contre-offre ferme"
                                let tpl = replyLibrary.replies.first(where: { $0.title == targetTitle }) ?? VintedReplyLibrary.defaultReplies[0]
                                let msg = VintedReplyLibrary.render(tpl, context: VintedReplyContext(
                                    itemName: item.name,
                                    priceEUR: offerValue,
                                    counterEUR: verdict.counterEUR
                                ))
                                UIPasteboard.general.string = msg
                                Haptics.success()
                                container.showKardsToast("Réponse copiée")
                            }
                            .buttonStyle(KardsQuietStyle())
                            .controlSize(.small)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM, tint: tint)
                    }
                } else {
                    Text("Ajoute au moins une carte au stock pour simuler une offre.")
                        .kardsText(.callout).foregroundStyle(k.textMuted)
                }
            }
            .kardsCard(padding: KardsMetrics.s4, radius: KardsMetrics.rL)
        }
    }

    private var bundleBuilderCard: some View {
        let pool = onlineItems.isEmpty ? toPublishItems : onlineItems
        let chosen = pool.filter { bundleIDs.contains($0.id) }
        let mixed = VintedBundleBuilder.hasMixedWorkspaces(chosen)
        let quote = chosen.isEmpty ? nil : VintedBundleBuilder.quote(
            items: chosen,
            discountPercent: bundleDiscount,
            urssafRatePercent: container.effectiveTaxRatePercent,
            isPersonal: chosen.first?.isPersonal ?? (container.activeWorkspace == .perso)
        )

        return VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsSection("Constructeur de lots", subtitle: "Remise par paliers + répartition au centime")
            VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: KardsMetrics.s2) {
                        ForEach(pool.prefix(20)) { item in
                            let on = bundleIDs.contains(item.id)
                            KardsChip("\(item.name) · \(item.effectiveVintedPriceEUR.formattedEUR())", isSelected: on) {
                                if on { bundleIDs.remove(item.id) } else { bundleIDs.insert(item.id) }
                                bundleDiscount = VintedBundleBuilder.suggestedDiscount(for: bundleIDs.count)
                            }
                        }
                    }
                }

                if let q = quote {
                    if mixed {
                        Text("Un lot doit être tout Pro ou tout Perso.")
                            .kardsText(.caption).fontWeight(.semibold).foregroundStyle(k.loss)
                    } else {
                        HStack {
                            Text("Remise : −\(Int(bundleDiscount)) %").kardsText(.callout).foregroundStyle(k.textMuted)
                            Slider(value: $bundleDiscount, in: 0...30, step: 1)
                        }
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(q.finalPriceEUR.formattedEUR()).kardsText(.amountL).foregroundStyle(k.text)
                                Text("Au lieu de \(q.listTotalEUR.formattedEUR()) · Net \(q.netProfitEUR.formattedSignedEUR()) (\(Int(q.marginPercent)) %)")
                                    .kardsText(.caption).foregroundStyle(q.netProfitEUR >= 0 ? k.gain : k.loss)
                            }
                            Spacer()
                        }
                        HStack(spacing: KardsMetrics.s2) {
                            Button("Copier le message") {
                                UIPasteboard.general.string = VintedBundleBuilder.buyerMessage(for: q, items: chosen)
                                Haptics.success()
                                container.showKardsToast("Message lot copié")
                            }
                            .buttonStyle(KardsQuietStyle())
                            .controlSize(.small)

                            Button("Vendre ce lot") {
                                recordBundleSale(quote: q, items: chosen)
                            }
                            .buttonStyle(KardsProminentStyle())
                            .controlSize(.small)
                        }
                    }
                } else {
                    Text("Sélectionne 2 articles ou plus pour calculer un lot.")
                        .kardsText(.caption).foregroundStyle(k.textMuted)
                }
            }
            .kardsCard(padding: KardsMetrics.s4, radius: KardsMetrics.rL)
        }
    }

    private func recordBundleSale(quote: VintedBundleQuote, items: [StockItem]) {
        guard !items.isEmpty else { return }
        let parcel = Parcel(
            trackingNumber: "",
            carrier: "Mondial Relay",
            status: .toPrepare,
            recipientName: "",
            saleSummary: "Lot Vinted (\(items.count) articles) · \(quote.finalPriceEUR.formattedEUR())",
            notes: "Lot Vinted"
        )
        parcel.shipByDate = VintedShippingPlanner.addBusinessDays(2, to: Date())
        modelContext.insert(parcel)

        let year = Calendar.current.component(.year, from: Date())
        for (idx, item) in items.enumerated() {
            let price = quote.perItemPriceEUR[item.id] ?? item.effectiveVintedPriceEUR
            let sale = SaleRecord(
                receiptNumber: "VNT-\(year)-\(Int.random(in: 1000...9999))-\(idx)",
                date: Date(),
                itemId: item.id,
                itemName: item.name,
                setName: item.setName,
                quantitySold: 1,
                grossAmountEUR: price,
                platformFeesEUR: 0,
                shippingCostEUR: 0,
                supplyCostEUR: idx == 0 ? 0.60 : 0,
                unitPurchaseCostEUR: item.purchasePriceUnit,
                channel: .vinted,
                parcelId: parcel.id,
                notes: "Lot Vinted (-\(Int(quote.discountPercent)) %)"
            )
            sale.isPersonal = item.isPersonal
            modelContext.insert(sale)
            item.quantity = max(0, item.quantity - 1)
            if item.quantity == 0 { item.vintedStatus = .sold }
            item.updatedAt = Date()
        }
        KardsPersistence.save(modelContext)
        VintedShippingPlanner.scheduleShipReminder(for: parcel)
        bundleIDs.removeAll()
        Haptics.success()
        container.showKardsToast("Lot vendu · 1 colis créé")
    }

    private var quickRepliesCard: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsSection("Réponses rapides") {
                KardsSectionLink(title: "Ajouter") { showNewReplySheet = true }
            }
            VStack(spacing: KardsMetrics.s2) {
                ForEach(replyLibrary.replies) { reply in
                    Button {
                        let rendered = VintedReplyLibrary.render(reply, context: VintedReplyContext())
                        UIPasteboard.general.string = rendered
                        Haptics.selection()
                        container.showKardsToast("Réponse « \(reply.title) » copiée")
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(reply.title).kardsText(.bodyStrong).foregroundStyle(k.text)
                                Text(reply.body).kardsText(.caption).foregroundStyle(k.textMuted).lineLimit(2)
                            }
                            Spacer()
                            Image(systemName: "doc.on.doc").foregroundStyle(k.textMuted)
                        }
                        .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
                    }
                    .buttonStyle(KardsPressStyle(scale: 0.99))
                    .contextMenu {
                        Button("Modifier", systemImage: "pencil") { editingReply = reply }
                        Button("Supprimer", systemImage: "trash", role: .destructive) {
                            replyLibrary.delete(id: reply.id)
                        }
                    }
                }
            }
        }
    }

    func replyEditorSheet(reply: VintedReply, isNew: Bool) -> some View {
        VintedReplyEditorSheet(initial: reply, isNew: isNew) { saved in
            if isNew { replyLibrary.add(saved) } else { replyLibrary.update(saved) }
        }
    }
}

private struct VintedReplyEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var title: String
    @State var category: String
    @State var bodyText: String
    let id: UUID
    let isNew: Bool
    let onSave: (VintedReply) -> Void

    init(initial: VintedReply, isNew: Bool, onSave: @escaping (VintedReply) -> Void) {
        self.id = initial.id
        self.isNew = isNew
        self.onSave = onSave
        _title = State(initialValue: initial.title)
        _category = State(initialValue: initial.category)
        _bodyText = State(initialValue: initial.body)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Modèle") {
                    TextField("Titre", text: $title)
                    TextField("Catégorie", text: $category)
                }
                Section("Texte (variables : {prenom}, {nom}, {prix}, {contre_offre}, {numero_suivi}, {transporteur})") {
                    TextEditor(text: $bodyText).frame(minHeight: 140)
                }
            }
            .kardsListStyle()
            .navigationTitle(isNew ? "Nouvelle réponse" : "Modifier la réponse")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        onSave(VintedReply(id: id, title: title.isEmpty ? "Réponse" : title, category: category, body: bodyText))
                        dismiss()
                    }
                    .disabled(bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
