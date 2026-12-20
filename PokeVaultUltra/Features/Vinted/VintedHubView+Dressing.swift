import SwiftUI
import SwiftData
import UIKit

extension VintedHubView {

    // MARK: - 1. Dressing en ligne (+ prix en masse)

    @ViewBuilder
    var dressingSection: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsSection("En ligne (\(onlineItems.count))") {
                if !onlineItems.isEmpty {
                    KardsSectionLink(title: isBulkMode ? "Terminer" : "Prix en masse") {
                        KardsMotion.animate(KardsMotion.quick) {
                            isBulkMode.toggle()
                            if !isBulkMode { selectedForBulk.removeAll() }
                        }
                    }
                }
            }
            if isBulkMode && !onlineItems.isEmpty {
                bulkRepricingBar
            }

            if onlineItems.isEmpty {
                KardsEmptyState(
                    title: "Ton dressing est vide",
                    message: "Prépare tes premières annonces depuis l'onglet À publier : KARDS copie le texte, prépare la photo et ouvre Vinted.",
                    actionTitle: "Voir les cartes à publier"
                ) {
                    KardsMotion.animate(KardsMotion.quick) { section = .toPublish }
                }
            } else {
                VStack(spacing: KardsMetrics.s2) {
                    ForEach(onlineItems) { item in
                        dressingRow(item)
                    }
                }
            }
        }
    }

    private var bulkRepricingBar: some View {
        let targets = onlineItems.filter { selectedForBulk.isEmpty || selectedForBulk.contains($0.id) }
        return VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            Text(selectedForBulk.isEmpty ? "Appliquer à tout le dressing (\(targets.count))" : "\(selectedForBulk.count) sélectionnée(s)")
                .kardsText(.caption).fontWeight(.semibold).foregroundStyle(k.textMuted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: KardsMetrics.s2) {
                    KardsChip("Arrondir x,90 €", isSelected: false) {
                        applyBulkPriceChange(targets: targets, label: "Prix arrondis en x,90 €") { it in
                            VintedScriptProvider.psychologicalPrice(from: it.effectiveVintedPriceEUR)
                        }
                    }
                    KardsChip("Cote +10 %", isSelected: false) {
                        applyBulkPriceChange(targets: targets, label: "Aligné sur cote +10 %") { it in
                            let base = it.marketQuoteUnit > 0 ? it.marketQuoteUnit : it.effectiveVintedPriceEUR
                            return VintedScriptProvider.psychologicalPrice(from: base, addNegotiationBuffer: true)
                        }
                    }
                    KardsChip("−10 % sécurisé", isSelected: false) {
                        applyBulkPriceChange(targets: targets, label: "Baisse −10 % appliquée") { it in
                            let floor = VintedOfferAdvisor.evaluate(
                                offerEUR: it.effectiveVintedPriceEUR,
                                listPriceEUR: it.effectiveVintedPriceEUR,
                                purchaseEUR: it.purchasePriceUnit,
                                urssafRatePercent: container.urssafRatePercent,
                                isPersonal: it.isPersonal
                            ).floorEUR
                            return VintedRelistPlanner.loweredPrice(currentEUR: it.effectiveVintedPriceEUR, percent: 10, floorEUR: floor)
                        }
                    }
                }
            }
        }
        .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
    }

    private func applyBulkPriceChange(targets: [StockItem], label: String, compute: (StockItem) -> Double) {
        let backups: [(StockItem, Double?, String)] = targets.map { ($0, $0.vintedPriceEUR, $0.vintedPriceHistoryRaw) }
        for item in targets {
            let newP = compute(item)
            if newP > 0 {
                item.recordVintedPrice(newP)
                item.updatedAt = Date()
            }
        }
        try? modelContext.save()
        Haptics.success()
        container.showKardsToast(label) {
            for (item, oldPrice, oldHist) in backups {
                item.vintedPriceEUR = oldPrice
                item.vintedPriceHistoryRaw = oldHist
                item.updatedAt = Date()
            }
            try? modelContext.save()
        }
    }

    private func dressingRow(_ item: StockItem) -> some View {
        let days = item.vintedAgeAnchorDate.daysSince()
        let selected = selectedForBulk.contains(item.id)

        return HStack(spacing: KardsMetrics.s3) {
            if isBulkMode {
                Button {
                    if selected { selectedForBulk.remove(item.id) } else { selectedForBulk.insert(item.id) }
                    Haptics.selection()
                } label: {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? k.accent(container.activeWorkspace) : k.textMuted)
                }
                .accessibilityLabel(selected ? "Désélectionner \(item.name)" : "Sélectionner \(item.name)")
            }

            Button { detailItem = item } label: {
                HStack(spacing: KardsMetrics.s3) {
                    KardsCardImage(urlString: item.imageURLString, localFilename: item.localImageFilename,
                                   name: item.name, size: .thumb)
                        .frame(width: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).kardsText(.bodyStrong).foregroundStyle(k.text).lineLimit(1)
                        Text("\(item.setName) · \(item.condition.code) · \(days) j")
                            .kardsText(.caption).foregroundStyle(days >= staleDaysThreshold ? k.warn : k.textMuted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(item.effectiveVintedPriceEUR.formattedEUR())
                            .kardsText(.amountS).foregroundStyle(k.text)
                        if item.vintedStatus == .reserved {
                            Text("Réservé").kardsText(.micro).foregroundStyle(k.warn)
                        }
                    }
                }
            }
            .buttonStyle(.plain)

            Button { openQuickSale(for: item) } label: {
                Image(systemName: "eurosign.circle.fill")
                    .foregroundStyle(k.gain)
                    .frame(width: 34, height: 34)
            }
            .accessibilityLabel("Marquer \(item.name) vendu sur Vinted")
        }
        .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
        .contextMenu {
            Button("Vendu sur Vinted", systemImage: "eurosign.circle") { openQuickSale(for: item) }
            Button("Modifier l'annonce", systemImage: "doc.text") { listingItem = item }
            Button("Ouvrir dans l'assistant Vinted", systemImage: "safari") { bridgeItem = item }
            Button(item.vintedStatus == .reserved ? "Retirer la réservation" : "Marquer réservé", systemImage: "bookmark") {
                item.vintedStatus = (item.vintedStatus == .reserved) ? .online : .reserved
                item.updatedAt = Date()
                try? modelContext.save()
                Haptics.selection()
            }
            Button("Retirer de Vinted", systemImage: "xmark.circle", role: .destructive) {
                let prev = item.vintedStatusRaw
                item.vintedStatus = .removed
                item.updatedAt = Date()
                try? modelContext.save()
                container.showKardsToast("\(item.name) retiré") {
                    item.vintedStatusRaw = prev
                    item.isListedOnVinted = true
                    try? modelContext.save()
                }
            }
        }
    }

    // MARK: - 2. File « À publier » en un geste

    @ViewBuilder
    var publishSection: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsSection("À publier (\(toPublishItems.count))") {
                if toPublishItems.count >= 2 {
                    KardsSectionLink(title: "Série (5)") {
                        VintedPublishFlow.shared.startBatch(items: toPublishItems)
                        container.showKardsToast("Texte + photo prêts, Vinted ouvert")
                    }
                }
            }
            if toPublishItems.isEmpty {
                KardsEmptyState(
                    title: "Tout ton stock est déjà en ligne",
                    message: "Scanne ou ajoute de nouvelles cartes pour les préparer ici."
                )
            } else {
                VStack(spacing: KardsMetrics.s2) {
                    ForEach(toPublishItems) { item in
                        publishRow(item)
                    }
                }
            }
        }
    }

    private func publishRow(_ item: StockItem) -> some View {
        let suggested = VintedScriptProvider.psychologicalPrice(
            from: max(item.effectiveVintedPriceEUR, item.marketQuoteUnit),
            addNegotiationBuffer: true
        )
        return HStack(spacing: KardsMetrics.s3) {
            KardsCardImage(urlString: item.imageURLString, localFilename: item.localImageFilename,
                           name: item.name, size: .thumb)
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).kardsText(.bodyStrong).foregroundStyle(k.text).lineLimit(1)
                Text("\(item.setName) · \(item.condition.code) · \(suggested.formattedEUR())")
                    .kardsText(.caption).foregroundStyle(k.textMuted).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button { listingItem = item } label: {
                Image(systemName: "doc.text")
                    .foregroundStyle(k.textMuted)
                    .frame(width: 34, height: 34)
            }
            .accessibilityLabel("Modifier le texte d'annonce de \(item.name)")

            Button("Publier") {
                VintedPublishFlow.shared.launchSingle(item: item, priceEUR: suggested)
                container.showKardsToast("Texte copié · Vinted ouvert")
            }
            .buttonStyle(KardsProminentStyle())
            .controlSize(.small)
        }
        .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
        .contextMenu {
            Button("Publier via l'assistant intégré", systemImage: "safari") { bridgeItem = item }
            Button("Marquer déjà en ligne", systemImage: "checkmark.circle") {
                VintedPublishFlow.shared.confirmPublished(item: item, context: modelContext)
                container.showKardsToast("\(item.name) marqué en ligne")
            }
            Button("Exclure de la file Vinted", systemImage: "eye.slash") {
                item.vintedExcludedFromQueue = true
                item.updatedAt = Date()
                try? modelContext.save()
                container.showKardsToast("\(item.name) masqué de la file") {
                    item.vintedExcludedFromQueue = false
                    try? modelContext.save()
                }
            }
        }
    }

    // MARK: - 3. Relances (> N jours en ligne)

    @ViewBuilder
    var relistSection: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            HStack {
                Text("Seuil : \(staleDaysThreshold) jours").kardsText(.callout).foregroundStyle(k.textMuted)
                Spacer()
                Stepper("", value: $staleDaysThreshold, in: 7...60, step: 7)
                    .labelsHidden()
            }
            .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)

            if staleItems.isEmpty {
                KardsEmptyState(
                    title: "Aucune annonce ne dort",
                    message: "Les annonces en ligne depuis plus de \(staleDaysThreshold) jours apparaîtront ici."
                )
            } else {
                VStack(spacing: KardsMetrics.s2) {
                    ForEach(staleItems) { item in
                        relistRow(item)
                    }
                }
            }
        }
    }

    private func relistRow(_ item: StockItem) -> some View {
        let days = item.vintedAgeAnchorDate.daysSince()
        let floor = VintedOfferAdvisor.evaluate(
            offerEUR: item.effectiveVintedPriceEUR,
            listPriceEUR: item.effectiveVintedPriceEUR,
            purchaseEUR: item.purchasePriceUnit,
            urssafRatePercent: container.urssafRatePercent,
            isPersonal: item.isPersonal
        ).floorEUR
        let lowered10 = VintedRelistPlanner.loweredPrice(currentEUR: item.effectiveVintedPriceEUR, percent: 10, floorEUR: floor)

        return VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            HStack(spacing: KardsMetrics.s3) {
                KardsCardImage(urlString: item.imageURLString, localFilename: item.localImageFilename,
                               name: item.name, size: .thumb)
                    .frame(width: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).kardsText(.bodyStrong).foregroundStyle(k.text).lineLimit(1)
                    Text("En ligne depuis \(days) j · \(item.effectiveVintedPriceEUR.formattedEUR()) (plancher \(floor.formattedEUR()))")
                        .kardsText(.caption).foregroundStyle(k.warn).lineLimit(1)
                }
                Spacer()
            }
            HStack(spacing: KardsMetrics.s2) {
                Button("−10 % → \(lowered10.formattedEUR())") {
                    let oldP = item.vintedPriceEUR
                    let oldH = item.vintedPriceHistoryRaw
                    item.recordVintedPrice(lowered10)
                    item.vintedLastRefreshAt = Date()
                    item.updatedAt = Date()
                    try? modelContext.save()
                    UIPasteboard.general.string = String(format: "%.2f", lowered10)
                    Haptics.success()
                    container.showKardsToast("Nouveau prix \(lowered10.formattedEUR()) copié") {
                        item.vintedPriceEUR = oldP
                        item.vintedPriceHistoryRaw = oldH
                        try? modelContext.save()
                    }
                }
                .buttonStyle(KardsQuietStyle())
                .controlSize(.small)

                Button("Relancé") {
                    item.vintedLastRefreshAt = Date()
                    item.updatedAt = Date()
                    try? modelContext.save()
                    Haptics.selection()
                    container.showKardsToast("Date de relance mise à jour")
                }
                .buttonStyle(KardsQuietStyle())
                .controlSize(.small)

                Spacer()
                Button { bridgeItem = item } label: { Image(systemName: "safari") }
                    .accessibilityLabel("Ouvrir l'annonce dans l'assistant Vinted")
                    .buttonStyle(KardsQuietStyle())
                    .controlSize(.small)
            }
        }
        .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
    }
}
