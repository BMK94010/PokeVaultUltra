import SwiftUI
import SwiftData

/// Classeur: the whole collection as a living wall of holo cards.
struct NexusBinderView: View {
    @Environment(AppContainer.self) private var container

    var body: some View {
        NexusBinderStockView(workspace: container.activeWorkspace)
    }
}

/// Stock grid; quantity and workspace are filtered by SwiftData, the rest once per input change.
struct NexusBinderStockView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<StockItem> { $0.quantity > 0 }, sort: \StockItem.updatedAt, order: .reverse)
    private var items: [StockItem]

    init(workspace: WorkspaceScope) {
        _items = Query(filter: Self.inStock(workspace), sort: \StockItem.updatedAt, order: .reverse)
    }

    private static func inStock(_ workspace: WorkspaceScope) -> Predicate<StockItem> {
        switch workspace {
        case .all: return #Predicate<StockItem> { $0.quantity > 0 }
        case .pro: return #Predicate<StockItem> { $0.quantity > 0 && $0.isPersonal == false }
        case .perso: return #Predicate<StockItem> { $0.quantity > 0 && $0.isPersonal == true }
        }
    }

    static let searchDebounce: Duration = .milliseconds(250)
    /// The last filter and sort are kept between launches: the stock reopens on the same view.
    @AppStorage("kards.stock.filter") private var filterRaw = NexusBinderFilter.all.rawValue
    @AppStorage("kards.stock.sort") private var sortRaw = NexusBinderSort.value.rawValue
    @AppStorage(NexusStockSavedViews.storageKey) private var savedViewsRaw = "[]"
    @State private var askViewName = false
    @State private var newViewName = ""
    @State private var query = ""
    /// Search text actually applied, debounced from `query`.
    @State private var appliedQuery = ""
    @State private var visible: [StockItem] = []
    @State private var hiddenCount = 0
    @State private var selected: StockItem?
    @State private var isSelecting = false
    @State private var picked: Set<UUID> = []
    @State private var sellingItem: StockItem?
    @State private var showLotComposer = false
    @State private var showLabelPrinter = false
    @State private var confirmDelete = false
    @State private var columns = 3
    @State private var adding = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("kards.stock.layout") private var layoutRaw = NexusStockLayout.grid.rawValue
    /// Cards drawn so far: the stock loads by pages of 60 instead of all at once.
    @State private var shown = NexusStockLayout.pageSize
    @State private var binderPage = 0

    private var filter: NexusBinderFilter {
        get { NexusBinderFilter(rawValue: filterRaw) ?? .all }
        nonmutating set { filterRaw = newValue.rawValue }
    }
    private var sort: NexusBinderSort { NexusBinderSort(rawValue: sortRaw) ?? .value }

    private var layout: NexusStockLayout { NexusStockLayout(rawValue: layoutRaw) ?? .grid }

    private var privacy: PrivacyManager { container.privacyManager }

    /// Single pass over the in-stock items, run only when the items, filter, sort or applied search change.
    private func refreshVisible() {
        let q = appliedQuery.trimmingCharacters(in: .whitespaces)
        let activeFilter = filter
        visible = items
            .filter { item in
                activeFilter.includes(item) && (q.isEmpty
                    || item.name.localizedStandardContains(q)
                    || item.setName.localizedStandardContains(q)
                    || (item.cardNumber?.localizedStandardContains(q) ?? false))
            }
            .sorted(by: sort.order)
        hiddenCount = visible.isEmpty ? max(0, inStockCountAllWorkspaces() - visible.count) : 0
    }

    private func inStockCountAllWorkspaces() -> Int {
        do {
            return try modelContext.fetchCount(FetchDescriptor<StockItem>(predicate: Self.inStock(.all)))
        } catch {
            return items.count
        }
    }

    var body: some View {
        let total = visible.reduce(0) { $0 + $1.totalMarketValue }
        KardsScreen(spacing: KardsMetrics.s2) {
            header(count: visible.reduce(0) { $0 + $1.quantity }, total: total)
            HStack {
                KardsWorkspaceSwitch()
                Spacer(minLength: 0)
                Menu {
                    Picker("Affichage", selection: $layoutRaw) {
                        ForEach(NexusStockLayout.allCases) { option in Text(option.label).tag(option.rawValue) }
                    }
                    if layout == .grid {
                        Picker("Colonnes", selection: $columns) {
                            Text("2 colonnes").tag(2)
                            Text("3 colonnes").tag(3)
                        }
                    }
                } label: {
                    Label(layout.label, systemImage: "square.grid.2x2")
                        .kardsText(.callout).frame(minHeight: KardsMetrics.touch)
                }
                .accessibilityLabel("Affichage : \(layout.label)")
            }
            KardsSearchField(placeholder: "Nom, extension, numéro", text: $query)
            filters
            if visible.isEmpty, hiddenCount > 0 {
                KardsEmptyState(title: "\(hiddenCount) objet\(hiddenCount > 1 ? "s" : "") masqué\(hiddenCount > 1 ? "s" : "")",
                                message: "Le filtre, la recherche ou l'espace \(container.activeWorkspace.shortLabel) les cache.",
                                actionTitle: "Tout afficher") { showEverything() }
            } else if visible.isEmpty {
                KardsEmptyState(title: "Rien ici", message: "Aucune carte ne correspond. Scanne-en une avec la caméra.",
                                actionTitle: "Ouvrir la caméra") { container.selectedTab = .scanner }
            } else {
                if isSelecting { selectionBar(visible) }
                switch layout {
                case .grid: grid(Array(visible.prefix(shown)), columns: typeSize.isAccessibilitySize ? 1 : columns)
                case .list: list(Array(visible.prefix(shown)))
                case .pages: pages(visible)
                }
                if layout != .pages, visible.count > shown {
                    KardsButton("Afficher \(min(NexusStockLayout.pageSize, visible.count - shown)) cartes de plus", icon: "chevron.down", kind: .secondary) {
                        shown += NexusStockLayout.pageSize
                    }
                    .onAppear { shown += NexusStockLayout.pageSize }
                }
            }
        }
        .onAppear(perform: refreshVisible)
        .onChange(of: items) { _, _ in refreshVisible() }
        // In-place edits (quotes, restock in another workspace) keep `items` equal: re-sort and recount on save.
        .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave).receive(on: RunLoop.main)) { _ in refreshVisible() }
        .onChange(of: sortRaw) { _, _ in refreshVisible() }
        .onChange(of: filterRaw) { _, _ in shown = NexusStockLayout.pageSize; binderPage = 0; refreshVisible() }
        .onChange(of: appliedQuery) { _, _ in shown = NexusStockLayout.pageSize; binderPage = 0; refreshVisible() }
        .task(id: query) {
            guard query != appliedQuery else { return }
            do { try await Task.sleep(for: Self.searchDebounce) } catch { return }
            appliedQuery = query
        }
        .sheet(item: $selected, onDismiss: refreshVisible) { item in
            NavigationStack {
                ItemDetailView(item: item)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { selected = nil } } }
            }
        }
        .sheet(isPresented: $adding, onDismiss: refreshVisible) { EditItemSheet(existingItem: nil) }
        .sheet(item: $sellingItem, onDismiss: refreshVisible) { QuickSaleSheet(item: $0) }
        .sheet(isPresented: $showLotComposer, onDismiss: refreshVisible) { LotComposerView(items: items.filter { picked.contains($0.id) }) }
        .sheet(isPresented: $showLabelPrinter) { LabelPrinterView(items: items.filter { picked.contains($0.id) }) }
        .confirmationDialog("Supprimer \(picked.count) article\(picked.count > 1 ? "s" : "") ?", isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Supprimer", role: .destructive) { deletePicked() }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Ces fiches sont retirées du stock.")
        }
    }

    private func grid(_ cards: [StockItem], columns: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: KardsMetrics.s3), count: columns),
                  spacing: KardsMetrics.s4) {
            ForEach(cards) { item in
                Button { tap(item) } label: {
                    tile(item).overlay(alignment: .topLeading) { if isSelecting { checkmark(item).padding(6) } }
                }
                    .buttonStyle(KardsPressStyle(scale: 0.95))
                    .accessibilityLabel(privacy.isBlurred ? item.name : "\(item.name), \(item.totalMarketValue.formattedEUR())")
                    .accessibilityHint(isSelecting ? "Ajouter ou retirer de la sélection" : "Ouvrir la fiche")
                    .accessibilityAddTraits(isSelecting && picked.contains(item.id) ? .isSelected : [])
            }
        }
    }

    private func list(_ cards: [StockItem]) -> some View {
        LazyVStack(spacing: KardsMetrics.s2) {
            ForEach(cards) { item in
                Button { tap(item) } label: {
                    KardsRow(item.name, subtitle: [item.setName, item.cardNumber ?? "", item.quantity > 1 ? "×\(item.quantity)" : ""]
                        .filter { !$0.isEmpty }.joined(separator: " · "), showsChevron: true) {
                        HStack(spacing: KardsMetrics.s2) {
                            if isSelecting { checkmark(item) }
                            NexusHoloCard(item: item, cornerScale: 0.4, intensity: 0)
                                .frame(width: 40)
                        }
                    } trailing: {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(item.effectiveValuationUnit.formattedEUR()).kardsText(.amountS).foregroundStyle(KardsTokens.text)
                            if item.isListedForSale {
                                Text("En vente").kardsText(.micro).foregroundStyle(KardsTokens.vinted)
                            }
                        }
                        .blur(radius: privacy.isBlurred ? 6 : 0)
                    }
                    .kardsCard(padding: KardsMetrics.s3)
                }
                .buttonStyle(KardsPressStyle(scale: 0.98))
                .accessibilityLabel(privacy.isBlurred ? item.name : "\(item.name), \(item.totalMarketValue.formattedEUR())")
                .accessibilityAddTraits(isSelecting && picked.contains(item.id) ? .isSelected : [])
            }
        }
    }

    /// Binder view: nine cards per page, like a physical sleeve page.
    private func pages(_ cards: [StockItem]) -> some View {
        let count = max(1, Int((Double(cards.count) / 9).rounded(.up)))
        let page = min(binderPage, count - 1)
        return VStack(spacing: KardsMetrics.s3) {
            grid(Array(cards.dropFirst(page * 9).prefix(9)), columns: 3)
            HStack(spacing: KardsMetrics.s3) {
                KardsIconButton("chevron.left", label: "Page précédente") {
                    KardsMotion.animate(KardsMotion.snappy) { binderPage = max(0, page - 1) }
                }
                .disabled(page == 0)
                .opacity(page == 0 ? 0.4 : 1)
                Text("Page \(page + 1) sur \(count)")
                    .kardsText(.callout)
                    .foregroundStyle(KardsTokens.textSecondary)
                    .frame(maxWidth: .infinity)
                KardsIconButton("chevron.right", label: "Page suivante") {
                    KardsMotion.animate(KardsMotion.snappy) { binderPage = min(count - 1, page + 1) }
                }
                .disabled(page >= count - 1)
                .opacity(page >= count - 1 ? 0.4 : 1)
            }
        }
    }

    private func tap(_ item: StockItem) {
        guard isSelecting else { selected = item; return }
        Haptics.selection()
        if picked.contains(item.id) { picked.remove(item.id) } else { picked.insert(item.id) }
    }

    private func checkmark(_ item: StockItem) -> some View {
        let on = picked.contains(item.id)
        return Image(systemName: on ? "checkmark.circle.fill" : "circle")
            .font(.title3.weight(.semibold))
            .foregroundStyle(on ? KardsTokens.accent(container.activeWorkspace) : KardsTokens.textSecondary)
            .background(KardsTokens.canvas.opacity(0.7), in: Circle())
            .accessibilityHidden(true)
    }

    private func selectionBar(_ visible: [StockItem]) -> some View {
        let all = picked.count == visible.count
        return VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            HStack {
                Text("\(picked.count) sélectionné\(picked.count > 1 ? "s" : "")")
                    .kardsText(.bodyStrong).foregroundStyle(KardsTokens.text)
                Spacer()
                Button(all ? "Tout désélectionner" : "Tout sélectionner") {
                    picked = all ? [] : Set(visible.map(\.id))
                    Haptics.selection()
                }
                .kardsText(.callout)
                .frame(minHeight: 44)
            }
            HStack(spacing: KardsMetrics.s2) {
                KardsButton("Annonces", icon: "tag.fill") { publishPicked() }
                    .accessibilityLabel("Préparer les annonces Vinted de la sélection")
                    .accessibilityHint("Copie la première annonce et ouvre Vinted, cinq cartes au plus")
                KardsButton("Vendu", icon: "eurosign", kind: .secondary) {
                    let chosen = items.filter { picked.contains($0.id) }
                    if chosen.count == 1 { sellingItem = chosen[0] } else { showLotComposer = true }
                }
                .accessibilityLabel("Enregistrer la vente de la sélection")
                Menu {
                    Button { showLabelPrinter = true } label: { Label("Imprimer les étiquettes", systemImage: "qrcode") }
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Supprimer", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis")
                        .kardsFont(17, weight: .semibold)
                        .foregroundStyle(KardsTokens.text)
                        .frame(width: 48, height: 48)
                        .background(KardsTokens.surfaceRaised, in: Circle())
                }
                .accessibilityLabel("Étiquettes ou suppression de la sélection")
            }
            .disabled(picked.isEmpty)
            .opacity(picked.isEmpty ? 0.45 : 1)
        }
        .kardsCard(padding: KardsMetrics.s3)
    }

    /// Vinted has no publishing API: the listings are prepared one after the other, the user pastes each one.
    private func publishPicked() {
        let chosen = items.filter { picked.contains($0.id) && !$0.isListedOnVinted }
        guard !chosen.isEmpty else {
            container.toastMessage = "Ces cartes sont déjà en ligne sur Vinted"
            return
        }
        let batch = Array(chosen.prefix(5))
        VintedPublishFlow.shared.startBatch(items: batch)
        KardsPersistence.save(modelContext)
        container.toastMessage = chosen.count > 5
            ? "Annonce 1 sur 5 copiée. Les \(chosen.count - 5) autres restent à publier dans Vendre."
            : "Annonce 1 sur \(batch.count) copiée : colle-la dans Vinted, la suite est dans Vendre."
        picked = []
        isSelecting = false
        refreshVisible()
    }

    private func deletePicked() {
        items.filter { picked.contains($0.id) }.forEach(modelContext.delete)
        KardsPersistence.save(modelContext)
        picked = []
        isSelecting = false
    }

    private func showEverything() {
        KardsMotion.animate(KardsMotion.quick) {
            query = ""
            appliedQuery = ""
            filter = .all
            container.activeWorkspace = .all
        }
    }

    private func header(count: Int, total: Double) -> some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Stock").kardsText(.display).foregroundStyle(KardsTokens.text)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text("\(count) objet\(count > 1 ? "s" : "") · \(total.formattedEUR())")
                    .kardsText(.callout)
                    .foregroundStyle(KardsTokens.textSecondary)
                    .currencyStyle()
            }
            Spacer()
            KardsButton("Ajouter", icon: "plus", compact: true) { adding = true }
                .accessibilityLabel("Ajouter un objet au stock")
            KardsIconButton(isSelecting ? "checkmark" : "checklist", label: isSelecting ? "Terminer la sélection" : "Sélectionner plusieurs cartes") {
                KardsMotion.animate(KardsMotion.quick) {
                    isSelecting.toggle()
                    picked = []
                }
            }
        }
    }

    private var savedViews: [NexusStockSavedView] { NexusStockSavedViews.decode(savedViewsRaw) }

    private func saveCurrentView() {
        let view = NexusStockSavedView(name: newViewName, filterRaw: filterRaw, sortRaw: sortRaw, layoutRaw: layoutRaw, query: query)
        savedViewsRaw = NexusStockSavedViews.encode(NexusStockSavedViews.adding(view, to: savedViews))
        newViewName = ""
    }

    private func apply(_ view: NexusStockSavedView) {
        KardsMotion.animate(KardsMotion.quick) {
            filterRaw = view.filterRaw
            sortRaw = view.sortRaw
            layoutRaw = view.layoutRaw
            query = view.query
            appliedQuery = view.query
        }
    }

    private var savedViewsMenu: some View {
        let views = savedViews
        return Menu {
            ForEach(views) { view in
                Button(view.name) { apply(view) }
            }
            Divider()
            Button { askViewName = true } label: { Label("Enregistrer la vue actuelle", systemImage: "plus") }
            if !views.isEmpty {
                Menu {
                    ForEach(views) { view in
                        Button(view.name, role: .destructive) {
                            savedViewsRaw = NexusStockSavedViews.encode(views.filter { $0.id != view.id })
                        }
                    }
                } label: { Label("Supprimer une vue", systemImage: "trash") }
            }
        } label: {
            Label("Vues", systemImage: "bookmark")
                .kardsText(.callout)
                .frame(minHeight: 44)
        }
        .accessibilityLabel("Vues enregistrées")
        .accessibilityHint("Ouvre ou enregistre un filtre, un tri et un affichage du Stock")
        .alert("Nom de la vue", isPresented: $askViewName) {
            TextField("Par exemple : À photographier", text: $newViewName)
            Button("Enregistrer") { saveCurrentView() }
            Button("Annuler", role: .cancel) { newViewName = "" }
        } message: {
            Text("Garde le filtre, le tri, l'affichage et la recherche actuels.")
        }
    }

    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: KardsMetrics.s2) {
                savedViewsMenu
                Divider().frame(height: 24)
                ForEach(NexusBinderFilter.allCases) { f in
                    KardsChip(f.label, isSelected: filter == f) { KardsMotion.animate(KardsMotion.quick) { filter = f } }
                }
                Divider().frame(height: 24)
                Menu {
                    Picker("Trier", selection: $sortRaw) {
                        ForEach(NexusBinderSort.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                } label: {
                    Label(sort.label, systemImage: "arrow.up.arrow.down")
                        .kardsText(.callout)
                        .frame(minHeight: 44)
                }
                .accessibilityLabel("Trier par \(sort.label)")
            }
        }
        .scrollIndicators(.hidden)
    }

    private func tile(_ item: StockItem) -> some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s1) {
            NexusHoloCard(item: item, intensity: 0.7)
                .overlay(alignment: .topTrailing) {
                    if item.quantity > 1 {
                        Text("×\(item.quantity)")
                            .kardsText(.micro)
                            .foregroundStyle(KardsTokens.onAccentColor(for: container.activeWorkspace))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(KardsTokens.accent(container.activeWorkspace), in: Capsule())
                            .padding(6)
                    }
                }
            Text(item.name).kardsText(.caption).foregroundStyle(KardsTokens.text).lineLimit(2, reservesSpace: true)
            HStack(spacing: 4) {
                Text(item.effectiveValuationUnit.formattedEUR())
                    .kardsText(.amountS)
                    .foregroundStyle(KardsTokens.text)
                if item.isListedForSale {
                    Image(systemName: "tag.fill").font(.caption2).foregroundStyle(KardsTokens.vinted)
                }
            }
            .blur(radius: privacy.isBlurred ? 6 : 0)
        }
    }
}

