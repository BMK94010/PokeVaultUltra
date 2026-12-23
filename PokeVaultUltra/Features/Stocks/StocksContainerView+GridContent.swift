import SwiftUI
import SwiftData

extension StocksContainerView {
    @ViewBuilder
    func stockGridOrTable(_ filtered: [StockItem]) -> some View {
        ScrollView {
            if viewModel.displayMode == .grid {
                let activeCols = useCompact3x3Grid ? 3 : gridColumnsCount
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: activeCols >= 3 ? KardsMetrics.s3 : KardsMetrics.s4), count: activeCols),
                    spacing: activeCols >= 3 ? KardsMetrics.s4 : KardsMetrics.s5
                ) {
                    ForEach(filtered) { item in
                        StockGridCell(
                            item: item,
                            isCompact: activeCols >= 3,
                            isSelectedForLabel: viewModel.selectedForLabels.contains(item.id),
                            onToggleLabel: { viewModel.toggleLabelSelection(item.id) },
                            onIncrement: {
                                item.quantity += 1
                                try? modelContext.save()
                                Haptics.selection()
                            },
                            onDecrement: {
                                item.quantity = max(0, item.quantity - 1)
                                try? modelContext.save()
                                Haptics.selection()
                            },
                            onSell: { sellingItem = item },
                            onEdit: { editingItem = item },
                            onVinted: { vintedItem = item },
                            onAlignQuote: {
                                if item.marketQuoteUnit > 0 {
                                    item.targetSalePriceUnit = item.marketQuoteUnit
                                    try? modelContext.save()
                                    Haptics.notification(.success)
                                }
                            },
                            onDuplicate: { duplicate(item) },
                            onDelete: {
                                KardsMotion.animate(KardsMotion.snappy) {
                                    modelContext.delete(item)
                                    try? modelContext.save()
                                }
                            }
                        )
                        .contentShape(Rectangle())
                        .onTapGesture { selectedDetailItem = item }
                    }
                }
                .gesture(
                    MagnificationGesture()
                        .onEnded { scale in
                            let next = PinchZoomColumnMath.nextColumnCount(current: gridColumnsCount, magnification: scale)
                            if next != gridColumnsCount {
                                KardsMotion.animate(KardsMotion.standard) {
                                    useCompact3x3Grid = (next == 3)
                                    gridColumnsCount = next
                                }
                                Haptics.selection()
                            }
                        }
                )
                .padding(.horizontal, KardsMetrics.s5)
                .padding(.top, KardsMetrics.s1)
                .padding(.bottom, KardsMetrics.dockClearance)
            } else {
                StockTableView(
                    items: filtered,
                    onSelect: { selectedDetailItem = $0 },
                    onSell: { sellingItem = $0 }
                )
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .refreshable {
            _ = await container.pricingService.refreshAllQuotes(items: allItems, context: modelContext)
            Haptics.notification(.success)
        }
    }
}
