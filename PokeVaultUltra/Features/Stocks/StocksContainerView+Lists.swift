import UIKit
import SwiftUI
import SwiftData

extension StocksContainerView {
    /// List mode with swipe actions on each row.
    func swipeList(_ filtered: [StockItem]) -> some View {
        List {
            Group {
            ForEach(filtered) { item in
                Button { selectedDetailItem = item } label: {
                    HStack(spacing: 10) {
                        AsyncCachedImage(
                            urlString: item.imageURLString,
                            localFilename: item.localImageFilename,
                            fallbackText: item.name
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
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button {
                        sellingItem = item
                    } label: { Label("Vendre", systemImage: "eurosign.circle.fill") }
                    .tint(KardsTokens.gain)

                    Button {
                        item.quantity += 1
                        item.updatedAt = Date()
                        KardsPersistence.save(modelContext)
                        Haptics.selection()
                    } label: { Label("+1", systemImage: "plus.circle.fill") }
                    .tint(KardsTokens.accent())

                    Button {
                        item.quantity = max(0, item.quantity - 1)
                        item.updatedAt = Date()
                        KardsPersistence.save(modelContext)
                        Haptics.selection()
                    } label: { Label("-1", systemImage: "minus.circle.fill") }
                    .tint(KardsTokens.warning)
                }
                .swipeActions(edge: .leading, allowsFullSwipe: false) {
                    Button {
                        item.isPersonal.toggle()
                        item.updatedAt = Date()
                        KardsPersistence.save(modelContext)
                        showQoLToast("\(item.name) → \(item.isPersonal ? "Perso" : "Pro")")
                        Haptics.selection()
                    } label: { Label(item.isPersonal ? "Pro" : "Perso", systemImage: "arrow.left.arrow.right") }
                    .tint(KardsTokens.info)

                    Button {
                        photoItem = item
                    } label: { Label("Photo", systemImage: "camera.fill") }
                    .tint(KardsTokens.info)

                    Button {
                        item.isListedOnVinted.toggle()
                        item.updatedAt = Date()
                        KardsPersistence.save(modelContext)
                        showQoLToast(item.isListedOnVinted ? "Marquée listée Vinted" : "Retirée de Vinted")
                        Haptics.selection()
                    } label: { Label("Vinted", systemImage: "tag.fill") }
                    .tint(KardsTokens.info)
                }
            }
        }
            .listRowBackground(KardsTokens.surface)
        }
        .kardsListStyle()
        .listStyle(.plain)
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
                .listRowBackground(KardsTokens.surface)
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
