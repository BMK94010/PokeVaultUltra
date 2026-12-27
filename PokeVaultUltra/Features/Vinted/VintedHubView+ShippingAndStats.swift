import SwiftUI
import SwiftData
import Charts
import UIKit

extension VintedHubView {

    // MARK: - 5. Colis, Anti-arnaque & Outils (Ideas 13, 15, 19)

    @ViewBuilder
    var shippingSection: some View {
        let activeParcels = allParcels.filter { $0.status != .delivered }
            .sorted { ($0.shipByDate ?? .distantFuture) < ($1.shipByDate ?? .distantFuture) }

        VStack(alignment: .leading, spacing: KardsMetrics.s5) {
            VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                KardsSection("Outils d'expédition")
                HStack(spacing: KardsMetrics.s2) {
                    KardsButton("Bordereau 100×150", icon: "printer", kind: .secondary) { showThermalCropper = true }
                    KardsButton("Studio photo", icon: "camera.aperture", kind: .secondary) { showPhotoStudio = true }
                }
            }

            VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                KardsSection("Colis en cours (\(activeParcels.count))")
                if activeParcels.isEmpty {
                    KardsEmptyState(
                        title: "Aucun colis en attente",
                        message: "Quand tu enregistres une vente Vinted, le colis apparaît ici avec sa date limite d'envoi."
                    )
                } else {
                    VStack(spacing: KardsMetrics.s2) {
                        ForEach(activeParcels) { parcel in
                            parcelCard(parcel)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                KardsSection("Checklist anti-arnaque")
                VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                    ForEach(UltraBusinessCalculators.vintedAntiScamChecklist, id: \.self) { line in
                        HStack(alignment: .top, spacing: KardsMetrics.s2) {
                            Image(systemName: "checkmark.shield.fill").foregroundStyle(k.info)
                            Text(line).kardsText(.caption).foregroundStyle(k.text)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
            }
        }
    }

    private func parcelCard(_ parcel: Parcel) -> some View {
        let deadlineLabel: (text: String, color: Color)? = {
            guard let due = parcel.shipByDate else { return nil }
            let cal = Calendar.current
            if cal.isDateInToday(due) { return ("À déposer aujourd'hui", k.warn) }
            if due < Date() { return ("En retard", k.loss) }
            let f = DateFormatter(); f.locale = Locale(identifier: "fr_FR"); f.dateFormat = "EEE d MMM"
            return ("Avant \(f.string(from: due))", k.textMuted)
        }()

        return VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(parcel.saleSummary.isEmpty ? "Colis Vinted" : parcel.saleSummary)
                        .kardsText(.bodyStrong).foregroundStyle(k.text).lineLimit(1)
                    Text("\(parcel.carrier) · \(parcel.status.label)\(parcel.recipientName.isEmpty ? "" : " · \(parcel.recipientName)")")
                        .kardsText(.caption).foregroundStyle(k.textMuted).lineLimit(1)
                }
                Spacer()
                if let d = deadlineLabel {
                    Text(d.text).kardsText(.caption).fontWeight(.semibold).foregroundStyle(d.color)
                }
            }

            HStack(spacing: KardsMetrics.s2) {
                if parcel.status == .toPrepare {
                    Button("Emballé") {
                        parcel.status = .packed
                        KardsPersistence.save(modelContext)
                        Haptics.selection()
                    }
                    .buttonStyle(KardsQuietStyle()).controlSize(.small)
                }
                if parcel.status == .toPrepare || parcel.status == .packed {
                    Button("Déposé") {
                        parcel.status = .shipped
                        parcel.shippedAt = Date()
                        KardsPersistence.save(modelContext)
                        VintedShippingPlanner.cancelShipReminder(for: parcel.id)
                        if let tpl = replyLibrary.replies.first(where: { $0.title == "Colis déposé" }) {
                            UIPasteboard.general.string = VintedReplyLibrary.render(tpl, context: VintedReplyContext(
                                buyerName: parcel.recipientName,
                                trackingNumber: parcel.trackingNumber,
                                carrier: parcel.carrier
                            ))
                        }
                        Haptics.success()
                        container.showKardsToast("Colis déposé · message copié")
                    }
                    .buttonStyle(KardsProminentStyle()).controlSize(.small)
                }
                if parcel.status == .shipped {
                    Button("Livré") {
                        parcel.status = .delivered
                        parcel.deliveredAt = Date()
                        KardsPersistence.save(modelContext)
                        Haptics.success()
                        container.showKardsToast("Colis marqué livré")
                    }
                    .buttonStyle(KardsQuietStyle()).controlSize(.small)
                }
            }
        }
        .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
    }

