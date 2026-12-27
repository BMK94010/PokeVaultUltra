import SwiftUI
import SwiftData

/// Combines the Vinted Re-Listing Queue (> 21 days unsold) and the Physical Pick-List sorted by location.
struct ReListingAndPickListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Query(sort: \StockItem.createdAt, order: .forward) private var items: [StockItem]

    @State private var subTab: Int = 0
    @State private var vintedTarget: StockItem?
    @State private var pickedIDs: Set<UUID> = []

    private struct PickListGroup: Identifiable {
        let id: String
        let location: String
        let items: [StockItem]
    }

    private var scopedItems: [StockItem] {
        items.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) }
    }

    private var staleVintedItems: [StockItem] {
        VintedDressingStats.staleItems(items: items, workspace: container.activeWorkspace, thresholdDays: 21)
    }

    private var pickListGroups: [PickListGroup] {
        let active: [StockItem] = scopedItems.filter { item in
            item.quantity > 0 && (item.isListedOnVinted || item.isListedInShop)
        }
        let grouped = Dictionary(grouping: active) { item -> String in
            let loc = item.storageLocation.trimmingCharacters(in: .whitespacesAndNewlines)
            return loc.isEmpty ? "Sans emplacement (\(item.stockBucket.shortLabel))" : loc
        }
        return grouped
            .map { key, value in
                PickListGroup(id: key, location: key, items: value.sorted { $0.name < $1.name })
            }
            .sorted { $0.location < $1.location }
    }

    var body: some View {
        VStack(spacing: 10) {
            KardsSegmented(items: ReListingTab.allCases,
                           selection: Binding(get: { ReListingTab(rawValue: subTab) ?? .relist }, set: { subTab = $0.rawValue })) {
                $0 == .relist ? "À relancer · \(staleVintedItems.count)" : "À ramasser"
            }
            .padding(.horizontal, KardsMetrics.s5)

            if subTab == 0 {
                reListingContent
            } else {
                pickListContent
            }
        }
        .sheet(item: $vintedTarget) { VintedBridgeView(item: $0) }
    }

    @ViewBuilder
    private var reListingContent: some View {
        if staleVintedItems.isEmpty {
            EmptyStateView(
                title: "Rien à relancer",
                message: "Les annonces de plus de 21 jours arrivent ici, avec une baisse de 10 % proposée.",
                systemImage: "arrow.clockwise.circle"
            )
        } else {
            List {
                Group {
                ForEach(staleVintedItems) { item in
                    reListingRow(for: item)
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .listStyle(.plain)
        }
    }

    private func reListingRow(for item: StockItem) -> some View {
        HStack(spacing: 10) {
            AsyncCachedImage(
                urlString: item.imageURLString,
                localFilename: item.localImageFilename,
                fallbackText: item.name,
                maxPointSize: 56
            )
            .frame(width: 40, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS))

            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(KardsFont.cardTitle)
                    .lineLimit(1)
                Text("\(item.setName) · \(item.condition.code) · \(item.effectiveSalePriceUnit.formattedEUR())")
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .font(KardsFont.caption)
                    .foregroundStyle(KardsTokens.textSecondary)
            }

            Spacer()

            Button("-10%") {
                applyTenPercentDiscount(to: item)
            }
            .buttonStyle(KardsQuietStyle())
            .controlSize(.small)

            Button {
                vintedTarget = item
            } label: {
                Image(systemName: "safari.fill")
            }
            .accessibilityLabel("Ouvrir dans le navigateur")
            .buttonStyle(KardsProminentStyle())
            .tint(KardsTokens.info)
            .controlSize(.small)
        }
    }

    private func applyTenPercentDiscount(to item: StockItem) {
        let base = item.effectiveSalePriceUnit
        guard base > 1 else { return }
        item.targetSalePriceUnit = VintedScriptProvider.psychologicalPrice(from: base * 0.90)
        item.isManualPriceOverride = true
        item.updatedAt = Date()
        KardsPersistence.save(modelContext)
        Haptics.notification(.success)
    }

    @ViewBuilder
    private var pickListContent: some View {
        if pickListGroups.isEmpty {
            EmptyStateView(
                title: "Rien à ramasser",
                message: "Les cartes en vente sont regroupées ici par classeur ou boîte pour préparer tes colis.",
                systemImage: "checklist"
            )
        } else {
            List {
                Group {
                ForEach(pickListGroups) { group in
                    Section(group.location) {
                        ForEach(group.items) { item in
                            pickListRow(for: item)
                        }
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .listStyle(.insetGrouped)
        }
    }

    private func pickListRow(for item: StockItem) -> some View {
        let isPicked = pickedIDs.contains(item.id)
        return Button {
            if isPicked {
                pickedIDs.remove(item.id)
            } else {
                pickedIDs.insert(item.id)
            }
            Haptics.selection()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isPicked ? KardsTokens.gain : KardsTokens.textSecondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(KardsFont.cardTitle)
                        .strikethrough(isPicked)
                        .foregroundStyle(isPicked ? KardsTokens.textSecondary : KardsTokens.text)
                    Text("\(item.setName) · Qté \(item.quantity) · \(item.condition.code)")
                        .font(KardsFont.caption)
                        .foregroundStyle(KardsTokens.textSecondary)
                }
                Spacer()
                Text(item.effectiveSalePriceUnit.formattedEUR())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .font(KardsFont.caption.weight(.semibold))
                    .foregroundStyle(KardsTokens.accent())
            }
        }
    }
}

private enum ReListingTab: Int, CaseIterable, Identifiable {
    case relist, pick
    var id: Int { rawValue }
}
