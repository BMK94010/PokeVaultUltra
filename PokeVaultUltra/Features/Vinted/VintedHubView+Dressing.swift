import SwiftUI
import SwiftData
import UIKit

extension VintedHubView {
    struct PriceProposal: Identifiable {
        let id = UUID()
        let label: String
        let changes: [(item: StockItem, price: Double)]
    }

    // MARK: - 1. Dressing en ligne (+ prix en masse)

    @ViewBuilder
    var dressingSection: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsSection(searchText.isEmpty ? "Dressing Vinted" : "Résultats (\(onlineItems.count))") {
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
                bulkRepricingBar.kardsFlat()
            }

            if onlineItems.isEmpty {
                KardsEmptyState(
                    title: searchText.isEmpty ? "Ton dressing est vide" : "Aucune annonce trouvée",
                    message: searchText.isEmpty ? "Prépare ta première annonce et vérifie-la sur Vinted." : "Essaie un autre nom.",
                    actionTitle: searchText.isEmpty ? "Voir les cartes à publier" : "Tout afficher"
                ) {
                    guard searchText.isEmpty else { searchText = ""; return }
                    KardsMotion.animate(KardsMotion.quick) { section = .toPublish }
                }
            } else {
                LazyVStack(spacing: KardsMetrics.s2) {
                    ForEach(onlineItems) { item in
                        dressingRow(item).kardsFlat()
                    }
                }
            }
        }
        .alert(item: $priceProposal) { proposal in
            Alert(title: Text("Modifier les prix dans KARDS ?"),
                  message: Text("\(proposal.label) · \(proposal.changes.count) à modifier. Pense à mettre Vinted à jour."),
                  primaryButton: .default(Text("Appliquer")) { applyPrices(proposal) },
                  secondaryButton: .cancel(Text("Annuler")))
        }
        .confirmationDialog("Marquer l’annonce comme retirée ?", isPresented: Binding(
            get: { withdrawalItem != nil }, set: { if !$0 { withdrawalItem = nil } }
        ), titleVisibility: .visible, presenting: withdrawalItem) { item in
            Button("Marquer comme retirée", role: .destructive) { withdraw(item) }
            Button("Annuler", role: .cancel) {}
        } message: { item in
            Text("Seul le suivi de \(item.name) dans KARDS change. Retire aussi l’annonce sur Vinted.")
        }
    }

    private var bulkRepricingBar: some View {
        let targets = onlineItems.filter { selectedForBulk.isEmpty || selectedForBulk.contains($0.id) }
        return VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            Text(selectedForBulk.isEmpty ? "Toutes les annonces affichées · \(targets.count)" : "Sélection · \(targets.count)")
                .kardsText(.caption).fontWeight(.semibold).foregroundStyle(k.textMuted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: KardsMetrics.s2) {
                    KardsChip("Arrondir x,90 €", isSelected: false) {
                        proposePrices(targets: targets, label: "Arrondi à x,90 €") { it in
                            VintedScriptProvider.psychologicalPrice(from: it.effectiveVintedPriceEUR)
                        }
                    }
                    KardsChip("Cote +10 %", isSelected: false) {
                        proposePrices(targets: targets, label: "Cote +10 %") { it in
                            let base = it.marketQuoteUnit > 0 ? it.marketQuoteUnit : it.effectiveVintedPriceEUR
                            return VintedScriptProvider.psychologicalPrice(from: base, addNegotiationBuffer: true)
                        }
                    }
                    KardsChip("−10 % sécurisé", isSelected: false) {
                        proposePrices(targets: targets, label: "Baisse de 10 %") { it in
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

    private func proposePrices(targets: [StockItem], label: String, compute: (StockItem) -> Double) {
        let changes: [(StockItem, Double)] = targets.compactMap { item in
            let price = (compute(item) * 100).rounded() / 100
            guard price.isFinite, price > 0, price != item.effectiveVintedPriceEUR else { return nil }
            return (item, price)
        }
        guard !changes.isEmpty else { container.showKardsToast("Aucun prix à modifier"); return }
        priceProposal = PriceProposal(label: label, changes: changes)
    }

    private func saveDressing() -> Bool {
        KardsPersistence.save(modelContext, onError: { container.showKardsToast($0) })
    }

    private func applyPrices(_ proposal: PriceProposal) {
        let backups = proposal.changes.map { ($0.item, $0.item.vintedPriceEUR, $0.item.vintedPriceHistoryRaw, $0.item.updatedAt) }
        func restore() {
            for (item, price, history, date) in backups {
                item.vintedPriceEUR = price
                item.vintedPriceHistoryRaw = history
                item.updatedAt = date
            }
        }
        for (item, price) in proposal.changes {
            item.recordVintedPrice(price)
            item.updatedAt = Date()
        }
        guard saveDressing() else { restore(); return }
        Haptics.success()
        container.showKardsToast("Prix mis à jour : \(backups.count)") {
            restore()
            _ = saveDressing()
        }
    }

    private func withdraw(_ item: StockItem) {
        let previous = (item.vintedStatusRaw, item.isListedOnVinted, item.updatedAt)
        func restore() {
            (item.vintedStatusRaw, item.isListedOnVinted, item.updatedAt) = previous
        }
        item.vintedStatus = .removed
        item.updatedAt = Date()
        guard saveDressing() else { restore(); return }
        container.showKardsToast("Annonce retirée du suivi") {
            restore()
            _ = saveDressing()
        }
    }

    private func dressingRow(_ item: StockItem) -> some View {
        let selected = selectedForBulk.contains(item.id)
        return HStack(spacing: KardsMetrics.s2) {
            if isBulkMode {
                Button {
                    if selected { selectedForBulk.remove(item.id) } else { selectedForBulk.insert(item.id) }
                    Haptics.selection()
                } label: {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.headline)
                        .foregroundStyle(selected ? KardsTokens.vinted : k.textMuted)
                        .frame(width: KardsMetrics.touch, height: KardsMetrics.touch)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(selected ? "Désélectionner \(item.name)" : "Sélectionner \(item.name)")
            }

            Button { detailItem = item } label: {
                HStack(spacing: KardsMetrics.s2) {
                    KardsCardImage(urlString: item.imageURLString, localFilename: item.localImageFilename,
                                   name: item.name, size: .thumb)
                        .frame(width: 44)
                        .accessibilityHidden(true)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: KardsMetrics.s2) {
                            listingTitle(item).fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: 0)
                            listingPrice(item).fixedSize(horizontal: true, vertical: false)
                        }
                        VStack(alignment: .leading, spacing: KardsMetrics.s1) {
                            listingTitle(item)
                            listingPrice(item, alignment: .leading)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .kardsFlat()
            }
            .buttonStyle(.plain)

            Button { openQuickSale(for: item) } label: {
                Image(systemName: "eurosign")
                    .font(.subheadline.bold())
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
            .init("Marquer comme retirée", icon: "xmark.circle", isDestructive: true) {
                withdrawalItem = item
            }
            ]
        )
    }

    private func listingTitle(_ item: StockItem) -> some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s1) {
            Text(item.name).font(.subheadline.weight(.semibold)).foregroundStyle(k.text)
            Text("\(item.setName) · \(item.language.shortCode) · \(item.condition.code)")
                .font(.caption).foregroundStyle(k.textMuted)
        }
    }

    private func listingPrice(_ item: StockItem, alignment: HorizontalAlignment = .trailing) -> some View {
        let days = item.vintedAgeAnchorDate.daysSince()
        return VStack(alignment: alignment, spacing: KardsMetrics.s1) {
            Text(item.effectiveVintedPriceEUR.formattedEUR()).currencyStyle()
                .font(.callout.bold().monospacedDigit()).foregroundStyle(k.text)
            if item.vintedStatus == .reserved {
                Text("Réservé").font(.caption).foregroundStyle(k.warn)
            } else {
                Text(days == 0 ? "Aujourd’hui" : "\(days) j")
                    .font(.caption).foregroundStyle(days >= staleDaysThreshold ? k.warn : k.textMuted)
            }
        }
    }

    // MARK: - 2. File « À publier » en un geste

    @ViewBuilder
    var publishSection: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            KardsSection("À publier (\(toPublishItems.count))") {
                if toPublishItems.count >= 2 {
                    KardsSectionLink(title: "Série (\(min(5, toPublishItems.count)))") {
                        VintedPublishFlow.shared.startBatch(items: toPublishItems)
                        container.showKardsToast("Texte copié. Vérifie tes photos sur Vinted.")
                    }
                }
            }
            if toPublishItems.isEmpty {
                KardsEmptyState(
                    title: "Tout ton stock est déjà en ligne",
                    message: "Scanne ou ajoute de nouvelles cartes pour les préparer ici."
                )
            } else {
                LazyVStack(spacing: KardsMetrics.s2) {
                    ForEach(toPublishItems) { item in
                        publishRow(item).kardsFlat()
                    }
                }
                Label("Vérifie le texte et les photos avant de toucher « Publier » sur Vinted.", systemImage: "lock.fill")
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
                            .lineLimit(2)
                        HStack(spacing: 6) {
                            Text("\(item.condition.code) · \(suggested.formattedEUR())")
                                .font(.system(.caption, weight: .medium).monospacedDigit())
                                .foregroundStyle(k.textMuted)
                                .lineLimit(2)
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
                    .font(.caption.bold())
                    .foregroundStyle(KardsTokens.onAccentColor(for: container.activeWorkspace))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 8)
                    .background(k.accent(container.activeWorkspace), in: Capsule())
                    .frame(minHeight: KardsMetrics.touch)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Préparer la publication de \(item.name) sur Vinted")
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
                LazyVStack(spacing: KardsMetrics.s2) {
                    ForEach(staleItems) { item in
                        relistRow(item).kardsFlat()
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
                    Text(item.name).kardsText(.bodyStrong).foregroundStyle(k.text).lineLimit(2)
                    Text("En ligne depuis \(days) j · \(item.effectiveVintedPriceEUR.formattedEUR()) (plancher \(floor.formattedEUR()))")
                        .kardsText(.caption).foregroundStyle(k.warn).lineLimit(2)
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
