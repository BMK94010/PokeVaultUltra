import SwiftUI
import SwiftData

/// Combines the Vinted Re-Listing Queue (> 21 days unsold) and the Physical Pick-List sorted by location.
struct ReListingAndPickListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \StockItem.createdAt, order: .forward) private var items: [StockItem]

    @State private var subTab: Int = 0
    @State private var vintedTarget: StockItem?
    @State private var pickedIDs: Set<UUID> = []

    private var staleVintedItems: [StockItem] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -21, to: Date()) ?? Date()
        return items.filter {
            $0.quantity > 0 && $0.createdAt <= cutoff
        }
    }

    private var pickListGroups: [(location: String, items: [StockItem])] {
        let active: [StockItem] = items.filter { item in
            item.quantity > 0 && (item.isListedOnVinted || item.isListedInShop)
        }
        let grouped = Dictionary(grouping: active) { item -> String in
            let loc = item.storageLocation.trimmingCharacters(in: .whitespacesAndNewlines)
            return loc.isEmpty ? "Sans emplacement (\(item.stockBucket.shortLabel))" : loc
        }
        return grouped
            .map { (location: $0.key, items: $0.value.sorted { $0.name < $1.name }) }
            .sorted { $0.location < $1.location }
    }

    var body: some View {
        VStack(spacing: 10) {
            Picker("Vue", selection: $subTab) {
                Text("Re-Listing >21j (\(staleVintedItems.count))").tag(0)
                Text("Pick-List Ramassage").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)

            if subTab == 0 {
                reListingContent
            } else {
                pickListContent
            }
        }
        .sheet(item: $vintedTarget) { VintedBridgeView(item: $0) }
    }

    private var reListingContent: some View {
        Group {
            if staleVintedItems.isEmpty {
                EmptyStateView(
                    title: "Aucune annonce stagnante",
                    message: "Les cartes en stock depuis plus de 21 jours apparaîtront ici pour relance Vinted (-10 % + re-publication).",
                    systemImage: "arrow.clockwise.circle"
                )
            } else {
                List {
                    ForEach(staleVintedItems) { item in
                        HStack(spacing: 10) {
                            AsyncCachedImage(urlString: item.imageURLString, localFilename: item.localImageFilename, fallbackText: item.name)
                                .frame(width: 40, height: 56)
                                .clipShape(RoundedRectangle(cornerRadius: 6))

                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name)
                                    .font(PVTypography.bodyBold)
                                    .lineLimit(1)
                                Text("\(item.setName) · \(item.condition.code) · \(item.effectiveSalePriceUnit.formattedEUR())")
                                    .font(PVTypography.caption)
                                    .foregroundStyle(PVTheme.textSecondary)
                            }

                            Spacer()

                            Button("-10%") {
                                let base = item.effectiveSalePriceUnit
                                if base > 1 {
                                    item.targetSalePriceUnit = VintedScriptProvider.psychologicalPrice(from: base * 0.90)
                                    item.isManualPriceOverride = true
                                    item.updatedAt = Date()
                                    try? modelContext.save()
                                    Haptics.notification(.success)
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button {
                                vintedTarget = item
                            } label: {
                                Image(systemName: "safari.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.teal)
                            .controlSize(.small)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private var pickListContent: some View {
        Group {
            if pickListGroups.isEmpty {
                EmptyStateView(
                    title: "Pick-List vide",
                    message: "Les cartes en vente Vinted ou marquées en favori seront regroupées ici par classeur / boîte pour préparer tes colis.",
                    systemImage: "checklist"
                )
            } else {
                List {
                    ForEach(pickListGroups, id: \.location) { group in
                        Section(group.location) {
                            ForEach(group.items) { item in
                                let isPicked = pickedIDs.contains(item.id)
                                Button {
                                    if isPicked { pickedIDs.remove(item.id) } else { pickedIDs.insert(item.id) }
                                    Haptics.selection()
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(isPicked ? PVTheme.positive : PVTheme.textSecondary)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.name)
                                                .font(PVTypography.bodyBold)
                                                .strikethrough(isPicked)
                                                .foregroundStyle(isPicked ? PVTheme.textSecondary : PVTheme.textPrimary)
                                            Text("\(item.setName) · Qté \(item.quantity) · \(item.condition.code)")
                                                .font(PVTypography.caption)
                                                .foregroundStyle(PVTheme.textSecondary)
                                        }
                                        Spacer()
                                        Text(item.effectiveSalePriceUnit.formattedEUR())
                                            .font(PVTypography.caption.weight(.semibold))
                                            .foregroundStyle(PVTheme.accentSecondary)
                                    }
                                }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
    }
}
