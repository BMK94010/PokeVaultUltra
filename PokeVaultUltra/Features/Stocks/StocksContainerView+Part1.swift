import UIKit
import SwiftUI
import SwiftData

extension StocksContainerView {
    func computeBucketCounts(from items: [StockItem]) -> (total: Int, byBucket: [StockBucket: Int]) {
        var total = 0
        var counts: [StockBucket: Int] = [:]
        for item in items where item.quantity > 0 {
            total += 1
            counts[item.stockBucket, default: 0] += 1
        }
        return (total, counts)
    }

    func showQoLToast(_ message: String) {
        KardsMotion.animate { qolToast = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            if qolToast == message {
                KardsMotion.animate { qolToast = nil }
            }
        }
    }

    func applyQuickFilterAndSort(_ items: [StockItem]) -> [StockItem] {
        let now = Date()
        let filtered: [StockItem]
        switch quickFilter {
        case .none:
            filtered = items
        case .noPhoto:
            filtered = items.filter { ($0.localImageFilename ?? "").isEmpty && ($0.imageURLString ?? "").isEmpty }
        case .notListedVinted:
            filtered = items.filter { !$0.isListedOnVinted && $0.quantity > 0 }
        case .over20:
            filtered = items.filter { $0.effectiveValuationUnit >= 20 }
        case .duplicates:
            filtered = items.filter { $0.quantity >= 2 }
        case .dormant30d:
            filtered = items.filter { (Calendar.current.dateComponents([.day], from: $0.createdAt, to: now).day ?? 0) >= 30 }
        }

        switch quickSort {
        case .valueDesc:
            return filtered.sorted { ($0.effectiveValuationUnit * Double($0.quantity)) > ($1.effectiveValuationUnit * Double($1.quantity)) }
        case .profitDesc:
            return filtered.sorted { $0.unrealizedProfitTotal > $1.unrealizedProfitTotal }
        case .pruDesc:
            return filtered.sorted { $0.purchasePriceUnit > $1.purchasePriceUnit }
        case .recent:
            return filtered.sorted { $0.createdAt > $1.createdAt }
        case .number:
            return filtered.sorted { ($0.cardNumber ?? "9999") < ($1.cardNumber ?? "9999") }
        }
    }

    @ViewBuilder
    func filterRows(bucketCounts: (total: Int, byBucket: [StockBucket: Int]), duplicateCount: Int) -> some View {
        bucketRow(bucketCounts: bucketCounts)
        sortAndFilterRow(duplicateCount: duplicateCount)
    }

