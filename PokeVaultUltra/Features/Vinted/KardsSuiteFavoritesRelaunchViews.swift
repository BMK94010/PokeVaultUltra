import SwiftUI
import SwiftData
import UIKit

// MARK: - 4. Favorites A/B Testing Studio

struct VintedFavoritesStudioView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.kards) private var k
    @Environment(AppContainer.self) private var container

    let items: [StockItem]
    @State private var store = KardsSuiteStore.shared
    @State private var buyerFirstName = ""
    @State private var selectedItemId: UUID? = nil

    var body: some View {
        let eligible = VintedDressingStats.saleCandidates(items: items)
        let selectedItem = eligible.first(where: { $0.id == selectedItemId }) ?? eligible.first

        NavigationStack {
            KardsScreen("Relance Favoris A/B", spacing: KardsMetrics.s4) {
                VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                    KardsSection("Contexte acheteur")
                    TextField("Prénom de l'acheteur (optionnel)", text: $buyerFirstName)
                        .textFieldStyle(.roundedBorder)
                    if let first = eligible.first {
                        Picker("Article", selection: Binding(get: { selectedItemId ?? first.id }, set: { selectedItemId = $0 })) {
                            ForEach(eligible.prefix(25)) { it in
                                Text("\(it.name) (\(it.effectiveVintedPriceEUR.formattedEUR()))").tag(it.id)
                            }
                        }.pickerStyle(.menu)
                    }
                }
                .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)

                ForEach(store.state.favoriteSequences.indices, id: \.self) { idx in
                    sequenceCard(index: idx, item: selectedItem)
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
        }
    }

    @ViewBuilder
    private func sequenceCard(index: Int, item: StockItem?) -> some View {
        let seq = store.state.favoriteSequences[index]
        let rawDiscounted = (item?.effectiveVintedPriceEUR ?? 10) * (1 - seq.discountPercent / 100)
        let offerPrice = VintedScriptProvider.psychologicalPrice(from: max(1, rawDiscounted))

        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            HStack {
                Text(seq.name).kardsText(.bodyStrong).foregroundStyle(k.text)
                Spacer()
                Text("−\(Int(seq.discountPercent)) % → \(offerPrice.formattedEUR())")
                    .kardsText(.caption).fontWeight(.semibold).foregroundStyle(k.gain)
            }

            HStack(spacing: KardsMetrics.s2) {
                variantColumn(label: "Variante A", uses: seq.usesA, replies: seq.repliesA, sales: seq.salesA, conv: seq.conversionRateA) {
                    copyVariant(seq.variantA, item: item, offerEUR: offerPrice)
                    store.state.favoriteSequences[index].usesA += 1
                    store.save()
                } onReply: {
                    store.state.favoriteSequences[index].repliesA += 1; store.save()
                } onSale: {
                    store.state.favoriteSequences[index].salesA += 1; store.save()
                }

                variantColumn(label: "Variante B", uses: seq.usesB, replies: seq.repliesB, sales: seq.salesB, conv: seq.conversionRateB) {
                    copyVariant(seq.variantB, item: item, offerEUR: offerPrice)
                    store.state.favoriteSequences[index].usesB += 1
                    store.save()
                } onReply: {
                    store.state.favoriteSequences[index].repliesB += 1; store.save()
                } onSale: {
                    store.state.favoriteSequences[index].salesB += 1; store.save()
                }
            }
        }
        .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
    }

    private func variantColumn(
        label: String, uses: Int, replies: Int, sales: Int, conv: Double,
        onCopy: @escaping () -> Void, onReply: @escaping () -> Void, onSale: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).kardsText(.caption).fontWeight(.bold).foregroundStyle(k.text)
            Text("\(uses) env. · \(replies) rép. · \(sales) v. (\(Int(conv)) %)").kardsFont(11).foregroundStyle(k.textMuted)
            Button("Copier") { onCopy() }.buttonStyle(KardsProminentStyle()).controlSize(.small)
            HStack(spacing: 4) {
                Button("+Rép") { onReply() }.buttonStyle(KardsQuietStyle()).controlSize(.mini)
                Button("+Vente") { onSale() }.buttonStyle(KardsQuietStyle()).controlSize(.mini)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(k.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func copyVariant(_ body: String, item: StockItem?, offerEUR: Double) {
        let rendered = body
            .replacingOccurrences(of: "{prenom}", with: buyerFirstName.isEmpty ? "à vous" : buyerFirstName)
            .replacingOccurrences(of: "{article}", with: item?.name ?? "cette carte")
            .replacingOccurrences(of: "{prix_offre}", with: offerEUR.formattedEUR())
        UIPasteboard.general.string = rendered
        Haptics.success()
        store.recordDailyAction()
        container.showKardsToast("Relance copiée")
    }
}

// MARK: - 5. Multi-Turn Negotiation + Multi-Language Reply Assistant

struct VintedNegotiationView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.kards) private var k
    @Environment(AppContainer.self) private var container

    let items: [StockItem]
    @State private var store = KardsSuiteStore.shared
    @State private var selectedItemId: UUID? = nil
    @State private var offerText = ""
    @State private var round = 1
    @State private var languageCode = "FR"

    private let replyLanguages = ["FR", "EN", "ES", "IT", "DE", "NL"]

    var body: some View {
        let candidates = VintedDressingStats.saleCandidates(items: items)
        let active = candidates.first(where: { $0.id == selectedItemId }) ?? candidates.first
        let offer = Double(offerText.replacingOccurrences(of: ",", with: ".")) ?? 0

        NavigationStack {
            KardsScreen("Négociation", spacing: KardsMetrics.s4) {
                if let item = active {
                    VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                        Picker("Article", selection: Binding(get: { selectedItemId ?? item.id }, set: { selectedItemId = $0 })) {
                            ForEach(candidates.prefix(30)) { it in
                                Text("\(it.name) (\(it.effectiveVintedPriceEUR.formattedEUR()))").tag(it.id)
                            }
                        }.pickerStyle(.menu)

                        HStack {
                            Text("Offre reçue (€)").kardsText(.callout).foregroundStyle(k.textMuted)
                            Spacer()
                            TextField("0,00", text: $offerText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .kardsText(.amountM)
                                .frame(width: 110)
                        }

                        Picker("Tour de négo", selection: $round) {
                            Text("Tour 1 (doux)").tag(1)
                            Text("Tour 2 (dernier prix)").tag(2)
                        }.pickerStyle(.segmented)

                        Picker("Langue réponse", selection: $languageCode) {
                            ForEach(replyLanguages, id: \.self) { Text($0).tag($0) }
                        }.pickerStyle(.segmented)

                        if offer > 0 {
                            let profile = store.state.negotiationProfiles.first(where: {
                                item.effectiveVintedPriceEUR >= $0.minPriceEUR && item.effectiveVintedPriceEUR <= $0.maxPriceEUR
                            }) ?? store.state.negotiationProfiles[0]
                            let res = VintedNegotiationEngine.evaluate(
                                offerEUR: offer, listPriceEUR: item.effectiveVintedPriceEUR,
                                purchaseEUR: item.purchasePriceUnit, round: round, profile: profile,
                                urssafRatePercent: container.effectiveTaxRatePercent, isPersonal: item.isPersonal
                            )
                            let tint: Color = res.decision == .accept ? k.gain : (res.decision == .counter ? k.warn : k.loss)
                            let replyText = localizedReply(res: res, lang: languageCode)

                            VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                                Text(res.decision == .counter && res.counterEUR != nil
                                     ? "Contre-offre Tour \(round) : \(res.counterEUR!.formattedEUR())"
                                     : res.decision.rawValue)
                                    .kardsText(.title2).foregroundStyle(tint)
                                Text("Plancher strict : \(res.floorEUR.formattedEUR()) · Marge nette : \(res.netProfitEUR.formattedSignedEUR())")
                                    .kardsText(.caption).foregroundStyle(k.textMuted)
                                Text(replyText)
                                    .kardsText(.callout).foregroundStyle(k.text)
                                    .padding(10)
                                    .background(k.surface, in: RoundedRectangle(cornerRadius: 10))
                                KardsButton("Copier la réponse (\(languageCode))", icon: "doc.on.doc.fill", kind: .primary) {
                                    UIPasteboard.general.string = replyText
                                    Haptics.success()
                                    container.showKardsToast("Réponse \(languageCode) copiée")
                                }
                            }
                            .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM, tint: tint)
                        }
                    }
                    .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
                } else {
                    KardsEmptyState(title: "Stock vide", message: "Ajoute au moins une carte pour simuler une négociation.")
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
        }
    }

    private func localizedReply(res: MultiTurnNegotiationResult, lang: String) -> String {
        switch lang {
        case "FR": return res.replyFR
        case "EN": return res.replyEN
        case "ES":
            if res.decision == .accept { return "¡Hola! Gracias por tu oferta, acepto con gusto. Envío protegido en sleeve + toploader." }
            if let c = res.counterEUR { return "¡Hola! Gracias por tu interés, puedo dejarla en \(c.formattedEUR()) con envío rápido y protegido." }
            return "¡Hola! Gracias, pero esta oferta es demasiado baja. ¡Suerte con la búsqueda!"
        case "IT":
            if res.decision == .accept { return "Ciao! Grazie per l'offerta, accetto volentieri. Spedizione protetta con sleeve + toploader!" }
            if let c = res.counterEUR { return "Ciao! Grazie, posso arrivare a \(c.formattedEUR()) con spedizione veloce e protetta." }
            return "Ciao! Grazie, ma questa offerta è troppo bassa. Buona ricerca!"
        case "DE":
            if res.decision == .accept { return "Hallo! Danke für dein Angebot, ich nehme gerne an. Sicherer Versand in Sleeve + Toploader!" }
            if let c = res.counterEUR { return "Hallo! Danke, ich kann dir \(c.formattedEUR()) mit sicherem Versand anbieten." }
            return "Hallo! Danke, aber das Angebot ist leider zu niedrig."
        default: // NL
            if res.decision == .accept { return "Hoi! Bedankt voor je bod, ik ga akkoord. Veilig verzonden in sleeve + toploader!" }
            if let c = res.counterEUR { return "Hoi! Bedankt, ik kan \(c.formattedEUR()) aanbieden met snelle, veilige verzending." }
            return "Hoi! Bedankt, maar dit bod is helaas te laag."
        }
    }
}

