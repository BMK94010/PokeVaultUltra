import SwiftUI
import SwiftData
import UIKit

// MARK: - 1. Scheduler + Lifecycle + Snapshot Vault

struct VintedSchedulerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.kards) private var k
    @Environment(AppContainer.self) private var container

    let items: [StockItem]
    @State private var store = KardsSuiteStore.shared
    @State private var scheduleItemId: UUID? = nil
    @State private var scheduleDate: Date = Calendar.current.date(byAdding: .hour, value: 2, to: Date()) ?? Date()

    private var lifecycleRecs: [LifecycleRecommendation] {
        VintedLifecycleEngine.evaluate(
            items: items,
            workspace: container.activeWorkspace,
            urssafRatePercent: container.effectiveTaxRatePercent,
            dailyCap: store.activeDailyCap
        )
    }

    private var scheduledItems: [StockItem] {
        items.filter { $0.scheduledPublishAt != nil && $0.quantity > 0 }
            .sorted { ($0.scheduledPublishAt ?? .distantFuture) < ($1.scheduledPublishAt ?? .distantFuture) }
    }

    var body: some View {
        let recs = lifecycleRecs
        let scheduled = scheduledItems
        NavigationStack {
            KardsScreen("Planning", spacing: KardsMetrics.s4) {
                // Schedule a draft
                VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                    KardsSection("Programmer une publication")
                    let drafts = items.filter { $0.quantity > 0 && $0.vintedStatus != .online }.prefix(25)
                    if let first = drafts.first {
                        Picker("Carte", selection: Binding(get: { scheduleItemId ?? first.id }, set: { scheduleItemId = $0 })) {
                            ForEach(Array(drafts)) { it in
                                Text("\(it.name) (\(it.effectiveVintedPriceEUR.formattedEUR()))").tag(it.id)
                            }
                        }
                        .pickerStyle(.menu)
                        DatePicker("Créneau", selection: $scheduleDate, in: Date()...)
                        KardsButton("Planifier avec un rappel", icon: "bell.badge.fill", kind: .primary) {
                            let targetId = scheduleItemId ?? first.id
                            if let it = items.first(where: { $0.id == targetId }) {
                                it.scheduledPublishAt = scheduleDate
                                KardsPersistence.save(modelContext)
                                VintedSchedulerEngine.schedulePublishNotification(itemId: it.id, itemName: it.name, at: scheduleDate)
                                container.showKardsToast("Publication programmée")
                            }
                        }
                    } else {
                        Text("Aucun brouillon à programmer.").kardsText(.caption).foregroundStyle(k.textMuted)
                    }
                }
                .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)

                if !scheduled.isEmpty {
                    VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                        KardsSection("Calendrier (\(scheduled.count))")
                        ForEach(scheduled) { it in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(it.name).kardsText(.bodyStrong).foregroundStyle(k.text).lineLimit(1)
                                    Text(it.scheduledPublishAt?.formatted(date: .abbreviated, time: .shortened) ?? "")
                                        .kardsText(.caption).foregroundStyle(k.textMuted)
                                }
                                Spacer()
                                Button("Retirer") {
                                    it.scheduledPublishAt = nil
                                    KardsPersistence.save(modelContext)
                                }
                                .buttonStyle(KardsQuietStyle()).controlSize(.small)
                            }
                            .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
                        }
                    }
                }

                // Lifecycle recommendations
                VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                    KardsSection("Cycle de vie (\(recs.count))", subtitle: "J+7 optimiser · J+14 −5 % · J+21 republier · J+45 lot")
                    if recs.isEmpty {
                        KardsEmptyState(title: "Dressing en pleine forme", message: "Aucune annonce ne nécessite d'action cycle de vie aujourd'hui.")
                    } else {
                        ForEach(recs) { rec in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(rec.itemName).kardsText(.bodyStrong).foregroundStyle(k.text).lineLimit(1)
                                    Text("\(rec.kind.rawValue) · \(rec.currentPriceEUR.formattedEUR()) → \(rec.suggestedPriceEUR.formattedEUR())")
                                        .kardsText(.caption).foregroundStyle(k.textMuted)
                                }
                                Spacer()
                                Button("Appliquer") {
                                    if let it = items.first(where: { $0.id == rec.itemId }) {
                                        let snap = VintedListingSnapshot(
                                            stockItemId: it.id, platform: .vinted,
                                            title: VintedScriptProvider.listingTitle(for: it),
                                            description: VintedScriptProvider.listingDescription(for: it, style: .proCollector),
                                            priceEUR: it.effectiveVintedPriceEUR, conditionLabel: it.condition.rawValue,
                                            listingURL: it.vintedListingURL, photoFilenames: [it.localImageFilename].compactMap { $0 },
                                            viewsCount: it.vintedViewsCount, favoritesCount: it.vintedFavoritesCount, reason: "beforeRelist"
                                        )
                                        store.saveSnapshot(snap)
                                        it.recordVintedPrice(rec.suggestedPriceEUR)
                                        it.vintedLastRefreshAt = Date()
                                        KardsPersistence.save(modelContext)
                                        store.recordDailyAction()
                                        container.showKardsToast("Snapshot sauvé + prix mis à jour")
                                    }
                                }
                                .buttonStyle(KardsQuietStyle()).controlSize(.small)
                            }
                            .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
                        }
                    }
                }

                // Snapshot Vault
                VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                    KardsSection("Coffre d'annonces (\(store.state.snapshots.count))")
                    ForEach(store.state.snapshots.prefix(15)) { snap in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(snap.title).kardsText(.bodyStrong).foregroundStyle(k.text).lineLimit(1)
                                Text("\(snap.platform.label) · \(snap.priceEUR.formattedEUR()) · \(snap.capturedAt.formatted(date: .abbreviated, time: .omitted))")
                                    .kardsText(.caption).foregroundStyle(k.textMuted)
                            }
                            Spacer()
                            Button("Copier") {
                                UIPasteboard.general.string = "\(snap.title)\n\n\(snap.description)"
                                container.showKardsToast("Annonce restaurée dans le presse-papiers")
                            }
                            .buttonStyle(KardsQuietStyle()).controlSize(.small)
                        }
                        .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
                    }
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
        }
    }
}

