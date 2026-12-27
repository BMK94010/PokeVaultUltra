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
                                urssafRatePercent: container.effectiveTaxRatePercent,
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
        KardsPersistence.save(modelContext)
        Haptics.success()
        container.showKardsToast(label) {
            for (item, oldPrice, oldHist) in backups {
                item.vintedPriceEUR = oldPrice
                item.vintedPriceHistoryRaw = oldHist
                item.updatedAt = Date()
            }
            KardsPersistence.save(modelContext)
        }
    }

    private func dressingRow(_ item: StockItem) -> some View {
        let days = item.vintedAgeAnchorDate.daysSince()
        let selected = selectedForBulk.contains(item.id)
        let isJP = item.language == .jp

        return HStack(spacing: 12) {
            if isBulkMode {
                Button {
                    if selected { selectedForBulk.remove(item.id) } else { selectedForBulk.insert(item.id) }
                    Haptics.selection()
                } label: {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .kardsFont(18, weight: .semibold)
                        .foregroundStyle(selected ? KardsTokens.vinted : k.textMuted)
                }
                .accessibilityLabel(selected ? "Désélectionner \(item.name)" : "Sélectionner \(item.name)")
            }

            Button { detailItem = item } label: {
                HStack(spacing: 12) {
                    KardsCardImage(urlString: item.imageURLString, localFilename: item.localImageFilename,
                                   name: item.name, size: .thumb)
                        .frame(width: 44)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 5) {
                            Text(item.name)
                                .kardsFont(14, weight: .semibold)
                                .foregroundStyle(k.text)
                                .lineLimit(1)
                            Text(item.language.shortCode)
                                .kardsFont(9.5, weight: .bold, design: .rounded)
                                .foregroundStyle(isJP ? KardsTokens.info : k.textMuted)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background((isJP ? KardsTokens.info : k.textMuted).opacity(0.14), in: Capsule())
                        }
                        HStack(spacing: 6) {
                            Text("\(item.setName) · \(item.condition.code)")
                                .kardsFont(11.5)
                                .foregroundStyle(k.textMuted)
                                .lineLimit(1)
                            Text("\(days) j")
                                .kardsFont(10, weight: .bold, design: .rounded)
                                .foregroundStyle(days >= staleDaysThreshold ? k.warn : k.textMuted)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background((days >= staleDaysThreshold ? k.warn : k.textMuted).opacity(0.12), in: Capsule())
                        }
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(item.effectiveVintedPriceEUR.formattedEUR())
                            .font(.system(.callout, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(k.text)
                        if item.vintedStatus == .reserved {
                            Text("Réservé")
                                .kardsFont(10, weight: .bold)
                                .foregroundStyle(k.warn)
                        }
                    }
                }
            }
            .buttonStyle(.plain)

            Button { openQuickSale(for: item) } label: {
                Image(systemName: "eurosign")
                    .kardsFont(13, weight: .bold)
                    .foregroundStyle(k.gain)
                    .frame(width: 34, height: 34)
                    .background(k.gain.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Marquer \(item.name) vendu sur Vinted")
        }
        .kardsCard(padding: 11, radius: 18)
        .kardsRowActions(
            primary: .init("Vendu", icon: "eurosign.circle", tint: KardsTokens.gain) { openQuickSale(for: item) },
            secondary: .init("Modifier l'annonce", icon: "doc.text", tint: KardsTokens.info) { listingItem = item },
            menu: [
            .init("Ouvrir la fiche", icon: "doc.text.magnifyingglass") { detailItem = item },
            .init("Ouvrir dans l'assistant Vinted", icon: "safari") { bridgeItem = item },
            .init(item.vintedStatus == .reserved ? "Retirer la réservation" : "Marquer réservé", icon: "bookmark") {
                item.vintedStatus = (item.vintedStatus == .reserved) ? .online : .reserved
                item.updatedAt = Date()
                KardsPersistence.save(modelContext)
            },
            .init("Retirer de Vinted", icon: "xmark.circle", isDestructive: true) {
                let prev = item.vintedStatusRaw
                item.vintedStatus = .removed
                item.updatedAt = Date()
                KardsPersistence.save(modelContext)
                container.showKardsToast("\(item.name) retiré") {
                    item.vintedStatusRaw = prev
                    item.isListedOnVinted = true
                    KardsPersistence.save(modelContext)
                }
            }
            ]
        )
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
                Label("Le formulaire et les photos sont préremplis. Tu touches toi-même « Publier ».", systemImage: "lock.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(KardsTokens.textSecondary)
                    .padding(KardsMetrics.s3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(KardsTokens.vinted.opacity(0.08), in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
            }
        }
    }

    private func publishRow(_ item: StockItem) -> some View {
        let vintedTeal = KardsTokens.vinted
        let photoCount = VaultPhotoGalleryStore.shared.photoFilenames(for: item).count
        let suggested = VintedScriptProvider.psychologicalPrice(
            from: max(item.effectiveVintedPriceEUR, item.marketQuoteUnit),
            addNegotiationBuffer: true
        )
        return HStack(spacing: 12) {
            Button { detailItem = item } label: {
                HStack(spacing: 12) {
                    KardsCardImage(urlString: item.imageURLString, localFilename: item.localImageFilename,
                                   name: item.name, size: .thumb)
                        .frame(width: 44)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.name)
                            .kardsFont(14, weight: .semibold)
                            .foregroundStyle(k.text)
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            Text("\(item.condition.code) · \(suggested.formattedEUR())")
                                .font(.system(.caption, weight: .medium).monospacedDigit())
                                .foregroundStyle(k.textMuted)
                                .lineLimit(1)
                            Label(photoCount > 0 ? "\(photoCount)" : "+ Photo", systemImage: "camera.fill")
                                .kardsFont(10, weight: .bold, design: .rounded)
                                .foregroundStyle(photoCount > 0 ? vintedTeal : k.warn)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background((photoCount > 0 ? vintedTeal : k.warn).opacity(0.14), in: Capsule())
                        }
                    }
                }
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            Button {
                Haptics.impact(.medium)
                bridgeItem = item
            } label: {
                Text("Publier")
                    .kardsFont(12, weight: .bold)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .background(
                        LinearGradient(colors: [vintedTeal, KardsTokens.vinted.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: Capsule()
                    )
            }
            .buttonStyle(KardsPressStyle())
        }
        .kardsCard(padding: 11, radius: 18)
        .kardsRowActions(
            primary: .init("Publier", icon: "safari", tint: KardsTokens.vinted) { bridgeItem = item },
            secondary: .init("Déjà en ligne", icon: "checkmark.circle", tint: KardsTokens.gain) {
                VintedPublishFlow.shared.confirmPublished(item: item, context: modelContext)
                container.showKardsToast("\(item.name) marqué en ligne")
            },
            menu: [
            .init("Ouvrir la fiche", icon: "doc.text.magnifyingglass") { detailItem = item },
            .init("Exclure de la file Vinted", icon: "eye.slash") {
                item.vintedExcludedFromQueue = true
                item.updatedAt = Date()
                KardsPersistence.save(modelContext)
                container.showKardsToast("\(item.name) masqué de la file") {
                    item.vintedExcludedFromQueue = false
                    KardsPersistence.save(modelContext)
                }
            }
            ]
        )
    }

    // MARK: - 3. Relances (> N jours en ligne)

    @ViewBuilder
    var relistSection: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            HStack {
                Text("Seuil : \(staleDaysThreshold) jours").kardsText(.callout).foregroundStyle(k.textMuted)
                Spacer()
                Stepper("Seuil de relance en jours", value: $staleDaysThreshold, in: 7...60, step: 7)
                    .labelsHidden()
                    .accessibilityValue("\(staleDaysThreshold) jours")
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
            urssafRatePercent: container.effectiveTaxRatePercent,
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
                    KardsPersistence.save(modelContext)
                    UIPasteboard.general.string = String(format: "%.2f", lowered10)
                    Haptics.success()
                    container.showKardsToast("Nouveau prix \(lowered10.formattedEUR()) copié") {
                        item.vintedPriceEUR = oldP
                        item.vintedPriceHistoryRaw = oldH
                        KardsPersistence.save(modelContext)
                    }
                }
                .buttonStyle(KardsQuietStyle())
                .controlSize(.small)

                Button("Relancé") {
                    item.vintedLastRefreshAt = Date()
                    item.updatedAt = Date()
                    KardsPersistence.save(modelContext)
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
