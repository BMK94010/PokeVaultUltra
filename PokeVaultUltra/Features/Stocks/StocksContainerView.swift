import SwiftUI
import SwiftData

struct StocksContainerView: View {
    @Environment(\.modelContext) var modelContext
    @Environment(AppContainer.self) var container
    @Query var allItems: [StockItem]
    @State var viewModel = StocksViewModel()
    @State var gridColumnsCount: Int = 2
    @State var showAddItem = false
    @State var editingItem: StockItem?
    @State var sellingItem: StockItem?
    @State var showFreeSale = false
    @State var vintedItem: StockItem?
    @State var selectedDetailItem: StockItem?
    @State var showFilters = false
    @State var showDuplicates = false
    @State var showBulkDiscount = false
    @State var showBatchEdit = false
    @State var batchLocation = ""
    @State var batchCondition: CardCondition? = nil
    @State var showOfferSimulator = false
    @State var showLabelPrinter = false
    @State var csvShareURL: URL?
    @State var quickFilter: StockQuickFilter = .none
    @State var quickSort: StockQuickSort = .valueDesc
    @AppStorage("kards.stock.compactGrid") var useCompact3x3Grid = false
    @AppStorage("kards.stock.listMode") var useSwipeListMode = false
    @State var show3DBinder = false
    @State var photoItem: StockItem?
    @State var showClearInventoryConfirm = false
    @State var qolToast: String?
    @State var visibleLimit = 500
    @State var pendingDeleteItem: StockItem?
    enum StockQuickFilter: String, CaseIterable, Identifiable {
        case none = "Tous"
        case noPhoto = "Sans photo"
        case notListedVinted = "Non Vinted"
        case over20 = "> 20 €"
        case duplicates = "×2+"
        case dormant30d = "Dormantes 30j"
        case overpaid = "Achat > cote"
        var id: String { rawValue }
    }

    enum StockQuickSort: String, CaseIterable, Identifiable {
        case valueDesc = "Valeur ↓"
        case profitDesc = "Plus-value ↓"
        case pruDesc = "PRU ↓"
        case recent = "Récentes"
        case number = "Numéro"
        case marginDesc = "Marge % ↓"
        case oldest = "Plus ancien"
        var id: String { rawValue }
    }

