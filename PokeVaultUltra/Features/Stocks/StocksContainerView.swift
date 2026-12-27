import SwiftUI
import UniformTypeIdentifiers
import SwiftData

struct StocksContainerView: View {
    @Environment(\.modelContext) var modelContext
    @Environment(AppContainer.self) var container
    @Environment(\.dismiss) var dismiss
    @Environment(\.isPresented) var isPresented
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
    @State var showCSVImporter = false
    @State var showPresentation = false
    @State var showLotComposer = false
    @State var csvExportURL: URL?
    @State var csvStatus: String?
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
    @State var pendingClearScope: WorkspaceScope?
    @State var qolToast: String?
    @State var visibleLimit = 500
    @State var pendingDeleteItem: StockItem?
    @State var isSelecting = false
    @State var hiddenIDs: Set<UUID> = []
    @State var showBulkDeleteConfirm = false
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
        case sealedType = "Type de scellé"
        var id: String { rawValue }
    }

    var body: some View {
        let workspaceItems = allItems.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) }
        let baseFiltered = viewModel.filteredItems(from: workspaceItems)
        let filtered = applyQuickFilterAndSort(baseFiltered).filter { !hiddenIDs.contains($0.id) }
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
                                    Button { open(item) } label: {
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
                                    }
                                    .buttonStyle(.plain)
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
            .overlay(alignment: .bottomTrailing) { if !isSelecting { scanFab } }
            .background(KardsBackdrop())
            .navigationTitle(container.activeWorkspace == .perso ? "Collection" : "Stock")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $viewModel.searchText, prompt: "Dracaufeu, 151, B1-T12…")
            .autocorrectionDisabled()
            .onChange(of: container.deepLinkedSoldItemId, initial: true) { _, id in
                guard let id, let item = allItems.first(where: { $0.id == id }) else { return }
                sellingItem = item
                container.deepLinkedSoldItemId = nil
            }
            .fullScreenCover(isPresented: $showPresentation) {
                CollectionPresentationView(items: viewModel.filteredItems(from: allItems))
            }
            .sheet(isPresented: $showLotComposer) {
                LotComposerView(items: isSelecting && !viewModel.selectedForLabels.isEmpty
                    ? selectedItems(in: allItems) : allItems.filter { $0.quantity > 0 && !$0.isPersonal })
            }
            .fileImporter(isPresented: $showCSVImporter, allowedContentTypes: [.commaSeparatedText, .plainText]) { result in
                guard case .success(let url) = result else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                    csvStatus = "Fichier CSV illisible (UTF-8 attendu)."
                    return
                }
                let rows = StockCSVService.parse(text)
                csvStatus = rows.isEmpty
                    ? "Aucune ligne reconnue : il faut au moins une colonne « Nom »."
                    : "\(StockCSVService.importRows(rows, into: modelContext)) carte(s) importée(s)."
            }
            .sheet(isPresented: Binding(get: { csvExportURL != nil }, set: { if !$0 { csvExportURL = nil } })) {
                if let url = csvExportURL {
                    VStack(spacing: 16) {
                        Text("Stock exporté").font(.headline)
                        ShareLink(item: url) {
                            Label("Partager le CSV", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                    .presentationDetents([.height(180)])
                }
            }
            .alert("CSV", isPresented: Binding(get: { csvStatus != nil }, set: { if !$0 { csvStatus = nil } })) {
                Button("OK", role: .cancel) { csvStatus = nil }
            } message: {
                Text(csvStatus ?? "")
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if isSelecting { selectionBar(filtered) }
            }
            .confirmationDialog("Supprimer \(selectedItems(in: filtered).count) article(s) ?", isPresented: $showBulkDeleteConfirm,
                                titleVisibility: .visible) {
                Button("Supprimer", role: .destructive) { deleteSelection(filtered) }
                Button("Annuler", role: .cancel) {}
            } message: { Text("Tu peux encore annuler pendant 5 secondes.") }
            .toolbar { stockToolbar(filtered: filtered) }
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
                Button("Vider le stock Pro (\(allItems.filter { !$0.isPersonal }.count))", role: .destructive) {
                    pendingClearScope = .pro
                }
                Button("Vider la collection Perso (\(allItems.filter { $0.isPersonal }.count))", role: .destructive) {
                    pendingClearScope = .perso
                }
                Button("Tout vider (\(allItems.count))", role: .destructive) {
                    pendingClearScope = .all
                }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("Choisis ce que tu veux supprimer. Une confirmation te sera demandée.")
            }
            .alert("Supprimer définitivement ?", isPresented: Binding(
                get: { pendingClearScope != nil },
                set: { if !$0 { pendingClearScope = nil } }
            )) {
                Button("Supprimer", role: .destructive) {
                    if let scope = pendingClearScope { clearInventory(scope: scope) }
                    pendingClearScope = nil
                }
                Button("Annuler", role: .cancel) { pendingClearScope = nil }
            } message: {
                Text("KARDS enregistre d'abord une sauvegarde complète. Si elle échoue, rien n'est supprimé.")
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
                batchEditSheet(isSelecting ? selectedItems(in: filtered) : filtered)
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
            if isPresented { dismiss() }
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
