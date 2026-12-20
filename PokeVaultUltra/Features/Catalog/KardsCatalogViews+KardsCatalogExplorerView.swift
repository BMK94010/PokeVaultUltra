import SwiftUI
import SwiftData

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
            .navigationTitle("Base de cartes et scellés")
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
                    .font(.caption)
                    .foregroundStyle(theme.textSecondary)
            }
            if scope == .sealed {
                Text("Produits et cotes Cardmarket. Noms en anglais, cote toutes langues confondues.")
                    .font(.caption)
                    .foregroundStyle(theme.textSecondary)
            }
            if let statusText {
                Text(statusText).font(.caption).foregroundStyle(theme.textSecondary)
            } else if let manifest {
                Text("Base du \(manifest.generatedAt.prefix(10))").font(.caption).foregroundStyle(theme.textSecondary)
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
                .font(.footnote.weight(.semibold))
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
                Text(set.setId.uppercased()).font(.caption).monospacedDigit().foregroundStyle(theme.textSecondary)
            }
            Spacer()
            Text("\(set.cardCount)").font(.subheadline).monospacedDigit().foregroundStyle(theme.textSecondary)
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(theme.textSecondary)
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
                .frame(width: 56, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(card.name).kardsText(.body).fontWeight(.semibold).foregroundStyle(theme.textPrimary).lineLimit(1)
                if card.language == .kr, !card.nameFR.isEmpty {
                    Text(card.nameFR).kardsText(.caption).foregroundStyle(theme.textSecondary).lineLimit(1)
                }
                Text("\(card.setName) · \(card.numberLabel)")
                    .kardsText(.caption).foregroundStyle(theme.textSecondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if let quote = card.quote {
                VStack(alignment: .trailing, spacing: 3) {
                    Text(quote.marketEUR.formatted(.currency(code: "EUR")))
                        .kardsText(.amountS).foregroundStyle(theme.textPrimary)
                    KardsConfidenceBadge(confidence: quote.confidence)
                }
            }
        }
        .frame(minHeight: 78)
        .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
        .accessibilityElement(children: .combine)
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