    var body: some View {
        let workspaceItems = allItems.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) }
        let baseFiltered = viewModel.filteredItems(from: workspaceItems)
        let filtered = applyQuickFilterAndSort(baseFiltered)
        let bucketCounts = computeBucketCounts(from: workspaceItems)
        let duplicates = viewModel.duplicateGroups(from: workspaceItems)

        NavigationStack {
            VStack(spacing: KardsMetrics.s3) {
                stockHeader(filtered: filtered)

                filterRows(bucketCounts: bucketCounts, duplicateCount: duplicates.count)

                if let qolToast {
                    Text(qolToast)
                        .font(KardsFont.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(KardsTokens.gain.opacity(0.18), in: Capsule())
                        .foregroundStyle(KardsTokens.gain)
                }

                if let pendingDeleteItem {
                    HStack(spacing: 12) {
                        Text("Suppression de \(pendingDeleteItem.name) dans 5 s")
                            .font(KardsFont.caption.bold())
                            .lineLimit(1)
                        Button("Annuler") {
                            KardsMotion.animate { self.pendingDeleteItem = nil }
                            Haptics.selection()
                        }
                        .font(KardsFont.caption.bold())
                        .frame(minHeight: 44)
                        .accessibilityLabel("Annuler la suppression de \(pendingDeleteItem.name)")
                    }
                    .padding(.horizontal, 12)
                    .background(KardsTokens.loss.opacity(0.18), in: Capsule())
                    .foregroundStyle(KardsTokens.loss)
                }

                if container.pricingService.isSyncing {
                    ProgressBanner(
                        title: "Mise à jour des cotes…",
                        progress: container.pricingService.progress,
                        detail: container.pricingService.statusDetail
                    )
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                if filtered.isEmpty {
                    EmptyStateView(
                        title: "Rien à afficher",
                        message: "Aucun article ne correspond. Change les filtres ou ajoute une carte.",
                        systemImage: "tray",
                        actionTitle: "Ajouter au stock"
                    ) {
                        showAddItem = true
                    }
                } else if useSwipeListMode {
                    // #7 Native Swipe List Mode (+1/-1, Sell, Pro/Perso, Photo Live, 1-tap Copy Vinted, Listed toggle)
                    swipeList(filtered)
                } else {
                    ScrollView {
                        if viewModel.displayMode == .grid {
                            let activeCols = useCompact3x3Grid ? 3 : gridColumnsCount
                            LazyVGrid(
                                columns: Array(repeating: GridItem(.flexible(), spacing: activeCols >= 3 ? KardsMetrics.s3 : KardsMetrics.s4), count: activeCols),
                                spacing: activeCols >= 3 ? KardsMetrics.s4 : KardsMetrics.s5
                            ) {
                                ForEach(filtered.prefix(visibleLimit)) { item in
                                    StockGridCell(
                                        item: item,
                                        isCompact: activeCols >= 3,
                                        isSelectedForLabel: viewModel.selectedForLabels.contains(item.id),
                                        onToggleLabel: { viewModel.toggleLabelSelection(item.id) },
                                        onIncrement: {
                                            item.quantity += 1
                                            KardsPersistence.save(modelContext)
                                            Haptics.selection()
                                        },
                                        onDecrement: {
                                            item.quantity = max(0, item.quantity - 1)
                                            KardsPersistence.save(modelContext)
                                            Haptics.selection()
                                        },
                                        onSell: { sellingItem = item },
                                        onEdit: { editingItem = item },
                                        onVinted: { vintedItem = item },
                                        onAlignQuote: {
                                            if item.marketQuoteUnit > 0 {
                                                item.targetSalePriceUnit = item.marketQuoteUnit
                                                KardsPersistence.save(modelContext)
                                                Haptics.notification(.success)
                                            }
                                        },
                                        onDuplicate: { duplicate(item) },
                                        onDelete: { scheduleDelete(item) }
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
                            .padding(.bottom, filtered.count > visibleLimit ? 0 : KardsMetrics.dockClearance)
                            if filtered.count > visibleLimit {
                                Button("Afficher 500 de plus (\(visibleLimit) / \(filtered.count))") {
                                    visibleLimit += 500
                                }
                                .buttonStyle(KardsQuietStyle())
                                .frame(minHeight: 44)
                                .padding(.bottom, KardsMetrics.dockClearance)
                                .accessibilityLabel("Afficher 500 cartes de plus")
                            }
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
            .overlay(alignment: .bottomTrailing) { scanFab }
            .background(KardsTokens.canvas.ignoresSafeArea())
            .navigationTitle(container.activeWorkspace == .perso ? "Collection" : "Stock")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $viewModel.searchText, prompt: "Dracaufeu, 151, B1-T12…")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Button("Grille", systemImage: "square.grid.2x2") {
                            viewModel.displayMode = .grid
                            useSwipeListMode = false
                            useCompact3x3Grid = false
                        }
                        Button("Grille dense", systemImage: "square.grid.3x3") {
                            viewModel.displayMode = .grid
                            useSwipeListMode = false
                            useCompact3x3Grid = true
                        }
                        Button("Liste", systemImage: "list.bullet.rectangle") {
                            useSwipeListMode = true
                        }
                        Button("Classeur 3D", systemImage: "book.pages") {
                            show3DBinder = true
                        }
                    } label: {
                        Image(systemName: useSwipeListMode ? "list.bullet.rectangle" : (useCompact3x3Grid ? "square.grid.3x3" : "square.grid.2x2"))
                    }
                    .accessibilityLabel("Affichage du stock")

                    Button {
                        showFilters = true
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                    }
                    .accessibilityLabel("Filtres")

                    Menu {
                        Button("Ajouter au stock", systemImage: "plus") { showAddItem = true }
                        Button("Vendre", systemImage: "eurosign") { showFreeSale = true }
                        Button("Solder en masse", systemImage: "percent") { showBulkDiscount = true }
                        Button("Modifier en masse", systemImage: "slider.horizontal.3") { showBatchEdit = true }
                        Button("Simuler une offre", systemImage: "function") { showOfferSimulator = true }
                        Divider()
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
                        Divider()
                        Button("Vider l'inventaire…", systemImage: "trash", role: .destructive) {
                            showClearInventoryConfirm = true
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Actions du stock")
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
            .sheet(isPresented: $show3DBinder) { Kards3DBinderView() }
            .sheet(item: $editingItem) { EditItemSheet(existingItem: $0) }
            .sheet(item: $sellingItem) { QuickSaleSheet(item: $0) }
            .sheet(isPresented: $showFreeSale) { QuickSaleSheet(item: nil) }
            .sheet(item: $vintedItem) { VintedBridgeView(item: $0) }
            .sheet(isPresented: $showFilters) { StockFilterSheet(viewModel: viewModel) }
            .confirmationDialog(
                "Vider l'inventaire",
                isPresented: $showClearInventoryConfirm,
                titleVisibility: .visible
            ) {
                Button("Vider Stock PRO uniquement (\(allItems.filter { !$0.isPersonal }.count))", role: .destructive) {
                    clearInventory(scope: .pro)
                }
                Button("Vider Collection PERSO uniquement (\(allItems.filter { $0.isPersonal }.count))", role: .destructive) {
                    clearInventory(scope: .perso)
                }
                Button("Vider TOUT l'inventaire (\(allItems.count))", role: .destructive) {
                    clearInventory(scope: .all)
                }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("Action irréversible : les cartes sélectionnées seront supprimées de ton inventaire.")
            }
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
            .sheet(isPresented: $showBatchEdit) {
                batchEditSheet(filtered)
            }
            .sheet(isPresented: $showOfferSimulator) { OfferSimulatorView() }
            .sheet(item: $photoItem) { item in LiveCardPhotoStudioView(preselectedItem: item) }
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
}

extension StocksContainerView {
    /// Floating shortcut to the scanner, the fastest way to add a card.
    var scanFab: some View {
        Button {
            Haptics.impact(.medium)
            KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = .scanner }
        } label: {
            Label("Ajouter par scan", systemImage: "camera.viewfinder")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(KardsTokens.onAccent)
                .padding(.horizontal, KardsMetrics.s4)
                .frame(minHeight: KardsMetrics.touch - 4)
                .background(KardsTokens.accent(), in: Capsule())
                .shadow(color: KardsTokens.accent().opacity(0.4), radius: 14, y: 6)
        }
        .buttonStyle(KardsPressStyle())
        .accessibilityLabel("Ajouter une carte par scan")
        .padding(.trailing, KardsMetrics.s5)
        .padding(.bottom, KardsMetrics.s4)
    }
}