enum NexusStockLayout: String, CaseIterable, Identifiable {
    case grid, list, pages

    static let pageSize = 60
    var id: String { rawValue }

    var label: String {
        switch self {
        case .grid: return "Grille"
        case .list: return "Liste"
        case .pages: return "Pages de 9"
        }
    }
}

enum NexusBinderFilter: String, CaseIterable, Identifiable {
    case all, toList, noPhoto, listed, dormant, fr, jp, sealed, graded
    static let dormantDays = 21
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "Tout"
        case .fr: return "FR"
        case .jp: return "JP"
        case .sealed: return "Scellé"
        case .graded: return "Gradé"
        case .listed: return "En vente"
        case .toList: return "À mettre en vente"
        case .noPhoto: return "Sans photo"
        case .dormant: return "En vente depuis \(Self.dormantDays) j"
        }
    }
    func includes(_ item: StockItem) -> Bool {
        switch self {
        case .all: return true
        case .fr: return item.itemType == .singleCard && item.language != .jp
        case .jp: return item.itemType == .singleCard && item.language == .jp
        case .sealed: return item.itemType == .sealedProduct
        case .graded: return item.itemType == .gradedCard
        case .listed: return item.isListedForSale
        case .toList: return item.needsListing
        case .noPhoto: return item.localImageFilename == nil
        case .dormant:
            guard item.isListedOnVinted, let listed = item.vintedListedAt else { return false }
            return listed.daysSince() >= Self.dormantDays
        }
    }
}

enum NexusBinderSort: String, CaseIterable, Identifiable {
    case value, recent, name, gain
    var id: String { rawValue }
    var label: String {
        switch self {
        case .value: return "Valeur"
        case .recent: return "Récent"
        case .name: return "Nom"
        case .gain: return "Plus-value"
        }
    }
    func order(_ a: StockItem, _ b: StockItem) -> Bool {
        switch self {
        case .value: return a.totalMarketValue > b.totalMarketValue
        case .recent: return a.createdAt > b.createdAt
        case .name: return a.name.localizedCompare(b.name) == .orderedAscending
        case .gain: return a.unrealizedProfitTotal > b.unrealizedProfitTotal
        }
    }
}
