import SwiftUI
import SwiftData

// MARK: - Quote display

struct KardsConfidenceBadge: View {
    let confidence: KardsQuoteConfidence

    private var color: Color {
        switch confidence {
        case .a: return .green
        case .b: return .blue
        case .c: return .orange
        }
    }

    var body: some View {
        Text(confidence.rawValue)
            .font(.caption.weight(.heavy))
            .monospaced()
            .foregroundStyle(color)
            .frame(width: 26, height: 26)
            .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .accessibilityLabel("Confiance \(confidence.rawValue). \(confidence.explanation)")
    }
}

/// Quick sale · market · mint, with the confidence grade, the source and the refresh date.
struct KardsPriceBar: View {
    let quote: KardsQuote
    let theme: KardsSurfaceTheme
    var footnote: String? = nil

    private func euro(_ value: Double) -> String {
        value.formatted(.currency(code: "EUR").precision(.fractionLength(value >= 100 ? 0 : 2)))
    }

    private var sourceLine: String {
        var parts: [String] = []
        if quote.source.hasPrefix("estimate") {
            parts.append("Estimation d'après la cote japonaise")
        } else {
            parts.append("Cardmarket")
        }
        if let updatedAt = quote.updatedAt {
            parts.append("mis à jour \(updatedAt.formatted(.relative(presentation: .named)))")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                cell("Vente rapide", euro(quote.quickSaleEUR), emphasized: false)
                Divider().frame(height: 34)
                cell(quote.isEstimate ? "Estimation" : "Marché", euro(quote.marketEUR), emphasized: true)
                Divider().frame(height: 34)
                cell("Mint", euro(quote.mintEUR), emphasized: false)
            }
            HStack(alignment: .top, spacing: 8) {
                KardsConfidenceBadge(confidence: quote.confidence)
                VStack(alignment: .leading, spacing: 2) {
                    Text(quote.confidence.explanation)
                        .font(.caption)
                        .foregroundStyle(theme.textPrimary)
                    Text(sourceLine)
                        .font(.caption2)
                        .foregroundStyle(theme.textSecondary)
                    if let reverse = quote.reverseMarketEUR {
                        Text("Reverse : \(euro(reverse))")
                            .font(.caption2)
                            .foregroundStyle(theme.textSecondary)
                    }
                    if let footnote {
                        Text(footnote)
                            .font(.caption2)
                            .foregroundStyle(theme.textSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .kardsCard(theme: theme, padding: 14)
    }

    private func cell(_ title: String, _ value: String, emphasized: Bool) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(theme.textSecondary)
            Text(value)
                .font(emphasized ? .title3.weight(.bold) : .subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(theme.textPrimary)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Live quote block for a stock item (card detail screen).
struct KardsItemQuotePanel: View {
    @Environment(AppContainer.self) private var container
    let item: StockItem

    @State private var quote: KardsQuote?
    @State private var isLoading = true

    var body: some View {
        let theme = container.surfaceTheme
        Group {
            if let quote {
                KardsPriceBar(
                    quote: quote,
                    theme: theme,
                    footnote: "Ajusté à l'état \(item.condition.code)" + (item.variant == .reverse ? " et à la version Reverse" : "")
                )
            } else if isLoading {
                ProgressView().frame(maxWidth: .infinity, minHeight: 60)
            } else {
                Text(item.language == .kr
                     ? "Aucune estimation pour cette carte coréenne. Saisis ta cote à la main."
                     : "Aucune cote trouvée pour cette carte.")
                    .font(.caption)
                    .foregroundStyle(theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .kardsCard(theme: theme, padding: 14)
            }
        }
        .task(id: item.id) {
            isLoading = true
            quote = await PricingService.fetchDetailedQuote(
                apiCardId: item.apiCardId,
                name: item.name,
                cardNumber: item.cardNumber,
                language: item.language,
                condition: item.condition,
                variant: item.variant,
                tcgdex: container.tcgdexService
            )
            isLoading = false
        }
    }
}

// MARK: - Catalog explorer (FR cards · KR cards · sealed)

struct KardsCatalogExplorerView: View {
    enum Scope: String, CaseIterable, Identifiable {
        case fr = "Cartes FR"
        case kr = "Cartes KR"
        case sealed = "Scellés"
        var id: String { rawValue }
        var language: CardLanguage { self == .kr ? .kr : .fr }
    }

    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    @State private var scope: Scope = .fr
    @State private var searchText = ""
    @State private var sets: [KardsCatalogSet] = []
    @State private var cards: [KardsCatalogCard] = []
    @State private var sealed: [KardsSealedProduct] = []
    @State private var sealedCategory: SealedCategory? = nil
    @State private var counts: (fr: Int, kr: Int, sealed: Int) = (0, 0, 0)
    @State private var manifest: KardsCatalogManifest?
    @State private var statusText: String?
    @State private var isUpdating = false

    var body: some View {
        let theme = container.surfaceTheme
        NavigationStack {
            ZStack {
                theme.canvas.ignoresSafeArea()
                content(theme: theme)
            }
            .navigationTitle("Base de données")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: scope == .sealed ? "Produit, extension" : "Nom, numéro 199/165, 리자몽")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await update() }
                    } label: {
                        if isUpdating { ProgressView() } else { Image(systemName: "arrow.down.circle") }
                    }
                    .disabled(isUpdating)
                    .accessibilityLabel("Mettre à jour la base")
                }
            }
            .task { await bootstrap() }
            .task(id: "\(scope.rawValue)|\(searchText)|\(sealedCategory?.rawValue ?? "")") {
                try? await Task.sleep(nanoseconds: 180_000_000)
                guard !Task.isCancelled else { return }
                await reload()
            }
        }
    }

    @ViewBuilder
    private func content(theme: KardsSurfaceTheme) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                Picker("Type", selection: $scope) {
                    ForEach(Scope.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)

                header(theme: theme)

                switch scope {
                case .sealed:
                    sealedFilters(theme: theme)
                    ForEach(sealed) { product in
                        NavigationLink {
                            KardsSealedDetailView(product: product)
                        } label: {
                            KardsSealedRow(product: product, theme: theme)
                        }
                        .buttonStyle(.plain)
                    }
                case .fr, .kr:
                    if searchText.trimmingCharacters(in: .whitespaces).isEmpty {
                        ForEach(sets) { set in
                            NavigationLink {
                                KardsCatalogSetView(set: set)
                            } label: {
                                setRow(set, theme: theme)
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        ForEach(cards) { card in
                            NavigationLink {
                                KardsCatalogCardDetailView(card: card)
                            } label: {
                                KardsCatalogCardRow(card: card, theme: theme)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    private func header(theme: KardsSurfaceTheme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(counts.fr.formatted()) cartes FR · \(counts.kr.formatted()) cartes KR · \(counts.sealed.formatted()) scellés")
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(theme.textPrimary)
            if scope == .kr {
                Text("Coréen : séries Soleil et Lune et Écarlate et Violet. Les cotes sont des estimations calculées depuis la cote japonaise (badge C).")
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)
            }
            if scope == .sealed {
                Text("Produits et cotes Cardmarket. Noms en anglais, cote toutes langues confondues.")
                    .font(.caption2)
                    .foregroundStyle(theme.textSecondary)
            }
            if let statusText {
                Text(statusText).font(.caption2).foregroundStyle(theme.textSecondary)
            } else if let manifest {
                Text("Base du \(manifest.generatedAt.prefix(10))").font(.caption2).foregroundStyle(theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sealedFilters(theme: KardsSurfaceTheme) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip("Tout", selected: sealedCategory == nil, theme: theme) { sealedCategory = nil }
                ForEach(SealedCategory.allCases) { category in
                    filterChip(category.label, selected: sealedCategory == category, theme: theme) {
                        sealedCategory = category
                    }
                }
            }
        }
    }

    private func filterChip(_ title: String, selected: Bool, theme: KardsSurfaceTheme, action: @escaping () -> Void) -> some View {
        let accent = theme.accent(for: container.activeWorkspace)
        return Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(selected ? accent : theme.textSecondary)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(selected ? accent.opacity(0.16) : theme.surfaceElevated, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func setRow(_ set: KardsCatalogSet, theme: KardsSurfaceTheme) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(set.name).font(.subheadline.weight(.semibold)).foregroundStyle(theme.textPrimary)
                Text(set.setId.uppercased()).font(.caption2).monospaced().foregroundStyle(theme.textSecondary)
            }
            Spacer()
            Text("\(set.cardCount)").font(.subheadline).monospacedDigit().foregroundStyle(theme.textSecondary)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(theme.textSecondary)
        }
        .frame(minHeight: 48)
        .kardsCard(theme: theme, padding: 12)
    }

    private func bootstrap() async {
        let engine = KardsCatalogEngine.shared
        let ready = await engine.ensureReady()
        if !ready { statusText = "Base absente. Touche la flèche pour la télécharger." }
        let cardCounts = await engine.counts()
        let sealedCount = await engine.sealedCount()
        counts = (cardCounts.fr, cardCounts.kr, sealedCount)
        manifest = await engine.installedManifest
    }

    private func reload() async {
        let engine = KardsCatalogEngine.shared
        switch scope {
        case .sealed:
            sealed = await engine.sealed(query: searchText, category: sealedCategory)
        case .fr, .kr:
            sets = await engine.sets(language: scope.language)
            cards = await engine.search(searchText, language: scope.language)
        }
    }

    private func update() async {
        isUpdating = true
        defer { isUpdating = false }
        switch await KardsCatalogEngine.shared.updateIfNeeded() {
        case .upToDate:
            statusText = "Base déjà à jour."
        case .updated(let newManifest):
            statusText = "Base mise à jour (\(newManifest.generatedAt.prefix(10)))."
            await bootstrap()
            await reload()
        case .failed(let reason):
            statusText = "Mise à jour impossible : \(reason)"
        }
    }
}

struct KardsCatalogCardRow: View {
    let card: KardsCatalogCard
    let theme: KardsSurfaceTheme

    var body: some View {
        HStack(spacing: 12) {
            AsyncCachedImage(urlString: card.imageURL.isEmpty ? nil : card.imageURL.replacingOccurrences(of: "/high.webp", with: "/low.webp"),
                             localFilename: nil, fallbackText: card.name, contentMode: .fit)
                .frame(width: 44, height: 62)
                .clipShape(RoundedRectangle(cornerRadius: 5))
            VStack(alignment: .leading, spacing: 2) {
                Text(card.name).font(.subheadline.weight(.semibold)).foregroundStyle(theme.textPrimary).lineLimit(1)
                if card.language == .kr, !card.nameFR.isEmpty {
                    Text(card.nameFR).font(.caption).foregroundStyle(theme.textSecondary).lineLimit(1)
                }
                Text("\(card.setName) · \(card.numberLabel)")
                    .font(.caption2).foregroundStyle(theme.textSecondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if let quote = card.quote {
                VStack(alignment: .trailing, spacing: 3) {
                    Text(quote.marketEUR.formatted(.currency(code: "EUR")))
                        .font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(theme.textPrimary)
                    KardsConfidenceBadge(confidence: quote.confidence)
                }
            }
        }
        .frame(minHeight: 62)
        .kardsCard(theme: theme, padding: 10)
    }
}

struct KardsCatalogSetView: View {
    @Environment(AppContainer.self) private var container
    let set: KardsCatalogSet
    @State private var cards: [KardsCatalogCard] = []

    private var pricedTotal: Double { cards.compactMap { $0.quote?.marketEUR }.reduce(0, +) }

    var body: some View {
        let theme = container.surfaceTheme
        ScrollView {
            LazyVStack(spacing: 10) {
                Text("\(cards.count) cartes · valeur du set complet \(pricedTotal.formatted(.currency(code: "EUR").precision(.fractionLength(0))))")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ForEach(cards) { card in
                    NavigationLink {
                        KardsCatalogCardDetailView(card: card)
                    } label: {
                        KardsCatalogCardRow(card: card, theme: theme)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .background(theme.canvas.ignoresSafeArea())
        .navigationTitle(set.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { cards = await KardsCatalogEngine.shared.cards(inSet: set.setId, language: set.language) }
    }
}

struct KardsCatalogCardDetailView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext

    let card: KardsCatalogCard
    @State private var twins: [KardsCatalogCard] = []
    @State private var added = false

    var body: some View {
        let theme = container.surfaceTheme
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                artwork(theme: theme)
                identity(theme: theme)
                if let quote = card.quote {
                    KardsPriceBar(quote: quote, theme: theme, footnote: "Référence état NM")
                } else {
                    Text("Pas de cote disponible pour cette carte.")
                        .font(.caption)
                        .foregroundStyle(theme.textSecondary)
                }
                twinsSection(theme: theme)
            }
            .padding(16)
            .padding(.bottom, 72)
        }
        .background(theme.canvas.ignoresSafeArea())
        .navigationTitle(card.name)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { addButton(theme: theme) }
        .task { twins = await KardsCatalogEngine.shared.twins(of: card) }
    }

    private func artwork(theme: KardsSurfaceTheme) -> some View {
        AsyncCachedImage(urlString: card.imageURL.isEmpty ? nil : card.imageURL,
                         localFilename: nil, fallbackText: card.name, contentMode: .fit)
            .aspectRatio(63.0 / 88.0, contentMode: .fit)
            .frame(maxWidth: 260)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .frame(maxWidth: .infinity)
    }

    private func identity(theme: KardsSurfaceTheme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(card.name).font(.title3.weight(.bold)).foregroundStyle(theme.textPrimary)
            if card.language == .kr {
                if !card.nameFR.isEmpty {
                    Text("En français : \(card.nameFR)").font(.subheadline).foregroundStyle(theme.textSecondary)
                }
                if !card.hasNativeName {
                    Text("Nom coréen non disponible, nom japonais affiché.")
                        .font(.caption2).foregroundStyle(theme.textSecondary)
                }
            }
            Text("\(card.setName) · \(card.numberLabel) · \(card.language.shortCode)")
                .font(.subheadline).foregroundStyle(theme.textSecondary)
            if !card.rarity.isEmpty {
                Text(card.rarity).font(.caption).foregroundStyle(theme.textSecondary)
            }
            if !card.illustrator.isEmpty {
                Text("Illustration : \(card.illustrator)").font(.caption).foregroundStyle(theme.textSecondary)
            }
        }
    }

    @ViewBuilder
    private func twinsSection(theme: KardsSurfaceTheme) -> some View {
        if !twins.isEmpty {
            Text(card.language == .kr ? "Même Pokémon, même illustrateur en français" : "Même Pokémon, même illustrateur en coréen")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.textPrimary)
                .padding(.top, 4)
            ForEach(twins) { twin in
                NavigationLink {
                    KardsCatalogCardDetailView(card: twin)
                } label: {
                    KardsCatalogCardRow(card: twin, theme: theme)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func addButton(theme: KardsSurfaceTheme) -> some View {
        let accent = theme.accent(for: container.activeWorkspace)
        return Button {
            addToStock()
        } label: {
            Label(added ? "Ajoutée au stock" : "Ajouter au stock", systemImage: added ? "checkmark" : "plus")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(theme.isLight ? Color.white : Color.black)
                .background(accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(added)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(theme.canvas)
    }

    private func addToStock() {
        let item = StockItem(
            stockBucket: card.language == .kr ? .binderKR : .binderFR,
            itemType: .singleCard,
            apiCardId: card.cardId,
            name: card.name,
            setId: card.setId,
            setName: card.setName,
            cardNumber: card.numberLabel,
            rarity: card.rarity,
            imageURLString: card.imageURL.isEmpty ? nil : card.imageURL,
            language: card.language,
            marketQuoteUnit: card.quote?.marketEUR ?? 0,
            lastQuoteUpdate: card.quote == nil ? nil : Date()
        )
        item.isPersonal = container.activeWorkspace == .perso
        modelContext.insert(item)
        try? modelContext.save()
        added = true
        Haptics.success()
        container.showKardsToast("\(card.name) ajoutée au stock") { [modelContext] in
            modelContext.delete(item)
            try? modelContext.save()
        }
    }
}

// MARK: - Sealed

/// Flat product photo of a sealed item. Falls back to the catalog photo with the same product name,
/// then to a neutral placeholder.
struct KardsSealedPhotoView: View {
    let name: String
    var imageURLString: String? = nil
    var localFilename: String? = nil
    let theme: KardsSurfaceTheme
    var height: CGFloat = 280

    @State private var catalogURL: String?

    private var resolvedURL: String? {
        if let imageURLString, !imageURLString.isEmpty { return imageURLString }
        return catalogURL
    }

    private var hasPhoto: Bool {
        resolvedURL != nil || !(localFilename ?? "").isEmpty
    }

    var body: some View {
        Group {
            if hasPhoto {
                AsyncCachedImage(urlString: resolvedURL, localFilename: localFilename,
                                 fallbackText: name, contentMode: .fit)
                    .padding(12)
                    // Product shots have a white studio background: keep the panel white on every surface.
                    .background(Color.white)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "shippingbox")
                        .font(.largeTitle)
                    Text("Pas de photo pour ce produit")
                        .font(.caption)
                }
                .foregroundStyle(theme.textSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(theme.surfaceElevated)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: hasPhoto ? height : 140)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .task(id: name) {
            guard (imageURLString ?? "").isEmpty, (localFilename ?? "").isEmpty else { return }
            catalogURL = await KardsCatalogEngine.shared.sealedImageURL(named: name)
        }
        .accessibilityLabel(hasPhoto ? "Photo de \(name)" : "Pas de photo pour \(name)")
    }
}

struct KardsSealedRow: View {
    let product: KardsSealedProduct
    let theme: KardsSurfaceTheme

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if product.imageURL.isEmpty {
                    Image(systemName: "shippingbox.fill")
                        .font(.title3)
                        .foregroundStyle(theme.textSecondary)
                } else {
                    AsyncCachedImage(urlString: product.imageURL.replacingOccurrences(of: "_in_1000x1000", with: "_200w"),
                                     localFilename: nil, fallbackText: product.name, contentMode: .fit)
                }
            }
            .frame(width: 48, height: 48)
            .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: 10))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(product.name).font(.subheadline.weight(.semibold)).foregroundStyle(theme.textPrimary).lineLimit(2)
                Text("\(product.category.label) · \(product.dateAdded.prefix(4))")
                    .font(.caption2).foregroundStyle(theme.textSecondary)
            }
            Spacer(minLength: 4)
            if let quote = product.quote {
                Text(quote.marketEUR.formatted(.currency(code: "EUR")))
                    .font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(theme.textPrimary)
            } else {
                Text("—").foregroundStyle(theme.textSecondary)
            }
        }
        .frame(minHeight: 48)
        .kardsCard(theme: theme, padding: 10)
    }
}

struct KardsSealedDetailView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL

    let product: KardsSealedProduct
    @State private var siblings: [KardsSealedProduct] = []
    @State private var added = false

    var body: some View {
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                KardsSealedPhotoView(name: product.name,
                                     imageURLString: product.imageURL.isEmpty ? nil : product.imageURL,
                                     theme: theme)

                Text(product.name).font(.title3.weight(.bold)).foregroundStyle(theme.textPrimary)
                Text("\(product.category.label) · \(product.expansionName)")
                    .font(.subheadline).foregroundStyle(theme.textSecondary)

                if let quote = product.quote {
                    KardsPriceBar(quote: quote, theme: theme, footnote: "Cote toutes langues confondues")
                } else {
                    Text("Pas de cote Cardmarket pour ce produit.")
                        .font(.caption).foregroundStyle(theme.textSecondary)
                }

                if let url = product.cardmarketURL {
                    Button {
                        openURL(url)
                    } label: {
                        Label("Voir sur Cardmarket", systemImage: "arrow.up.right.square")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .foregroundStyle(accent)
                            .background(accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                siblingsSection(theme: theme)
            }
            .padding(16)
            .padding(.bottom, 72)
        }
        .background(theme.canvas.ignoresSafeArea())
        .navigationTitle(product.category.label)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { addButton(theme: theme, accent: accent) }
        .task {
            siblings = await KardsCatalogEngine.shared.sealed(inExpansion: product.expansionId)
                .filter { $0.id != product.id }
        }
    }

    @ViewBuilder
    private func siblingsSection(theme: KardsSurfaceTheme) -> some View {
        if !siblings.isEmpty {
            Text("Même extension")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.textPrimary)
            ForEach(siblings.prefix(20)) { sibling in
                NavigationLink {
                    KardsSealedDetailView(product: sibling)
                } label: {
                    KardsSealedRow(product: sibling, theme: theme)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func addButton(theme: KardsSurfaceTheme, accent: Color) -> some View {
        Button {
            let item = StockItem(
                stockBucket: .sealedFR,
                itemType: .sealedProduct,
                name: product.name,
                setName: product.expansionName,
                imageURLString: product.imageURL.isEmpty ? nil : product.imageURL,
                sealedCategory: product.category,
                marketQuoteUnit: product.quote?.marketEUR ?? 0,
                lastQuoteUpdate: product.quote == nil ? nil : Date(),
                notes: "Cardmarket #\(product.productId)"
            )
            item.isPersonal = container.activeWorkspace == .perso
            modelContext.insert(item)
            try? modelContext.save()
            added = true
            Haptics.success()
        } label: {
            Label(added ? "Ajouté au stock" : "Ajouter au stock", systemImage: added ? "checkmark" : "plus")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(theme.isLight ? Color.white : Color.black)
                .background(accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(added)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(theme.canvas)
    }
}
