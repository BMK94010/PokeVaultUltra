import SwiftUI
import SwiftData

struct KardsStockTriageSwipeView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<StockItem> { $0.quantity > 0 }, sort: \StockItem.updatedAt, order: .reverse)
    private var inStockItems: [StockItem]

    @State private var index: Int = 0
    @State private var lastActionSummary: String? = nil

    private var queue: [StockItem] {
        inStockItems.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) }
    }

    var body: some View {
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)
        let queue = self.queue

        NavigationStack {
            ZStack {
                KardsBackdrop()
                VStack(spacing: 18) {
                    HStack {
                        Text("TRI RAPIDE STOCK")
                            .kardsFont(11, weight: .bold)
                            .tracking(1.6)
                            .foregroundStyle(accent)
                        Spacer()
                        Text("\(min(index, queue.count)) / \(queue.count)")
                            .kardsFont(12, weight: .semibold)
                            .foregroundStyle(theme.textSecondary)
                    }
                    .padding(.horizontal, 20)

                    if index < queue.count {
                        let item = queue[index]
                        TriageSwipeCard(item: item, theme: theme, accent: accent) { mode in
                            applyTriage(item: item, mode: mode)
                        }
                        .id(item.persistentModelID)

                        // Accessible 1-tap buttons below card
                        HStack(spacing: 14) {
                            triageBtn(title: "Perso", icon: "heart.fill", color: KardsTokens.info) {
                                applyTriage(item: item, mode: .perso)
                            }
                            triageBtn(title: "Grading", icon: "shield.lefthalf.filled", color: KardsTokens.warning) {
                                applyTriage(item: item, mode: .grading)
                            }
                            triageBtn(title: "Vinted", icon: "tag.fill", color: KardsTokens.gain) {
                                applyTriage(item: item, mode: .vinted)
                            }
                        }
                        .padding(.horizontal, 22)
                    } else {
                        VStack(spacing: 12) {
                            Image(systemName: "checkmark.seal.fill")
                                .kardsFont(46)
                                .foregroundStyle(accent)
                            Text("Tri terminé")
                                .font(.title3.bold())
                                .foregroundStyle(theme.textPrimary)
                            Button("Recommencer") {
                                index = 0
                            }
                            .buttonStyle(KardsProminentStyle())
                            .tint(accent)
                        }
                        .frame(maxHeight: .infinity)
                    }

                    if let summary = lastActionSummary {
                        Text(summary)
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(theme.textSecondary)
                    }

                    Spacer(minLength: 8)
                }
                .padding(.top, 12)
            }
            .navigationTitle("Tri rapide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }

    fileprivate enum TriageChoice { case vinted, perso, grading }

    private func applyTriage(item: StockItem, mode: TriageChoice) {
        switch mode {
        case .vinted:
            item.isPersonal = false
            item.isListedOnVinted = true
            lastActionSummary = "\(item.name) → Pro / Vinted"
        case .perso:
            item.isPersonal = true
            lastActionSummary = "\(item.name) → Collection Perso"
        case .grading:
            if !item.notes.contains("[GRADING]") {
                item.notes = item.notes.isEmpty ? "[GRADING]" : "\(item.notes) [GRADING]"
            }
            lastActionSummary = "\(item.name) → File Grading"
        }
        item.updatedAt = Date()
        KardsPersistence.save(modelContext)
        KardsSoundHaptics.curveTick()
        KardsMotion.animate(KardsMotion.snappy) {
            index += 1
        }
    }

    private func triageBtn(title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.headline)
                Text(title)
                    .font(.footnote.weight(.semibold))
            }
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous).strokeBorder(color.opacity(0.32), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }
}

private extension KardsStockTriageSwipeView {
    /// Porte l'état du geste : les frames du drag ne ré-évaluent que la carte, pas la file du parent.
    struct TriageSwipeCard: View {
        let item: StockItem
        let theme: KardsSurfaceTheme
        let accent: Color
        let onDecision: (TriageChoice) -> Void

        @State private var offset: CGSize = .zero

        var body: some View {
            ZStack(alignment: .top) {
                VStack(spacing: 14) {
                    AsyncCachedImage(
                        urlString: item.imageURLString,
                        localFilename: item.localImageFilename,
                        fallbackText: item.name
                    )
                    .frame(height: 310)
                    .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))

                    VStack(spacing: 4) {
                        Text(item.name)
                            .font(.title3.bold())
                            .foregroundStyle(theme.textPrimary)
                            .lineLimit(1)
                        Text("\(item.setName) · \(item.language.shortCode) · \(item.condition.code)")
                            .font(.footnote)
                            .foregroundStyle(theme.textSecondary)
                        Text(String(format: "Cote %.2f €  ·  PRU %.2f €", item.marketQuoteUnit, item.purchasePriceUnit))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .kardsFont(13, weight: .bold)
                            .foregroundStyle(accent)
                            .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity)
                .kardsCard(theme: theme, radius: 24, padding: 18)

                // Decision stamp
                if offset.width > 45 {
                    decisionStamp("VINTED / PRO", color: KardsTokens.gain)
                } else if offset.width < -45 {
                    decisionStamp("GARDER PERSO", color: KardsTokens.info)
                } else if offset.height < -45 {
                    decisionStamp("À GRADER", color: KardsTokens.warning)
                }
            }
            .padding(.horizontal, 22)
            .offset(offset)
            .rotationEffect(.degrees(Double(offset.width / 22)))
            .gesture(
                DragGesture()
                    .onChanged { val in offset = val.translation }
                    .onEnded { val in
                        if val.translation.width > 100 {
                            settle(.vinted)
                        } else if val.translation.width < -100 {
                            settle(.perso)
                        } else if val.translation.height < -95 {
                            settle(.grading)
                        } else {
                            KardsMotion.animate(KardsMotion.snappy) { offset = .zero }
                        }
                    }
            )
        }