// MARK: - 6. Bulk Repricing v2 (Preview Before/After + Undo)

struct VintedBulkRepriceView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.kards) private var k
    @Environment(AppContainer.self) private var container

    let items: [StockItem]
    @State private var percentDelta: Double = -5
    @State private var roundPsych = true
    @State private var respectFloor = true
    @State private var languageFilter: String = "Tous"

    private func filteredItems() -> [StockItem] {
        items.filter { item in
            guard container.activeWorkspace.matches(isPersonal: item.isPersonal),
                  item.quantity > 0,
                  item.vintedStatus == .online else { return false }
            if languageFilter == "FR" { return item.language == .fr }
            if languageFilter == "JP" { return item.language == .jp }
            return true
        }
    }

    private func previewPrice(for item: StockItem) -> Double {
        let cur = item.effectiveVintedPriceEUR
        var next = max(1.0, cur * (1.0 + percentDelta / 100.0))
        if roundPsych { next = VintedScriptProvider.psychologicalPrice(from: next) }
        if respectFloor {
            let floor = VintedOfferAdvisor.evaluate(
                offerEUR: cur, listPriceEUR: cur, purchaseEUR: item.purchasePriceUnit,
                urssafRatePercent: container.effectiveTaxRatePercent, isPersonal: item.isPersonal
            ).floorEUR
            next = max(next, floor)
        }
        return (next * 100).rounded() / 100
    }

    var body: some View {
        let filtered = filteredItems()
        let previews = filtered.prefix(30).map { RepricePreview(item: $0, nextPriceEUR: previewPrice(for: $0)) }

        NavigationStack {
            KardsScreen("Repricing en masse v2", spacing: KardsMetrics.s4) {
                VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                    Picker("Langue", selection: $languageFilter) {
                        Text("Tous").tag("Tous"); Text("FR").tag("FR"); Text("JP").tag("JP")
                    }.pickerStyle(.segmented)

                    HStack {
                        Text("Variation : \(Int(percentDelta)) %").kardsText(.bodyStrong).foregroundStyle(k.text)
                        Spacer()
                        Stepper("Variation de prix", value: $percentDelta, in: -30...30, step: 5)
                            .labelsHidden()
                            .accessibilityValue("\(Int(percentDelta)) %")
                    }
                    Toggle("Arrondi psychologique (x,90 €)", isOn: $roundPsych)
                    Toggle("Respecter le prix plancher strict", isOn: $respectFloor)

                    KardsButton("Appliquer à \(filtered.count) annonce(s)", icon: "checkmark.circle.fill", kind: .primary) {
                        let backups = filtered.map { ($0, $0.vintedPriceEUR, $0.vintedPriceHistoryRaw) }
                        for item in filtered {
                            let next = previewPrice(for: item)
                            item.recordVintedPrice(next)
                            item.updatedAt = Date()
                        }
                        KardsPersistence.save(modelContext)
                        container.showKardsToast("Repricing appliqué (\(filtered.count))") {
                            for (it, oldP, oldH) in backups {
                                it.vintedPriceEUR = oldP
                                it.vintedPriceHistoryRaw = oldH
                            }
                            KardsPersistence.save(modelContext)
                        }
                        dismiss()
                    }
                }
                .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)

                VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                    KardsSection("Aperçu avant → après (\(filtered.count))")
                    ForEach(previews) { preview in
                        let item = preview.item
                        let next = preview.nextPriceEUR
                        HStack {
                            Text(item.name).kardsText(.bodyStrong).foregroundStyle(k.text).lineLimit(1)
                            Spacer()
                            Text("\(item.effectiveVintedPriceEUR.formattedEUR()) → \(next.formattedEUR())")
                                .kardsText(.caption).fontWeight(.semibold)
                                .foregroundStyle(next >= item.effectiveVintedPriceEUR ? k.gain : k.warn)
                        }
                        .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
                    }
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
        }
    }
}

private struct RepricePreview: Identifiable {
    let item: StockItem
    let nextPriceEUR: Double
    var id: UUID { item.id }
}