// MARK: - 2. Crosslist Board (Vinted <-> Cardmarket ONLY)

struct CrosslistBoardView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.kards) private var k
    @Environment(AppContainer.self) private var container

    let items: [StockItem]
    @State private var store = KardsSuiteStore.shared
    @State private var bridgeItem: StockItem? = nil
    @State private var bridgePlatform: KardsResalePlatform = .cardmarket

    private var alerts: [(item: StockItem, platforms: [KardsResalePlatform])] {
        CrosslistEngine.crossPlatformDoubleSaleAlerts(items: items, workspace: container.activeWorkspace)
    }

    private var stockItems: [StockItem] {
        items.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) && $0.quantity > 0 }
            .sorted { $0.effectiveValuationUnit > $1.effectiveValuationUnit }
    }

    var body: some View {
        let alertRows = alerts
        let syncItems = stockItems
        NavigationStack {
            KardsScreen("Vinted ↔ Cardmarket", spacing: KardsMetrics.s4) {
                if !alertRows.isEmpty {
                    VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                        KardsSection("Alerte retrait multi-plateformes (\(alertRows.count))")
                        ForEach(alertRows, id: \.item.id) { row in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(row.item.name).kardsText(.bodyStrong).foregroundStyle(k.loss)
                                    Text("Stock 0 — encore actif sur : \(row.platforms.map(\.label).joined(separator: ", "))")
                                        .kardsText(.caption).foregroundStyle(k.textMuted)
                                }
                                Spacer()
                                Button("Retiré partout") {
                                    row.item.vintedStatus = .removed
                                    row.item.cardmarketStatus = .removed
                                    KardsPersistence.save(modelContext)
                                    container.showKardsToast("Retiré sur Vinted & Cardmarket")
                                }
                                .buttonStyle(KardsQuietStyle()).controlSize(.small)
                            }
                            .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM, tint: k.loss)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                    KardsSection("Synchronisation stock (\(syncItems.count))", subtitle: "Cardmarket compense automatiquement les 5 % de frais")
                    ForEach(syncItems.prefix(40)) { item in
                        let cmDraft = CrosslistEngine.buildDraft(for: item, platform: .cardmarket, templates: store.state.customTemplates)
                        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).kardsText(.bodyStrong).foregroundStyle(k.text).lineLimit(1)
                                    Text("SKU \(item.resolvedSKU) · Qté \(item.quantity) · Vinted \(item.effectiveVintedPriceEUR.formattedEUR()) · CM \(cmDraft.suggestedPriceEUR.formattedEUR()) (\(cmDraft.conditionCode))")
                                        .kardsText(.caption).foregroundStyle(k.textMuted)
                                }
                                Spacer()
                            }
                            HStack(spacing: KardsMetrics.s2) {
                                KardsChip("Vinted : \(item.vintedStatus == .online ? "En ligne" : "Hors ligne")", isSelected: item.vintedStatus == .online) {
                                    bridgeItem = item; bridgePlatform = .vinted
                                }
                                KardsChip("Cardmarket : \(item.cardmarketStatus == .online ? "En ligne" : "Hors ligne")", isSelected: item.cardmarketStatus == .online) {
                                    UIPasteboard.general.string = "\(cmDraft.title)\n\(cmDraft.body)"
                                    bridgeItem = item; bridgePlatform = .cardmarket
                                }
                            }
                        }
                        .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
                    }
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
            .sheet(item: $bridgeItem) { it in
                VintedBridgeView(item: it, initialPlatform: bridgePlatform)
            }
        }
    }
}

