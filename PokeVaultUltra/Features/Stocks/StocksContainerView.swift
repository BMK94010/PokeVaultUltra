import SwiftUI
import SwiftData

struct StocksContainerView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Query private var allItems: [StockItem]

    @State private var viewModel = StocksViewModel()
    @State private var gridColumnsCount: Int = 2
    @State private var showAddItem = false
    @State private var editingItem: StockItem?
    @State private var sellingItem: StockItem?
    @State private var showFreeSale = false
    @State private var vintedItem: StockItem?
    @State private var selectedDetailItem: StockItem?
    @State private var showFilters = false
    @State private var showDuplicates = false
    @State private var showBulkDiscount = false
    @State private var showBatchEdit = false
    @State private var batchLocation = ""
    @State private var batchCondition: CardCondition? = nil
    @State private var showOfferSimulator = false
    @State private var showLabelPrinter = false
    @State private var csvShareURL: URL?
    @State private var quickFilter: StockQuickFilter = .none
    @State private var quickSort: StockQuickSort = .valueDesc
    @AppStorage("kards.stock.compactGrid") private var useCompact3x3Grid = false
    @AppStorage("kards.stock.listMode") private var useSwipeListMode = false
    @State private var show3DBinder = false
    @State private var photoItem: StockItem?
    @State private var showKRSourcing = false
    @State private var showClearInventoryConfirm = false
    @State private var qolToast: String?

    enum StockQuickFilter: String, CaseIterable, Identifiable {
        case none = "Tous"
        case noPhoto = "Sans photo"
        case notListedVinted = "Non Vinted"
        case over20 = "> 20 €"
        case duplicates = "×2+"
        case dormant30d = "Dormantes 30j"
        var id: String { rawValue }
    }

    enum StockQuickSort: String, CaseIterable, Identifiable {
        case valueDesc = "Valeur ↓"
        case profitDesc = "Plus-value ↓"
        case pruDesc = "PRU ↓"
        case recent = "Récentes"
        case number = "Numéro"
        var id: String { rawValue }
    }

    private func computeBucketCounts(from items: [StockItem]) -> (total: Int, byBucket: [StockBucket: Int]) {
        var total = 0
        var counts: [StockBucket: Int] = [:]
        for item in items where item.quantity > 0 {
            total += 1
            counts[item.stockBucket, default: 0] += 1
        }
        return (total, counts)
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
                                    .clipShape(RoundedRectangle(cornerRadius: 6))

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name).font(KardsFont.cardTitle).foregroundStyle(KardsTokens.text).lineLimit(1)
                                        Text("\(item.setName) · \(item.condition.code) · ×\(item.quantity)")
                                            .font(KardsFont.caption).foregroundStyle(KardsTokens.textSecondary).lineLimit(1)
                                        HStack(spacing: 6) {
                                            Text(item.effectiveSalePriceUnit.formattedEUR())
                                                .font(.caption2.bold().monospacedDigit()).foregroundStyle(KardsTokens.gain)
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
                                    try? modelContext.save()
                                    Haptics.selection()
                                } label: { Label("+1", systemImage: "plus.circle.fill") }
                                .tint(KardsTokens.accent())

                                Button {
                                    item.quantity = max(0, item.quantity - 1)
                                    item.updatedAt = Date()
                                    try? modelContext.save()
                                    Haptics.selection()
                                } label: { Label("-1", systemImage: "minus.circle.fill") }
                                .tint(KardsTokens.warning)
                            }
                            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                Button {
                                    item.isPersonal.toggle()
                                    item.updatedAt = Date()
                                    try? modelContext.save()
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
                                    try? modelContext.save()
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
                } else {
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
                        Button("Sourcing Corée", systemImage: "globe.asia.australia") {
                            showKRSourcing = true
                        }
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
            .sheet(isPresented: $showKRSourcing) { KRSourcingHubView() }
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
                                try? modelContext.save()
                                Haptics.notification(.success)
                                showBatchEdit = false
                            }
                            .disabled(batchLocation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && batchCondition == nil)

                            Button("Basculer les articles en Pro (Revente)") {
                                for item in filtered {
                                    item.isPersonal = false
                                    item.updatedAt = Date()
                                }
                                try? modelContext.save()
                                Haptics.notification(.success)
                                showBatchEdit = false
                            }

                            Button("Basculer les articles en Perso (Collection PC)") {
                                for item in filtered {
                                    item.isPersonal = true
                                    item.updatedAt = Date()
                                }
                                try? modelContext.save()
                                Haptics.notification(.success)
                                showBatchEdit = false
                            }

                            Button("Arrondir tous les prix au .90 € psychologique") {
                                for item in filtered where item.effectiveSalePriceUnit > 0 {
                                    item.targetSalePriceUnit = VintedScriptProvider.psychologicalPrice(from: item.effectiveSalePriceUnit)
                                    item.isManualPriceOverride = true
                                    item.updatedAt = Date()
                                }
                                try? modelContext.save()
                                Haptics.notification(.success)
                                showBatchEdit = false
                            }
                            Button("Baisser tous les prix de -10 %") {
                                for item in filtered where item.effectiveSalePriceUnit > 0 {
                                    item.targetSalePriceUnit = max(1.0, (item.effectiveSalePriceUnit * 0.90 * 100).rounded() / 100)
                                    item.isManualPriceOverride = true
                                    item.updatedAt = Date()
                                }
                                try? modelContext.save()
                                Haptics.notification(.success)
                                showBatchEdit = false
                            }
                            Button("Basculer la sélection vers Pro (Revente)") {
                                for item in filtered {
                                    item.isPersonal = false
                                    item.updatedAt = Date()
                                }
                                try? modelContext.save()
                                Haptics.notification(.success)
                                showBatchEdit = false
                            }
                            Button("Basculer la sélection vers Perso (Collection PC)") {
                                for item in filtered {
                                    item.isPersonal = true
                                    item.updatedAt = Date()
                                }
                                try? modelContext.save()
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

    private func showQoLToast(_ message: String) {
        KardsMotion.animate { qolToast = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            if qolToast == message {
                KardsMotion.animate { qolToast = nil }
            }
        }
    }

    private func applyQuickFilterAndSort(_ items: [StockItem]) -> [StockItem] {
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
    private func filterRows(bucketCounts: (total: Int, byBucket: [StockBucket: Int]), duplicateCount: Int) -> some View {
        bucketRow(bucketCounts: bucketCounts)
        sortAndFilterRow(duplicateCount: duplicateCount)
    }

    private func bucketRow(bucketCounts: (total: Int, byBucket: [StockBucket: Int])) -> some View {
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

    private func sortAndFilterRow(duplicateCount: Int) -> some View {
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

    private func bucketPill(title: String, count: Int, bucket: StockBucket?) -> some View {
        KardsChip("\(title) \(count)", isSelected: viewModel.selectedBucket == bucket) {
            KardsMotion.animate(KardsMotion.quick) { viewModel.selectedBucket = bucket }
        }
    }

    /// Universe switch, item count and total value of what is displayed.
    private func stockHeader(filtered: [StockItem]) -> some View {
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

    private func clearInventory(scope: WorkspaceScope) {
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