    // MARK: - 6. Statistiques, Seuil Perso DAC7 & Export CSV (Ideas 17, 18, 20)

    @ViewBuilder
    var statsSection: some View {
        if let stats = statsCache {
            statsContent(stats)
        } else {
            ProgressView().frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func statsContent(_ stats: VintedHubStatsCache) -> some View {
        let analytics = stats.analytics
        let s = snapshot

        VStack(alignment: .leading, spacing: KardsMetrics.s5) {
            if !analytics.hasEnoughData {
                HStack(spacing: KardsMetrics.s2) {
                    Image(systemName: "info.circle.fill").foregroundStyle(k.info)
                    Text("\(analytics.totalSalesCount) vente(s) Vinted enregistrée(s). En dessous de 10 ventes, les tendances ne sont pas encore fiables.")
                        .kardsText(.caption).foregroundStyle(k.textMuted)
                }
                .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
            }

            HStack(spacing: KardsMetrics.s2) {
                KardsStatTile(
                    label: "Délai moyen",
                    value: analytics.averageDaysToSell.map { "\(Int($0.rounded())) j" } ?? "—"
                )
                KardsStatTile(
                    label: "Ventes 30 j",
                    value: analytics.sellThrough30dPercent.map { "\(Int($0.rounded())) %" } ?? "—"
                )
                KardsStatTile(
                    label: "Remise moy.",
                    value: analytics.averageDiscountPercent.map { "−\(Int($0.rounded())) %" } ?? "—"
                )
            }

            if !analytics.monthlyRevenue.isEmpty {
                VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                    KardsSection("Chiffre d'affaires Vinted par mois")
                    Chart(analytics.monthlyRevenue, id: \.month) { pt in
                        BarMark(x: .value("Mois", pt.month), y: .value("CA €", pt.revenueEUR))
                            .foregroundStyle(k.accent(container.activeWorkspace))
                    }
                    .frame(height: 160)
                    .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
                }
            }

            if !analytics.topSets.isEmpty {
                VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                    KardsSection("Séries qui partent le mieux")
                    VStack(spacing: KardsMetrics.s2) {
                        ForEach(analytics.topSets, id: \.setName) { row in
                            HStack {
                                Text(row.setName).kardsText(.bodyStrong).foregroundStyle(k.text).lineLimit(1)
                                Spacer()
                                Text("\(row.count) vente(s) · \(row.revenueEUR.formattedEUR())")
                                    .kardsText(.caption).foregroundStyle(k.textMuted)
                            }
                            .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
                        }
                    }
                }
            }

            // DAC7 Personal annual counter
            VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                KardsSection("Suivi Perso année civile (seuil DAC7)", subtitle: "Indicatif — 30 ventes ou 2 000 € / an. Ceci n'est pas un conseil fiscal.")
                let salesPct = min(1.0, Double(s.personalYearSalesCount) / Double(VintedDressingStats.dac7SalesLimit))
                let revPct = min(1.0, s.personalYearRevenueEUR / VintedDressingStats.dac7RevenueLimitEUR)
                let warn = salesPct >= 0.8 || revPct >= 0.8

                VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                    HStack {
                        Text("\(s.personalYearSalesCount) / \(VintedDressingStats.dac7SalesLimit) ventes")
                            .kardsText(.bodyStrong).foregroundStyle(warn ? k.warn : k.text)
                        Spacer()
                        Text("\(s.personalYearRevenueEUR.formattedEUR()) / 2 000 €")
                            .kardsText(.bodyStrong).foregroundStyle(warn ? k.warn : k.text)
                    }
                    ProgressView(value: max(salesPct, revPct))
                        .tint(warn ? k.warn : k.accent(.perso))
                }
                .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM, tint: warn ? k.warn : nil)
            }

            // Export CSV
            let csv = stats.dressingCSV
            ShareLink(item: csv, preview: SharePreview("Dressing Vinted KARDS.csv")) {
                Label("Exporter le dressing en CSV", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(KardsQuietStyle())
        }
    }

    // MARK: - Sheets: Quick Vinted Sale & Email Import (Ideas 11, 12)

    var quickVintedSaleSheet: some View {
        let buyerNorm = quickSaleBuyer.trimmingCharacters(in: .whitespacesAndNewlines).normalizedForSearch
        let blockedMatch = !buyerNorm.isEmpty && allClients.contains(where: {
            $0.isBlocked && ($0.handle.normalizedForSearch == buyerNorm || $0.name.normalizedForSearch == buyerNorm)
        })

        return NavigationStack {
            Form {
                if let item = saleTargetItem {
                    Section("Article vendu sur Vinted") {
                        Text(item.name).font(.headline)
                        TextField("Prix vendu (€)", text: $quickSalePriceText).keyboardType(.decimalPad)
                        TextField("Pseudo acheteur (optionnel)", text: $quickSaleBuyer)
                        TextField("N° de commande Vinted (optionnel)", text: $quickSaleOrderRef)
                        if blockedMatch {
                            Label("Attention : cet acheteur est marqué bloqué dans tes contacts.", systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(k.loss)
                        }
                    }
                }
            }
            .kardsListStyle()
            .navigationTitle("Vente Vinted")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { showQuickVintedSale = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Valider") {
                        guard let item = saleTargetItem else { return }
                        let price = Double(quickSalePriceText.replacingOccurrences(of: ",", with: ".")) ?? item.effectiveVintedPriceEUR
                        do {
                            let snap = try VintedSaleRecorder.record(
                                item: item,
                                priceEUR: price,
                                buyerHandle: quickSaleBuyer,
                                orderRef: quickSaleOrderRef.isEmpty ? nil : quickSaleOrderRef,
                                existingSales: allSales,
                                existingClients: allClients,
                                context: modelContext
                            )
                            Haptics.success()
                            showQuickVintedSale = false
                            container.showKardsToast("Vendu ! Colis à préparer") {
                                VintedSaleRecorder.undo(snap, context: modelContext)
                            }
                        } catch {
                            container.showKardsToast(error.localizedDescription)
                        }
                    }
                }
            }
        }
    }

    var emailImportSheet: some View {
        NavigationStack {
            Form {
                Section("Colle l'e-mail Vinted « Tu as vendu un article »") {
                    TextEditor(text: $pastedEmail).frame(minHeight: 130)
                    Button("Analyser l'e-mail") {
                        parsedEmail = EmailSaleParserService.parse(emailText: pastedEmail)
                    }
                    .disabled(pastedEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if let parsed = parsedEmail {
                    Section("Détecté : \(parsed.itemName) · \(parsed.amountEUR.formattedEUR())") {
                        let matches = VintedListingMatcher.candidates(for: parsed.itemName, in: allItems)
                        if matches.isEmpty {
                            Text("Aucune carte du stock ne correspond exactement.").foregroundStyle(k.textMuted)
                        } else {
                            ForEach(matches) { cand in
                                Button {
                                    do {
                                        let snap = try VintedSaleRecorder.record(
                                            item: cand,
                                            priceEUR: parsed.amountEUR,
                                            buyerHandle: parsed.buyerName,
                                            orderRef: parsed.orderRef,
                                            existingSales: allSales,
                                            existingClients: allClients,
                                            context: modelContext
                                        )
                                        Haptics.success()
                                        showEmailImport = false
                                        pastedEmail = ""
                                        parsedEmail = nil
                                        container.showKardsToast("Vente importée · colis créé") {
                                            VintedSaleRecorder.undo(snap, context: modelContext)
                                        }
                                    } catch {
                                        container.showKardsToast(error.localizedDescription)
                                    }
                                } label: {
                                    HStack {
                                        Text(cand.name).foregroundStyle(k.text)
                                        Spacer()
                                        Text("Associer").foregroundStyle(k.accent(container.activeWorkspace))
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .kardsListStyle()
            .navigationTitle("Importer par e-mail")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { showEmailImport = false } }
            }
        }
    }
}
