import SwiftUI
import SwiftData

struct StocksContainerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Query private var allItems: [StockItem]

    @State private var viewModel = StocksViewModel()
    @State private var showAddItem = false
    @State private var editingItem: StockItem?
    @State private var sellingItem: StockItem?
    @State private var showFreeSale = false
    @State private var vintedItem: StockItem?
    @State private var selectedDetailItem: StockItem?
    @State private var showFilters = false
    @State private var showDuplicates = false
    @State private var showBulkDiscount = false
    @State private var showOfferSimulator = false
    @State private var showLabelPrinter = false
    @State private var csvShareURL: URL?

    var body: some View {
        let filtered = viewModel.filteredItems(from: allItems)
        let duplicates = viewModel.duplicateGroups(from: allItems)

        NavigationStack {
            VStack(spacing: 10) {
                // Bucket pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        bucketPill(title: "Tout (\(allItems.filter { $0.quantity > 0 }.count))", bucket: nil)
                        ForEach(StockBucket.allCases) { bucket in
                            let count = allItems.filter { $0.stockBucket == bucket && $0.quantity > 0 }.count
                            bucketPill(title: "\(bucket.shortLabel) (\(count))", bucket: bucket)
                        }
                    }
                    .padding(.horizontal)
                }

                // Condition quick pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        conditionPill(title: "Tous états", condition: nil)
                        ForEach(CardCondition.allCases) { cond in
                            conditionPill(title: cond.code, condition: cond)
                        }
                    }
                    .padding(.horizontal)
                }

                // Action bar
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button {
                            showAddItem = true
                        } label: {
                            Label("Ajouter", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(PVTheme.accentPrimary)

                        Button {
                            showFreeSale = true
                        } label: {
                            Label("Vente libre", systemImage: "eurosign")
                        }
                        .buttonStyle(.bordered)

                        Button {
                            showBulkDiscount = true
                        } label: {
                            Label("Soldes", systemImage: "percent")
                        }
                        .buttonStyle(.bordered)

                        Button {
                            showOfferSimulator = true
                        } label: {
                            Label("Simuler offre", systemImage: "function")
                        }
                        .buttonStyle(.bordered)

                        if !duplicates.isEmpty {
                            Button {
                                showDuplicates = true
                            } label: {
                                Label("Doublons (\(duplicates.count))", systemImage: "doc.on.doc")
                            }
                            .buttonStyle(.bordered)
                            .tint(PVTheme.warning)
                        }

                        if !viewModel.selectedForLabels.isEmpty {
                            Button {
                                showLabelPrinter = true
                            } label: {
                                Label("Étiquettes (\(viewModel.selectedForLabels.count))", systemImage: "qrcode")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.purple)
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal)
                }

                if container.pricingService.isSyncing {
                    ProgressBanner(
                        title: "Mise à jour des cotes…",
                        progress: container.pricingService.progress,
                        detail: container.pricingService.statusDetail
                    )
                    .padding(.horizontal)
                }

                if filtered.isEmpty {
                    EmptyStateView(
                        title: "Aucun article trouvé",
                        message: "Ajoutez une carte manuellement ou utilisez le Scanner Vision.",
                        systemImage: "tray",
                        actionTitle: "Ajouter un article"
                    ) {
                        showAddItem = true
                    }
                } else {
                    ScrollView {
                        if viewModel.displayMode == .grid {
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 160), spacing: 10)],
                                spacing: 10
                            ) {
                                ForEach(filtered) { item in
                                    StockGridCell(
                                        item: item,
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
                                            modelContext.delete(item)
                                            try? modelContext.save()
                                        }
                                    )
                                    .onTapGesture { selectedDetailItem = item }
                                }
                            }
                            .padding(.horizontal)
                            .padding(.bottom, 20)
                        } else {
                            StockTableView(
                                items: filtered,
                                onSelect: { selectedDetailItem = $0 },
                                onSell: { sellingItem = $0 }
                            )
                            .padding(.horizontal)
                            .padding(.bottom, 20)
                        }
                    }
                }
            }
            .background(PVTheme.bgPrimary)
            .navigationTitle("Stocks")
            .searchable(text: $viewModel.searchText, prompt: "Dracaufeu, 151, B1-T12…")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        viewModel.displayMode = viewModel.displayMode == .grid ? .table : .grid
                        Haptics.selection()
                    } label: {
                        Image(systemName: viewModel.displayMode == .grid ? "tablecells" : "square.grid.2x2")
                    }

                    Button {
                        showFilters = true
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                    }

                    Menu {
                        Button("Actualiser toutes les cotes", systemImage: "arrow.clockwise") {
                            Task { _ = await container.pricingService.refreshAllQuotes(items: allItems, context: modelContext) }
                        }
                        Button("Exporter en CSV Excel FR", systemImage: "square.and.arrow.up") {
                            let csv = CSVExportManager.exportStockCSV(items: filtered)
                            csvShareURL = try? CSVExportManager.writeTemporaryFile(content: csv, filename: "PokeVault_Stocks.csv")
                        }
                        Button("Imprimer étiquettes QR", systemImage: "qrcode") {
                            showLabelPrinter = true
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .navigationDestination(item: $selectedDetailItem) { item in
                ItemDetailView(item: item)
            }
            .onChange(of: container.deepLinkedItemId) { _, newId in
                if let newId, let match = allItems.first(where: { $0.id == newId }) {
                    selectedDetailItem = match
                    container.deepLinkedItemId = nil
                }
            }
            .sheet(isPresented: $showAddItem) { EditItemSheet(existingItem: nil) }
            .sheet(item: $editingItem) { EditItemSheet(existingItem: $0) }
            .sheet(item: $sellingItem) { QuickSaleSheet(item: $0) }
            .sheet(isPresented: $showFreeSale) { QuickSaleSheet(item: nil) }
            .sheet(item: $vintedItem) { VintedBridgeView(item: $0) }
            .sheet(isPresented: $showFilters) { StockFilterSheet(viewModel: viewModel) }
            .sheet(isPresented: $showDuplicates) {
                DuplicatesMergerSheet(groups: duplicates) { group in
                    viewModel.mergeDuplicateGroup(group, context: modelContext)
                }
            }
            .sheet(isPresented: $showBulkDiscount) {
                BulkDiscountSheet(itemCount: filtered.count) { pct in
                    viewModel.applyDiscount(pct, to: filtered, context: modelContext)
                }
            }
            .sheet(isPresented: $showOfferSimulator) { OfferSimulatorView() }
            .sheet(isPresented: $showLabelPrinter) {
                let targetItems = viewModel.selectedForLabels.isEmpty
                    ? filtered
                    : allItems.filter { viewModel.selectedForLabels.contains($0.id) }
                LabelPrinterView(items: targetItems)
            }
            .sheet(item: Binding(
                get: { csvShareURL.map { ShareableURL(url: $0) } },
                set: { if $0 == nil { csvShareURL = nil } }
            )) { item in
                ShareSheet(activityItems: [item.url])
            }
        }
    }

    private func bucketPill(title: String, bucket: StockBucket?) -> some View {
        let isSelected = viewModel.selectedBucket == bucket
        return Button {
            viewModel.selectedBucket = bucket
            Haptics.selection()
        } label: {
            Text(title)
                .font(PVTypography.caption)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .foregroundStyle(isSelected ? .white : PVTheme.textPrimary)
                .background(isSelected ? PVTheme.accentPrimary : PVTheme.bgSurface)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(PVTheme.borderSubtle, lineWidth: isSelected ? 0 : 1))
        }
        .buttonStyle(.plain)
    }

    private func conditionPill(title: String, condition: CardCondition?) -> some View {
        let isSelected = viewModel.selectedCondition == condition
        return Button {
            viewModel.selectedCondition = condition
            Haptics.selection()
        } label: {
            Text(title)
                .font(PVTypography.micro)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .foregroundStyle(isSelected ? .white : PVTheme.textSecondary)
                .background(isSelected ? PVTheme.accentPrimary : PVTheme.bgElevated)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func duplicate(_ item: StockItem) {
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