        private func settle(_ mode: TriageChoice) {
            onDecision(mode)
            KardsMotion.animate(KardsMotion.snappy) { offset = .zero }
        }

        private func decisionStamp(_ text: String, color: Color) -> some View {
            Text(text)
                .kardsFont(13, weight: .black)
                .foregroundStyle(color)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: KardsMetrics.rXS))
                .overlay(RoundedRectangle(cornerRadius: KardsMetrics.rXS).strokeBorder(color, lineWidth: 1.5))
                .padding(.top, 26)
        }
    }
}

// MARK: - 3. Mur de Cotes Terminal Boursier

struct KardsTerminalWallView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<StockItem> { $0.quantity > 0 }) private var inStockItems: [StockItem]

    enum SortCol: String, CaseIterable, Identifiable {
        case quote = "Cote"
        case margin = "Marge %"
        case pru = "PRU"
        case name = "Nom"
        var id: String { rawValue }
    }

    @State private var sortCol: SortCol = .quote
    @State private var search: String = ""

    private var rows: [StockItem] {
        let base = inStockItems.filter {
            container.activeWorkspace.matches(isPersonal: $0.isPersonal)
            && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.setName.localizedCaseInsensitiveContains(search))
        }
        return base.sorted { a, b in
            switch sortCol {
            case .quote: return a.marketQuoteUnit > b.marketQuoteUnit
            case .margin: return a.unrealizedProfitPercent > b.unrealizedProfitPercent
            case .pru: return a.purchasePriceUnit > b.purchasePriceUnit
            case .name: return a.name < b.name
            }
        }
    }

    var body: some View {
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)
        let rows = self.rows

        NavigationStack {
            ZStack {
                KardsBackdrop()
                VStack(spacing: 10) {
                    Picker("Tri", selection: $sortCol) {
                        ForEach(SortCol.allCases) { col in Text(col.rawValue).tag(col) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)

                    // Terminal Header
                    HStack {
                        Text("ACTIF").frame(maxWidth: .infinity, alignment: .leading)
                        Text("PRU").frame(width: 60, alignment: .trailing)
                        Text("COTE").frame(width: 66, alignment: .trailing)
                        Text("VAR").frame(width: 62, alignment: .trailing)
                    }
                    .kardsFont(10, weight: .bold)
                    .foregroundStyle(theme.textSecondary)
                    .padding(.horizontal, 18)

                    KardsOpticalDivider(theme: theme)

                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(rows) { item in
                                let pct = item.unrealizedProfitPercent
                                HStack(spacing: 8) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name)
                                            .kardsFont(13, weight: .semibold)
                                            .foregroundStyle(theme.textPrimary)
                                            .lineLimit(1)
                                        Text("\(item.language.shortCode) · \(item.condition.code) · ×\(item.quantity)")
                                            .kardsFont(10.5)
                                            .foregroundStyle(theme.textSecondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                    Text(String(format: "%.1f€", item.purchasePriceUnit))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                        .kardsFont(12)
                                        .foregroundStyle(theme.textSecondary)
                                        .frame(width: 60, alignment: .trailing)

                                    Text(String(format: "%.1f€", item.marketQuoteUnit))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                        .kardsFont(12.5, weight: .bold)
                                        .foregroundStyle(theme.textPrimary)
                                        .frame(width: 66, alignment: .trailing)

                                    Text(String(format: "%+.0f%%", pct))
                                        .kardsFont(11.5, weight: .bold)
                                        .foregroundStyle(pct >= 0 ? KardsTokens.gain : KardsTokens.loss)
                                        .frame(width: 62, alignment: .trailing)
                                }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                                KardsOpticalDivider(theme: theme)
                            }
                        }
                    }
                }
                .padding(.top, 8)
            }
            .searchable(text: $search, prompt: "Filtrer un actif ou une série…")
            .autocorrectionDisabled()
            .navigationTitle("Mur de cotes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("\(rows.count) lignes").font(.footnote.monospacedDigit()).foregroundStyle(accent)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}

// MARK: - 4. Flip 3D Recto/Verso + Comparateur Rideau Vertical Split-Screen
