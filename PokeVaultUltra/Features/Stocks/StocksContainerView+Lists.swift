import UIKit
import SwiftUI
import SwiftData

extension StocksContainerView {
    /// List mode with swipe actions on each row.
    func swipeList(_ filtered: [StockItem]) -> some View {
        List {
            Group {
            ForEach(filtered) { item in
                Button { open(item) } label: {
                    HStack(spacing: 10) {
                        if isSelecting {
                            let selected = viewModel.selectedForLabels.contains(item.id)
                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(selected ? KardsTokens.accent() : KardsTokens.textSecondary)
                                .accessibilityLabel(selected ? "Sélectionné" : "Non sélectionné")
                        }
                        AsyncCachedImage(
                            urlString: item.imageURLString,
                            localFilename: item.localImageFilename,
                            fallbackText: item.name,
                            maxPointSize: 56
                        )
                        .frame(width: 40, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(KardsFont.cardTitle).foregroundStyle(KardsTokens.text).lineLimit(1)
                            Text("\(item.setName) · \(item.condition.code) · ×\(item.quantity)")
                                .font(KardsFont.caption).foregroundStyle(KardsTokens.textSecondary).lineLimit(1)
                            HStack(spacing: 6) {
                                Text(item.effectiveSalePriceUnit.formattedEUR())
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .font(.caption.bold().monospacedDigit()).foregroundStyle(KardsTokens.gain)
                                if item.isListedOnVinted {
                                    Text("Vinted").kardsFont(9, weight: .bold)
                                        .padding(.horizontal, 5).padding(.vertical, 1)
                                        .background(KardsTokens.info.opacity(0.2), in: Capsule()).foregroundStyle(KardsTokens.info)
                                }
                            }
                        }
                        Spacer()
                        // #13 1-tap Copy Vinted listing
                        Button {
                            UIPasteboard.general.string = QoLClipboardHelper.vintedListingText(for: item)
                            showQoLToast("Annonce Vinted copiée !")
                            Haptics.notification(.success)
                        } label: {
                            Image(systemName: "doc.on.clipboard")
                                .foregroundStyle(KardsTokens.accent())
                        }
                        .accessibilityLabel("Copier l'annonce")
                        .buttonStyle(.borderless)
                    }
                }
                .kardsRowActions(
                    primary: .init("Vendre", icon: "eurosign.circle.fill", tint: KardsTokens.gain) { sellingItem = item },
                    secondary: .init("Photo", icon: "camera.fill", tint: KardsTokens.info) { photoItem = item },
                    menu: stockRowMenu(item)
                )
            }
        }
            .listRowBackground(KardsListRowBackground())
        }
        .kardsListStyle()
        .listStyle(.plain)
    }

    func open(_ item: StockItem) {
        if isSelecting { viewModel.toggleLabelSelection(item.id) } else { selectedDetailItem = item }
    }

    func selectedItems(in items: [StockItem]) -> [StockItem] {
        items.filter { viewModel.selectedForLabels.contains($0.id) }
    }

    /// Bottom bar of the multi-selection: the same four actions whatever the display mode.
    func selectionBar(_ filtered: [StockItem]) -> some View {
        let count = selectedItems(in: filtered).count
        return VStack(spacing: KardsMetrics.s2) {
            HStack {
                Text(count == 0 ? "Touche les articles à sélectionner" : "\(count) sélectionné\(count > 1 ? "s" : "")")
                    .font(KardsFont.caption.bold()).foregroundStyle(KardsTokens.text)
                Spacer()
                Button(count == filtered.count ? "Tout désélectionner" : "Tout sélectionner") {
                    viewModel.selectedForLabels = count == filtered.count ? [] : Set(filtered.map(\.id))
                    Haptics.selection()
                }
                .font(KardsFont.caption.bold())
                .frame(minHeight: 44)
            }
            HStack(spacing: KardsMetrics.s2) {
                selectionButton("Vendre", icon: "eurosign", label: "Vendre la sélection") {
                    let chosen = selectedItems(in: filtered)
                    if chosen.count == 1 { sellingItem = chosen[0] } else { showLotComposer = true }
                }
                selectionButton("Étiquettes", icon: "qrcode", label: "Imprimer les étiquettes de la sélection") { showLabelPrinter = true }
                selectionButton("Ranger", icon: "tray.full", label: "Changer l'emplacement ou l'état de la sélection") { showBatchEdit = true }
                selectionButton("Supprimer", icon: "trash", label: "Supprimer la sélection", tint: KardsTokens.loss) { showBulkDeleteConfirm = true }
            }
            .disabled(count == 0)
            .opacity(count == 0 ? 0.45 : 1)
        }
        .padding(.horizontal, KardsMetrics.s4)
        .padding(.top, KardsMetrics.s2)
        .padding(.bottom, KardsMetrics.s2)
        .background(.ultraThinMaterial)
    }

    private func selectionButton(_ title: String, icon: String, label: String, tint: Color = KardsTokens.accent(),
                                 action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.body.weight(.semibold))
                Text(title).font(KardsFont.micro).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    func deleteSelection(_ filtered: [StockItem]) {
        let chosen = selectedItems(in: filtered)
        guard !chosen.isEmpty else { return }
        viewModel.selectedForLabels = []
        isSelecting = false
        KardsUndoableDelete.run(ids: chosen.map(\.id), hidden: $hiddenIDs,
                                message: "\(chosen.count) article\(chosen.count > 1 ? "s" : "") supprimé\(chosen.count > 1 ? "s" : "")",
                                container: container) {
            chosen.forEach(modelContext.delete)
            KardsPersistence.save(modelContext)
        }
    }