    func bucketRow(bucketCounts: (total: Int, byBucket: [StockBucket: Int])) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: KardsMetrics.s2) {
                bucketPill(title: "Tout", count: bucketCounts.total, bucket: nil)
                ForEach(StockBucket.allCases) { bucket in
                    bucketPill(
                        title: bucket.shortLabel,
                        count: bucketCounts.byBucket[bucket, default: 0],
                        bucket: bucket
                    )
                }
            }
            .padding(.horizontal, KardsMetrics.s5)
        }
    }

    func sortAndFilterRow(duplicateCount: Int) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: KardsMetrics.s2) {
                Menu {
                    ForEach(StockQuickSort.allCases) { sort in
                        Button {
                            quickSort = sort
                            Haptics.selection()
                        } label: {
                            Label(sort.rawValue, systemImage: quickSort == sort ? "checkmark" : "")
                        }
                    }
                } label: {
                    KardsChip(quickSort.rawValue, icon: "arrow.up.arrow.down")
                }
                .accessibilityLabel("Tri : \(quickSort.rawValue)")

                Menu {
                    Button {
                        viewModel.selectedCondition = nil
                    } label: {
                        Label("Tous les états", systemImage: viewModel.selectedCondition == nil ? "checkmark" : "")
                    }
                    Divider()
                    ForEach(CardCondition.allCases) { condition in
                        Button {
                            viewModel.selectedCondition = condition
                        } label: {
                            Label(condition.code, systemImage: viewModel.selectedCondition == condition ? "checkmark" : "")
                        }
                    }
                } label: {
                    KardsChip(viewModel.selectedCondition?.code ?? "État", icon: "chevron.down",
                              tint: viewModel.selectedCondition == nil ? nil : KardsTokens.accent())
                }
                .accessibilityLabel("Filtrer par état")

                ForEach(StockQuickFilter.allCases.filter { $0 != .none }) { filter in
                    KardsChip(filter.rawValue, isSelected: quickFilter == filter) {
                        KardsMotion.animate(KardsMotion.quick) {
                            quickFilter = quickFilter == filter ? .none : filter
                        }
                    }
                }

                if duplicateCount > 0 {
                    KardsChip("Doublons (\(duplicateCount))", icon: "doc.on.doc", tint: KardsTokens.warning) {
                        showDuplicates = true
                    }
                }
                if !viewModel.selectedForLabels.isEmpty {
                    KardsChip("Étiquettes (\(viewModel.selectedForLabels.count))", icon: "qrcode", tint: KardsTokens.info) {
                        showLabelPrinter = true
                    }
                }
            }
            .padding(.horizontal, KardsMetrics.s5)
        }
    }

    func bucketPill(title: String, count: Int, bucket: StockBucket?) -> some View {
        KardsChip("\(title) \(count)", isSelected: viewModel.selectedBucket == bucket) {
            KardsMotion.animate(KardsMotion.quick) { viewModel.selectedBucket = bucket }
        }
    }

    /// Universe switch, item count and total value of what is displayed.
    func stockHeader(filtered: [StockItem]) -> some View {
        let count = filtered.reduce(0) { $0 + $1.quantity }
        let value = filtered.reduce(0) { $0 + $1.totalMarketValue }
        return VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            WorkspaceScopeBar()
            HStack(alignment: .firstTextBaseline, spacing: KardsMetrics.s2) {
                Text(value.formattedEUR())
                    .kardsText(.amountL)
                    .foregroundStyle(KardsTokens.text)
                    .contentTransition(.numericText())
                    .currencyStyle()
                Text("· \(count) article\(count > 1 ? "s" : "")")
                    .kardsText(.callout)
                    .foregroundStyle(KardsTokens.textSecondary)
            }
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, KardsMetrics.s5)
    }

    func clearInventory(scope: WorkspaceScope) {
        let targets = allItems.filter { scope.matches(isPersonal: $0.isPersonal) }
        let count = targets.count
        guard count > 0 else {
            showQoLToast("Aucun article à supprimer.")
            return
        }
        KardsMotion.animate(KardsMotion.standard) {
            for item in targets {
                modelContext.delete(item)
            }
            try? modelContext.save()
        }
        Haptics.notification(.warning)
        showQoLToast("\(count) article(s) supprimé(s) ✓")
    }

    func duplicate(_ item: StockItem) {
        let copy = StockItem(
            stockBucket: item.stockBucket,
            itemType: item.itemType,
            apiCardId: item.apiCardId,
            eanCode: item.eanCode,
            name: item.name,
            setId: item.setId,
            setName: item.setName,
            cardNumber: item.cardNumber,
            rarity: item.rarity,
            imageURLString: item.imageURLString,
            language: item.language,
            condition: item.condition,
            variant: item.variant,
            sealedCategory: item.sealedCategory,
            storageLocation: item.storageLocation,
            quantity: 1,
            purchasePriceUnit: item.purchasePriceUnit,
            targetSalePriceUnit: item.targetSalePriceUnit,
            marketQuoteUnit: item.marketQuoteUnit,
            notes: item.notes
        )
        modelContext.insert(copy)
        try? modelContext.save()
        Haptics.notification(.success)
    }
}

enum PinchZoomColumnMath {
    nonisolated static func nextColumnCount(current: Int, magnification: CGFloat) -> Int {
        if magnification > 1.18 {
            return max(1, current - 1)
        } else if magnification < 0.84 {
            return min(4, current + 1)
        }
        return min(max(current, 1), 4)
    }
}

struct ShareableURL: Identifiable {
    let id = UUID()
    let url: URL
}

struct ShareSheet: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