// MARK: - 3. Unlimited Custom Templates Editor

struct VintedTemplateEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.kards) private var k
    @Environment(AppContainer.self) private var container

    let sampleItem: StockItem?
    @State private var store = KardsSuiteStore.shared
    @State private var name = ""
    @State private var platform: KardsResalePlatform = .vinted
    @State private var rule: VintedUserTemplate.MatchRule = .rawCard
    @State private var titlePattern = "Pokémon {langue} {nom} {numero} {serie} ({etat})"
    @State private var bodyPattern = "Carte Pokémon officielle {langue} : {nom} ({serie}).\nÉtat : {etat}.\nRéf. {sku}\n\n{hashtags}"
    @State private var hashtags = "#pokemon #cartepokemon #tcg"

    var body: some View {
        NavigationStack {
            KardsScreen("Modèles d'annonce", spacing: KardsMetrics.s4) {
                VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                    KardsSection("Nouveau template", subtitle: "Variables : {nom} {serie} {numero} {langue} {etat} {grade} {prix} {sku} {hashtags}")
                    TextField("Nom du template", text: $name)
                        .textFieldStyle(.roundedBorder)
                    Picker("Plateforme", selection: $platform) {
                        ForEach(KardsResalePlatform.allCases) { p in Text(p.label).tag(p) }
                    }.pickerStyle(.segmented)
                    Picker("Règle auto", selection: $rule) {
                        ForEach(VintedUserTemplate.MatchRule.allCases) { r in Text(r.rawValue).tag(r) }
                    }.pickerStyle(.menu)
                    TextField("Modèle de titre", text: $titlePattern).textFieldStyle(.roundedBorder)
                    TextEditor(text: $bodyPattern).frame(minHeight: 80).overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(k.line))
                    TextField("Hashtags", text: $hashtags).textFieldStyle(.roundedBorder)

                    KardsButton("Enregistrer le modèle", icon: "plus.circle.fill", kind: .primary) {
                        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        store.state.customTemplates.append(VintedUserTemplate(
                            name: name, platform: platform, matchRule: rule,
                            titlePattern: titlePattern, bodyPattern: bodyPattern, defaultHashtags: hashtags
                        ))
                        store.save()
                        name = ""
                        container.showKardsToast("Template ajouté")
                    }
                }
                .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)

                VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                    KardsSection("Tes templates (\(store.state.customTemplates.count))")
                    ForEach(store.state.customTemplates) { tpl in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(tpl.name) · \(tpl.platform.label)").kardsText(.bodyStrong).foregroundStyle(k.text)
                                Text("Règle : \(tpl.matchRule.rawValue)").kardsText(.caption).foregroundStyle(k.textMuted)
                            }
                            Spacer()
                            if let sampleItem {
                                Button("Tester") {
                                    let r = CrosslistEngine.renderTemplate(tpl, item: sampleItem, priceEUR: sampleItem.effectiveVintedPriceEUR)
                                    UIPasteboard.general.string = "\(r.title)\n\n\(r.body)"
                                    container.showKardsToast("Aperçu copié pour \(sampleItem.name)")
                                }
                                .buttonStyle(KardsQuietStyle()).controlSize(.small)
                            }
                            Button(role: .destructive) {
                                store.state.customTemplates.removeAll { $0.id == tpl.id }
                                store.save()
                            } label: { Image(systemName: "trash") }
                            .accessibilityLabel("Supprimer le modèle")
                        }
                        .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
                    }
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
        }
    }
}
