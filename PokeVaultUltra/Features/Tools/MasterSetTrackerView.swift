import SwiftUI
import SwiftData

/// SOTA Master Set Engine 3×3 — cross-references your SwiftData StockItems against every extension (30th first!)
struct MasterSetTrackerView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var stockItems: [StockItem]

    enum FilterMode: String, CaseIterable, Identifiable {
        case all = "Toutes"
        case owned = "Possédées"
        case missing = "Manquantes"
        var id: String { rawValue }
    }

    @State private var selectedSetId: String = PriorityBlocksCatalog.shared.availableSets.first?.id ?? ""
    @State private var filter: FilterMode = .all
    @State private var completionCost: CompletionCost?

    struct CompletionCost {
        let missing: Int
        let unpriced: Int
        let total: Double
        let priciest: (name: String, price: Double)?
    }

    /// Market price of every card of the set that is not in stock.
    private func loadCompletionCost() async {
        let cards = await KardsCatalogEngine.shared.cards(inSet: selectedSetId, language: .fr)
        guard !cards.isEmpty else { completionCost = nil; return }
        let owned = ownedCardIds
        let missing = cards.filter { !owned.contains($0.cardId.lowercased()) }
        let priced = missing.compactMap { card in card.quote.map { (name: card.name, price: $0.marketEUR) } }
        completionCost = CompletionCost(
            missing: missing.count,
            unpriced: missing.count - priced.count,
            total: priced.reduce(0) { $0 + $1.price },
            priciest: priced.max { $0.price < $1.price }
        )
    }

    private var sets: [CatalogSetOption] {
        PriorityBlocksCatalog.shared.availableSets
    }

    private var ownedCardIds: Set<String> {
        Set(stockItems.filter { $0.quantity > 0 }.compactMap { $0.apiCardId?.lowercased() })
    }

    private var setEntries: [PriorityCatalogEntry] {
        PriorityBlocksCatalog.shared.entries(inSet: selectedSetId)
    }

    private var ownedCount: Int {
        setEntries.filter { ownedCardIds.contains($0.id.lowercased()) }.count
    }

    private var filteredEntries: [PriorityCatalogEntry] {
        switch filter {
        case .all: return setEntries
        case .owned: return setEntries.filter { ownedCardIds.contains($0.id.lowercased()) }
        case .missing: return setEntries.filter { !ownedCardIds.contains($0.id.lowercased()) }
        }
    }

    private var completionPct: Double {
        guard !setEntries.isEmpty else { return 0 }
        return Double(ownedCount) / Double(setEntries.count)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if !PriorityBlocksCatalog.shared.isReady {
                        ProgressView("Chargement du catalogue…")
                            .tint(KardsTokens.accent())
                            .frame(maxWidth: .infinity)
                            .kardsCard()
                    }
                    // Set Picker & Progress Header
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("Extension", selection: $selectedSetId) {
                            ForEach(sets) { opt in
                                Text("\(opt.name) (\(opt.id.uppercased())) · \(opt.cardCount)").tag(opt.id)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(KardsTokens.accent())

                        HStack {
                            Text("\(ownedCount) / \(setEntries.count) cartes")
                                .font(KardsFont.cardTitle)
                                .foregroundStyle(KardsTokens.text)
                            Spacer()
                            Text("\(Int((completionPct * 100).rounded())) %")
                                .font(KardsFont.cardTitle)
                                .foregroundStyle(KardsTokens.gain)
                        }

                        ProgressView(value: completionPct)
                            .tint(KardsTokens.gain)

                        if let cost = completionCost {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text("Coût pour finir le set")
                                        .font(.subheadline)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                    Spacer()
                                    Text(cost.total.formattedEUR())
                                        .font(.subheadline.weight(.bold))
                                        .monospacedDigit()
                                        .foregroundStyle(KardsTokens.text)
                                }
                                Text(cost.unpriced > 0
                                     ? "\(cost.missing) cartes manquantes, dont \(cost.unpriced) sans cote (non comptées). Cotes Cardmarket état NM."
                                     : "\(cost.missing) cartes manquantes. Cotes Cardmarket état NM.")
                                    .font(.caption)
                                    .foregroundStyle(KardsTokens.textSecondary)
                                if let priciest = cost.priciest {
                                    Text("La plus chère : \(priciest.name) (\(priciest.price.formattedEUR()))")
                                        .font(.caption)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                }
                            }
                        }

                        Picker("Filtre", selection: $filter) {
                            ForEach(FilterMode.allCases) { f in
                                Text(f.rawValue).tag(f)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(14)
                    .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))

                    // 3×3 Virtual Binder Grid
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3),
                        spacing: 10
                    ) {
                        ForEach(filteredEntries) { entry in
                            let owned = ownedCardIds.contains(entry.id.lowercased())
                            VStack(spacing: 4) {
                                ZStack(alignment: .topTrailing) {
                                    AsyncCachedImage(urlString: entry.highImageURL ?? entry.lowImageURL, localFilename: nil, fallbackText: entry.n)
                                        .frame(height: 122)
                                        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous))
                                        .opacity(owned ? 1.0 : 0.32)
                                        .saturation(owned ? 1.0 : 0.15)

                                    Image(systemName: owned ? "checkmark.circle.fill" : "circle.dashed")
                                        .font(.footnote)
                                        .foregroundStyle(owned ? KardsTokens.gain : KardsTokens.textSecondary)
                                        .padding(4)
                                }
                                Text("#\(entry.l) \(entry.n)")
                                    .kardsFont(10, weight: .semibold)
                                    .foregroundStyle(owned ? KardsTokens.text : KardsTokens.textSecondary)
                                    .lineLimit(1)
                                if let r = entry.r, !r.isEmpty {
                                    Text(r)
                                        .kardsFont(8)
                                        .foregroundStyle(KardsTokens.warning)
                                        .lineLimit(1)
                                }
                            }
                            .padding(6)
                            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                        }
                    }
                }
                .padding(14)
            }
            .background(KardsBackdrop())
            .task {
                await PriorityBlocksCatalog.shared.load()
                if let first = sets.first, !sets.contains(where: { $0.id == selectedSetId }) {
                    selectedSetId = first.id
                }
            }
            .task(id: "\(selectedSetId)|\(ownedCount)") { await loadCompletionCost() }
            .navigationTitle("Master set")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}
