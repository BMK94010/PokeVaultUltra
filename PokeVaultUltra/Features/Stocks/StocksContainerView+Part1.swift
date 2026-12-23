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

    /// Deletes after 5 s unless « Annuler » is tapped; a newer delete request confirms the previous one now.
    func scheduleDelete(_ item: StockItem) {
        if let previous = pendingDeleteItem, previous.id != item.id {
            commitDelete(previous)
        }
        KardsMotion.animate { pendingDeleteItem = item }
        Haptics.notification(.warning)
        let itemId = item.id
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(5))
            guard let pending = pendingDeleteItem, pending.id == itemId else { return }
            commitDelete(pending)
        }
    }

    func commitDelete(_ item: StockItem) {
        KardsMotion.animate(KardsMotion.snappy) {
            if pendingDeleteItem?.id == item.id { pendingDeleteItem = nil }
            modelContext.delete(item)
            do {
                try modelContext.save()
            } catch {
                showQoLToast("Suppression non enregistrée : \(error.localizedDescription)")
            }
        }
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
        case .overpaid:
            filtered = items.filter { $0.marketQuoteUnit > 0 && $0.purchasePriceUnit > $0.marketQuoteUnit }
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
        case .marginDesc:
            func ratio(_ item: StockItem) -> Double {
                item.purchasePriceUnit > 0 ? (item.effectiveSalePriceUnit - item.purchasePriceUnit) / item.purchasePriceUnit : -.infinity
            }
            return filtered.sorted { ratio($0) > ratio($1) }
        case .oldest:
            return filtered.sorted { $0.createdAt < $1.createdAt }
        case .sealedType:
            return filtered.sorted { ($0.sealedCategoryRaw ?? "~", $0.name) < ($1.sealedCategoryRaw ?? "~", $1.name) }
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
                ForEach(StockBucket.activeCases) { bucket in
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

    /// Universe switch, item count, FR/JP split and total value of what is displayed.
    func stockHeader(filtered: [StockItem]) -> some View {
        let count = filtered.reduce(0) { $0 + $1.quantity }
        let value = filtered.reduce(0) { $0 + $1.totalMarketValue }
        let profit = filtered.reduce(0) { $0 + $1.unrealizedProfitTotal }
        let frCount = filtered.filter { $0.language == .fr }.reduce(0) { $0 + $1.quantity }
        let jpCount = filtered.filter { $0.language == .jp }.reduce(0) { $0 + $1.quantity }

        return VStack(alignment: .leading, spacing: 10) {
            WorkspaceScopeBar()

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(value.formattedEUR())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(KardsTokens.text)
                        .contentTransition(.numericText())
                    HStack(spacing: 8) {
                        Text("\(count) article\(count > 1 ? "s" : "")")
                            .kardsFont(12, weight: .medium)
                            .foregroundStyle(KardsTokens.textSecondary)
                        if frCount > 0 {
                            Text("FR \(frCount)")
                                .kardsFont(10, weight: .bold, design: .rounded)
                                .foregroundStyle(KardsTokens.accent())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(KardsTokens.accent().opacity(0.14), in: Capsule())
                        }
                        if jpCount > 0 {
                            Text("JP \(jpCount)")
                                .kardsFont(10, weight: .bold, design: .rounded)
                                .foregroundStyle(KardsTokens.info)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(KardsTokens.info.opacity(0.14), in: Capsule())
                        }
                    }
                }
                Spacer(minLength: 6)
                if profit != 0 {
                    let isPos = profit > 0
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(profit.formattedSignedEUR())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(isPos ? KardsTokens.gain : KardsTokens.loss)
                        Text("plus-value")
                            .kardsFont(10, weight: .medium)
                            .foregroundStyle(KardsTokens.textSecondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background((isPos ? KardsTokens.gain : KardsTokens.loss).opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .kardsCard(padding: 0)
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
            KardsPersistence.save(modelContext)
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
        KardsPersistence.save(modelContext)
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
