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

    @State private var selectedSetId: String = PriorityBlocksCatalog.shared.availableSets.first?.id ?? "30th"
    @State private var filter: FilterMode = .all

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
                    // Set Picker & Progress Header
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("Extension", selection: $selectedSetId) {
                            ForEach(sets) { opt in
                                Text("\(opt.name) (\(opt.id.uppercased())) · \(opt.cardCount)").tag(opt.id)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(PVTheme.accentPrimary)

                        HStack {
                            Text("\(ownedCount) / \(setEntries.count) cartes")
                                .font(PVTypography.cardTitle)
                                .foregroundStyle(PVTheme.textPrimary)
                            Spacer()
                            Text("\(Int((completionPct * 100).rounded())) %")
                                .font(PVTypography.cardTitle)
                                .foregroundStyle(PVTheme.positive)
                        }

                        ProgressView(value: completionPct)
                            .tint(PVTheme.positive)

                        Picker("Filtre", selection: $filter) {
                            ForEach(FilterMode.allCases) { f in
                                Text(f.rawValue).tag(f)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(14)
                    .background(PVTheme.bgSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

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
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                        .opacity(owned ? 1.0 : 0.32)
                                        .saturation(owned ? 1.0 : 0.15)

                                    Image(systemName: owned ? "checkmark.circle.fill" : "circle.dashed")
                                        .font(.caption)
                                        .foregroundStyle(owned ? PVTheme.positive : PVTheme.textSecondary)
                                        .padding(4)
                                }
                                Text("#\(entry.l) \(entry.n)")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(owned ? PVTheme.textPrimary : PVTheme.textSecondary)
                                    .lineLimit(1)
                                if let r = entry.r, !r.isEmpty {
                                    Text(r)
                                        .font(.system(size: 8))
                                        .foregroundStyle(Color.yellow)
                                        .lineLimit(1)
                                }
                            }
                            .padding(6)
                            .background(PVTheme.bgSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
                .padding(14)
            }
            .background(PVTheme.bgPrimary.ignoresSafeArea())
            .navigationTitle("Master Set 3×3")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}
