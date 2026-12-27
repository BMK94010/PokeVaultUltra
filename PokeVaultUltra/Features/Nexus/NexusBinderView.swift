import SwiftUI
import SwiftData

/// Classeur: the whole collection as a living wall of holo cards.
struct NexusBinderView: View {
    @Environment(AppContainer.self) private var container
    @Query(sort: \StockItem.updatedAt, order: .reverse) private var items: [StockItem]
    @State private var filter: NexusBinderFilter = .all
    @State private var sort: NexusBinderSort = .value
    @State private var query = ""
    @State private var selected: StockItem?
    @State private var showFullStock = false
    @State private var columns = 3
    @AppStorage("kards.stock.layout") private var layoutRaw = NexusStockLayout.grid.rawValue
    /// Cards drawn so far: the stock loads by pages of 60 instead of all at once.
    @State private var shown = NexusStockLayout.pageSize
    @State private var binderPage = 0

    private var layout: NexusStockLayout { NexusStockLayout(rawValue: layoutRaw) ?? .grid }

    private var privacy: PrivacyManager { container.privacyManager }

    private var visible: [StockItem] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return items
            .filter { $0.quantity > 0 && container.activeWorkspace.matches(isPersonal: $0.isPersonal) && filter.includes($0) }
            .filter { q.isEmpty || $0.name.lowercased().contains(q) || $0.setName.lowercased().contains(q) || ($0.cardNumber ?? "").lowercased().contains(q) }
            .sorted(by: sort.order)
    }

    var body: some View {
        let visible = visible
        let total = visible.reduce(0) { $0 + $1.totalMarketValue }
        KardsScreen(spacing: KardsMetrics.s4) {
            header(count: visible.reduce(0) { $0 + $1.quantity }, total: total)
            KardsWorkspaceSwitch()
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
                KardsSegmented(items: NexusStockLayout.allCases,
                               selection: Binding(get: { layout }, set: { layoutRaw = $0.rawValue })) { $0.label }
                switch layout {
                case .grid: grid(Array(visible.prefix(shown)), columns: columns)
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
        .onChange(of: filter) { _, _ in shown = NexusStockLayout.pageSize; binderPage = 0 }
        .onChange(of: query) { _, _ in shown = NexusStockLayout.pageSize; binderPage = 0 }
        .sheet(item: $selected) { NexusCardSheet(item: $0) }
        .fullScreenCover(isPresented: $showFullStock) { StocksContainerView() }
    }

    private func grid(_ cards: [StockItem], columns: Int) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: KardsMetrics.s3), count: columns),
                  spacing: KardsMetrics.s4) {
            ForEach(cards) { item in
                Button { selected = item } label: { tile(item) }
                    .buttonStyle(KardsPressStyle(scale: 0.95))
                    .accessibilityLabel("\(item.name), \(item.totalMarketValue.formattedEUR())")
                    .accessibilityHint("Retourner la carte")
            }
        }
    }

    private func list(_ cards: [StockItem]) -> some View {
        LazyVStack(spacing: KardsMetrics.s2) {
            ForEach(cards) { item in
                Button { selected = item } label: {
                    KardsRow(item.name, subtitle: [item.setName, item.cardNumber ?? "", item.quantity > 1 ? "×\(item.quantity)" : ""]
                        .filter { !$0.isEmpty }.joined(separator: " · "), showsChevron: true) {
                        NexusHoloCard(item: item, cornerScale: 0.4, intensity: 0)
                            .frame(width: 40)
                    } trailing: {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(item.effectiveValuationUnit.formattedEUR()).kardsText(.amountS).foregroundStyle(KardsTokens.text)
                            if item.isListedOnVinted || item.isListedOnCardmarket {
                                Text("En vente").kardsText(.micro).foregroundStyle(KardsTokens.vinted)
                            }
                        }
                        .blur(radius: privacy.isBlurred ? 6 : 0)
                    }
                    .kardsCard(padding: KardsMetrics.s3)
                }
                .buttonStyle(KardsPressStyle(scale: 0.98))
                .accessibilityLabel("\(item.name), \(item.totalMarketValue.formattedEUR())")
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

    private var hiddenCount: Int {
        items.filter { $0.quantity > 0 }.count - visible.count
    }

    private func showEverything() {
        KardsMotion.animate(KardsMotion.quick) {
            query = ""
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
                    .blur(radius: privacy.isBlurred ? 6 : 0)
            }
            Spacer()
            KardsSearchButton()
            KardsIconButton(columns == 3 ? "square.grid.2x2" : "square.grid.3x3", label: "Changer la taille des cartes") {
                KardsMotion.animate(KardsMotion.snappy) { columns = columns == 3 ? 2 : 3 }
            }
            KardsIconButton("checklist", label: "Sélection multiple et filtres avancés") { showFullStock = true }
        }
    }

    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: KardsMetrics.s2) {
                ForEach(NexusBinderFilter.allCases) { f in
                    KardsChip(f.label, isSelected: filter == f) { KardsMotion.animate(KardsMotion.quick) { filter = f } }
                }
                Divider().frame(height: 24)
                Menu {
                    Picker("Trier", selection: $sort) {
                        ForEach(NexusBinderSort.allCases) { Text($0.label).tag($0) }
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
            Text(item.name).kardsText(.caption).foregroundStyle(KardsTokens.text).lineLimit(1)
            HStack(spacing: 4) {
                Text(item.effectiveValuationUnit.formattedEUR())
                    .kardsText(.amountS)
                    .foregroundStyle(KardsTokens.text)
                if item.isListedOnVinted || item.isListedOnCardmarket {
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
    case all, fr, jp, sealed, graded, listed
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "Tout"
        case .fr: return "FR"
        case .jp: return "JP"
        case .sealed: return "Scellé"
        case .graded: return "Gradé"
        case .listed: return "En vente"
        }
    }
    func includes(_ item: StockItem) -> Bool {
        switch self {
        case .all: return true
        case .fr: return item.itemType == .singleCard && item.language != .jp
        case .jp: return item.itemType == .singleCard && item.language == .jp
        case .sealed: return item.itemType == .sealedProduct
        case .graded: return item.itemType == .gradedCard
        case .listed: return item.isListedOnVinted || item.isListedOnCardmarket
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

/// Full-screen host with a close button, used to reach the historical screens from the new shell.
struct NexusClosableHost<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .overlay(alignment: .topTrailing) {
                KardsIconButton("xmark", label: "Fermer", kind: .floating) { dismiss() }
                    .padding(.trailing, KardsMetrics.s4)
                    .padding(.top, KardsMetrics.s1)
            }
    }
}