    func stockRowMenu(_ item: StockItem) -> [KardsRowAction] {
        func update(_ toast: String? = nil, _ change: () -> Void) {
            change()
            item.updatedAt = Date()
            KardsPersistence.save(modelContext)
            if let toast { showQoLToast(toast) }
        }
        return [
            .init("Ouvrir la fiche", icon: "doc.text.magnifyingglass") { selectedDetailItem = item },
            .init("Ajouter 1", icon: "plus.circle") { update { item.quantity += 1 } },
            .init("Retirer 1", icon: "minus.circle") { update { item.quantity = max(0, item.quantity - 1) } },
            .init(item.isPersonal ? "Passer en Pro" : "Passer en Perso", icon: "arrow.left.arrow.right") {
                update("\(item.name) → \(item.isPersonal ? "Pro" : "Perso")") { item.isPersonal.toggle() }
            },
            .init(item.isListedOnVinted ? "Retirer de Vinted" : "Marquer en ligne sur Vinted", icon: "tag") {
                update(item.isListedOnVinted ? "Retirée de Vinted" : "Marquée listée Vinted") { item.isListedOnVinted.toggle() }
            },
            .init("Copier l'annonce", icon: "doc.on.clipboard") {
                UIPasteboard.general.string = QoLClipboardHelper.vintedListingText(for: item)
                showQoLToast("Annonce Vinted copiée !")
            },
            .init("Supprimer", icon: "trash", isDestructive: true) { scheduleDelete(item) }
        ]
    }

    /// Bulk edit of the filtered items.
    func batchEditSheet(_ filtered: [StockItem]) -> some View {
        NavigationStack {
            Form {
                Group {
                Section("Cible : \(filtered.count) articles filtrés") {
                    TextField("Nouvel emplacement (ex: B1-P3)", text: $batchLocation)
                    Picker("Nouvel état", selection: $batchCondition) {
                        Text("Ne pas changer").tag(CardCondition?.none)
                        ForEach(CardCondition.allCases) { c in
                            Text(c.label).tag(CardCondition?.some(c))
                        }
                    }
                }
                Section("Actions rapides en masse") {
                    Button("Appliquer emplacement & état") {
                        let trimmed = batchLocation.trimmingCharacters(in: .whitespacesAndNewlines)
                        for item in filtered {
                            if !trimmed.isEmpty { item.storageLocation = trimmed }
                            if let cond = batchCondition { item.condition = cond }
                            item.updatedAt = Date()
                        }
                        KardsPersistence.save(modelContext)
                        Haptics.notification(.success)
                        showBatchEdit = false
                    }
                    .disabled(batchLocation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && batchCondition == nil)

                    Button("Basculer les articles en Pro (Revente)") {
                        for item in filtered {
                            item.isPersonal = false
                            item.updatedAt = Date()
                        }
                        KardsPersistence.save(modelContext)
                        Haptics.notification(.success)
                        showBatchEdit = false
                    }

                    Button("Basculer les articles en Perso (Collection PC)") {
                        for item in filtered {
                            item.isPersonal = true
                            item.updatedAt = Date()
                        }
                        KardsPersistence.save(modelContext)
                        Haptics.notification(.success)
                        showBatchEdit = false
                    }

                    ForEach([-10.0, 10.0], id: \.self) { pct in
                        Button("Prix de vente \(pct > 0 ? "+" : "")\(Int(pct)) %") {
                            for item in filtered where item.effectiveSalePriceUnit > 0 {
                                item.targetSalePriceUnit = (item.effectiveSalePriceUnit * (1 + pct / 100) * 100).rounded() / 100
                                item.isManualPriceOverride = true
                                item.updatedAt = Date()
                            }
                            KardsPersistence.save(modelContext)
                            Haptics.notification(.success)
                            showBatchEdit = false
                        }
                    }

                    Button("Arrondir tous les prix au .90 € psychologique") {
                        for item in filtered where item.effectiveSalePriceUnit > 0 {
                            item.targetSalePriceUnit = VintedScriptProvider.psychologicalPrice(from: item.effectiveSalePriceUnit)
                            item.isManualPriceOverride = true
                            item.updatedAt = Date()
                        }
                        KardsPersistence.save(modelContext)
                        Haptics.notification(.success)
                        showBatchEdit = false
                    }
                    Button("Baisser tous les prix de -10 %") {
                        for item in filtered where item.effectiveSalePriceUnit > 0 {
                            item.targetSalePriceUnit = max(1.0, (item.effectiveSalePriceUnit * 0.90 * 100).rounded() / 100)
                            item.isManualPriceOverride = true
                            item.updatedAt = Date()
                        }
                        KardsPersistence.save(modelContext)
                        Haptics.notification(.success)
                        showBatchEdit = false
                    }
                    Button("Basculer la sélection vers Pro (Revente)") {
                        for item in filtered {
                            item.isPersonal = false
                            item.updatedAt = Date()
                        }
                        KardsPersistence.save(modelContext)
                        Haptics.notification(.success)
                        showBatchEdit = false
                    }
                    Button("Basculer la sélection vers Perso (Collection PC)") {
                        for item in filtered {
                            item.isPersonal = true
                            item.updatedAt = Date()
                        }
                        KardsPersistence.save(modelContext)
                        Haptics.notification(.success)
                        showBatchEdit = false
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Modifier en masse")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { showBatchEdit = false } }
            }
        }
    }
}
