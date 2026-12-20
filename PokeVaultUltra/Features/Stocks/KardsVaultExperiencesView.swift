import SwiftUI
import SwiftData

// MARK: - KARDS v11.0 Commercial Vault Experiences
// 1. Classeur 3×3 Feuilletable 3D  2. Tri Rapide Gestuel  3. Mur de Cotes Terminal  4. Flip 3D & Comparateur Rideau

struct Kards3DBinderView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \StockItem.updatedAt, order: .reverse) private var allItems: [StockItem]

    @State private var currentPage: Int = 0
    @State private var dragOffset: CGFloat = 0
    @State private var museumMode: Bool = false
    @State private var selectedItem: StockItem? = nil

    private var scopedCards: [StockItem] {
        allItems.filter {
            container.activeWorkspace.matches(isPersonal: $0.isPersonal)
            && $0.quantity > 0
            && $0.itemType == .singleCard
        }
    }

    private var totalPages: Int {
        max(1, Int(ceil(Double(scopedCards.count) / 9.0)))
    }

    private var pageItems: [StockItem?] {
        let start = currentPage * 9
        return (0..<9).map { idx in
            let i = start + idx
            return i < scopedCards.count ? scopedCards[i] : nil
        }
    }

    var body: some View {
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)

        NavigationStack {
            ZStack {
                (museumMode ? Color.black : theme.canvas).ignoresSafeArea()

                VStack(spacing: 16) {
                    if !museumMode {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("CLASSEUR 3×3")
                                    .kardsFont(11, weight: .bold, design: .monospaced)
                                    .tracking(1.6)
                                    .foregroundStyle(accent)
                                Text("Page \(currentPage + 1) / \(totalPages) · \(scopedCards.count) cartes")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(theme.textSecondary)
                            }
                            Spacer()
                            Button {
                                KardsMotion.animate(KardsMotion.spatial) { museumMode.toggle() }
                                Haptics.selection()
                            } label: {
                                Label("Musée", systemImage: "sparkles.tv")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(theme.surfaceElevated, in: Capsule())
                                    .foregroundStyle(theme.textPrimary)
                            }
                        }
                        .padding(.horizontal, 18)
                    }

                    // 3D Page Binder Sheet
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3),
                        spacing: 10
                    ) {
                        ForEach(0..<9, id: \.self) { slot in
                            if let item = pageItems[slot] {
                                Button {
                                    selectedItem = item
                                    Haptics.selection()
                                } label: {
                                    ZStack(alignment: .bottomLeading) {
                                        AsyncCachedImage(
                                            urlString: item.imageURLString,
                                            localFilename: item.localImageFilename,
                                            fallbackText: item.name
                                        )
                                        .aspectRatio(0.715, contentMode: .fill)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .strokeBorder(.white.opacity(0.18), lineWidth: 0.7)
                                        )

                                        if !museumMode {
                                            Text(String(format: "%.0f €", item.marketQuoteUnit))
                                                .kardsFont(9.5, weight: .bold, design: .monospaced)
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 3)
                                                .background(Color.black.opacity(0.72), in: Capsule())
                                                .padding(5)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            } else {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill((museumMode ? Color.white : theme.textPrimary).opacity(0.04))
                                    .aspectRatio(0.715, contentMode: .fit)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder((museumMode ? Color.white : theme.textPrimary).opacity(0.08), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                    )
                                    .overlay(
                                        Text("#\(currentPage * 9 + slot + 1)")
                                            .kardsFont(10, weight: .medium, design: .monospaced)
                                            .foregroundStyle(theme.textSecondary.opacity(0.45))
                                    )
                            }
                        }
                    }
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(museumMode ? Color(white: 0.06) : theme.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(theme.zenithalHighlight, lineWidth: 0.8)
                    )
                    .rotation3DEffect(
                        .degrees(Double(dragOffset / 18)),
                        axis: (x: 0, y: 1, z: 0),
                        perspective: 0.55
                    )
                    .offset(x: dragOffset * 0.25)
                    .padding(.horizontal, 16)
                    .gesture(
                        DragGesture()
                            .onChanged { val in dragOffset = val.translation.width }
                            .onEnded { val in
                                KardsMotion.animate(KardsMotion.spatial) {
                                    if val.translation.width < -65 && currentPage < totalPages - 1 {
                                        currentPage += 1
                                        KardsSoundHaptics.curveTick()
                                    } else if val.translation.width > 65 && currentPage > 0 {
                                        currentPage -= 1
                                        KardsSoundHaptics.curveTick()
                                    }
                                    dragOffset = 0
                                }
                            }
                    )

                    // Page stepper
                    HStack(spacing: 18) {
                        Button {
                            KardsMotion.animate(KardsMotion.snappy) { currentPage = max(0, currentPage - 1) }
                            KardsSoundHaptics.curveTick()
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.headline)
                                .frame(width: 44, height: 44)
                                .background(theme.surfaceElevated, in: Circle())
                        }
                        .accessibilityLabel("Précédent")
                        .disabled(currentPage == 0)

                        if museumMode {
                            Button("Quitter Musée") {
                                KardsMotion.animate(KardsMotion.spatial) { museumMode = false }
                            }
                            .font(.caption.bold())
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                        } else {
                            Text("Glisser pour tourner la page")
                                .font(.caption)
                                .foregroundStyle(theme.textSecondary)
                        }

                        Button {
                            KardsMotion.animate(KardsMotion.snappy) { currentPage = min(totalPages - 1, currentPage + 1) }
                            KardsSoundHaptics.curveTick()
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.headline)
                                .frame(width: 44, height: 44)
                                .background(theme.surfaceElevated, in: Circle())
                        }
                        .accessibilityLabel("Suivant")
                        .disabled(currentPage >= totalPages - 1)
                    }
                    .foregroundStyle(museumMode ? .white : theme.textPrimary)

                    Spacer(minLength: 8)
                }
                .padding(.top, 10)
            }
            .navigationTitle("Classeur")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermer") { dismiss() }
                }
            }
            .sheet(item: $selectedItem) { item in
                KardsCardFlipAndCompareView(item: item)
            }
        }
    }
}

// MARK: - 2. Tri Rapide Gestuel (Swipe Deck)

struct KardsStockTriageSwipeView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \StockItem.updatedAt, order: .reverse) private var allItems: [StockItem]

    @State private var index: Int = 0
    @State private var offset: CGSize = .zero
    @State private var lastActionSummary: String? = nil

    private var queue: [StockItem] {
        allItems.filter { $0.quantity > 0 && container.activeWorkspace.matches(isPersonal: $0.isPersonal) }
    }

    var body: some View {
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)

        NavigationStack {
            ZStack {
                theme.canvas.ignoresSafeArea()

                VStack(spacing: 18) {
                    HStack {
                        Text("TRI RAPIDE STOCK")
                            .kardsFont(11, weight: .bold, design: .monospaced)
                            .tracking(1.6)
                            .foregroundStyle(accent)
                        Spacer()
                        Text("\(min(index, queue.count)) / \(queue.count)")
                            .kardsFont(12, weight: .semibold, design: .monospaced)
                            .foregroundStyle(theme.textSecondary)
                    }
                    .padding(.horizontal, 20)

                    if index < queue.count {
                        let item = queue[index]
                        ZStack(alignment: .top) {
                            VStack(spacing: 14) {
                                AsyncCachedImage(
                                    urlString: item.imageURLString,
                                    localFilename: item.localImageFilename,
                                    fallbackText: item.name
                                )
                                .frame(height: 310)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                                VStack(spacing: 4) {
                                    Text(item.name)
                                        .font(.title3.bold())
                                        .foregroundStyle(theme.textPrimary)
                                        .lineLimit(1)
                                    Text("\(item.setName) · \(item.language.shortCode) · \(item.condition.code)")
                                        .font(.caption)
                                        .foregroundStyle(theme.textSecondary)
                                    Text(String(format: "Cote %.2f €  ·  PRU %.2f €", item.marketQuoteUnit, item.purchasePriceUnit))
                                        .kardsFont(13, weight: .bold, design: .monospaced)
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
                                        applyTriage(item: item, mode: .vinted)
                                    } else if val.translation.width < -100 {
                                        applyTriage(item: item, mode: .perso)
                                    } else if val.translation.height < -95 {
                                        applyTriage(item: item, mode: .grading)
                                    } else {
                                        KardsMotion.animate(KardsMotion.snappy) { offset = .zero }
                                    }
                                }
                        )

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
                            .font(.caption.monospaced())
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

    private enum TriageChoice { case vinted, perso, grading }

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
        try? modelContext.save()
        KardsSoundHaptics.curveTick()
        KardsMotion.animate(KardsMotion.snappy) {
            offset = .zero
            index += 1
        }
    }

    private func decisionStamp(_ text: String, color: Color) -> some View {
        Text(text)
            .kardsFont(13, weight: .black, design: .monospaced)
            .foregroundStyle(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(color, lineWidth: 1.5))
            .padding(.top, 26)
    }

    private func triageBtn(title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.headline)
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(color.opacity(0.32), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 3. Mur de Cotes Terminal Boursier

struct KardsTerminalWallView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @Query private var allItems: [StockItem]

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
        let base = allItems.filter {
            $0.quantity > 0
            && container.activeWorkspace.matches(isPersonal: $0.isPersonal)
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

        NavigationStack {
            ZStack {
                theme.canvas.ignoresSafeArea()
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
                    .kardsFont(10, weight: .bold, design: .monospaced)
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
                                            .kardsFont(10.5, design: .monospaced)
                                            .foregroundStyle(theme.textSecondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                    Text(String(format: "%.1f€", item.purchasePriceUnit))
                                        .kardsFont(12, design: .monospaced)
                                        .foregroundStyle(theme.textSecondary)
                                        .frame(width: 60, alignment: .trailing)

                                    Text(String(format: "%.1f€", item.marketQuoteUnit))
                                        .kardsFont(12.5, weight: .bold, design: .monospaced)
                                        .foregroundStyle(theme.textPrimary)
                                        .frame(width: 66, alignment: .trailing)

                                    Text(String(format: "%+.0f%%", pct))
                                        .kardsFont(11.5, weight: .bold, design: .monospaced)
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
            .navigationTitle("Mur de cotes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("\(rows.count) lignes").font(.caption.monospaced()).foregroundStyle(accent)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}

// MARK: - 4. Flip 3D Recto/Verso + Comparateur Rideau Vertical Split-Screen

struct KardsCardFlipAndCompareView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    let item: StockItem

    @State private var isFlipped: Bool = false
    @State private var compareMode: Bool = false
    @State private var curtainRatio: CGFloat = 0.5
    @State private var macroLoupePoint: CGPoint? = nil

    var body: some View {
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)

        NavigationStack {
            ZStack {
                theme.canvas.ignoresSafeArea()
                VStack(spacing: 18) {
                    Picker("Mode", selection: $compareMode) {
                        Text("Flip 3D Recto/Verso").tag(false)
                        Text("Comparateur Rideau").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)

                    if compareMode {
                        GeometryReader { geo in
                            let w = geo.size.width
                            let h = geo.size.height
                            let splitX = max(24, min(w - 24, w * curtainRatio))

                            ZStack {
                                // Right layer: Official Scan
                                AsyncCachedImage(urlString: item.imageURLString, localFilename: nil, fallbackText: item.name)
                                    .frame(width: w, height: h)
                                    .clipped()

                                // Left layer: Local real photo clipped to splitX
                                AsyncCachedImage(urlString: nil, localFilename: item.localImageFilename, fallbackText: "Photo locale")
                                    .frame(width: w, height: h)
                                    .clipped()
                                    .mask(
                                        HStack(spacing: 0) {
                                            Rectangle().frame(width: splitX)
                                            Spacer(minLength: 0)
                                        }
                                    )

                                // Vertical curtain handle
                                Rectangle()
                                    .fill(.white)
                                    .frame(width: 2, height: h)
                                    .position(x: splitX, y: h / 2)

                                Circle()
                                    .fill(accent)
                                    .frame(width: 34, height: 34)
                                    .overlay(Image(systemName: "arrow.left.and.right").font(.caption.bold()).foregroundStyle(.white))
                                    .shadow(radius: 6)
                                    .position(x: splitX, y: h / 2)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { val in
                                        curtainRatio = max(0.08, min(0.92, val.location.x / max(w, 1)))
                                    }
                            )
                        }
                        .frame(height: 390)
                        .padding(.horizontal, 24)

                        Text("Gauche : Photo réelle · Droite : Scan officiel")
                            .font(.caption.monospaced())
                            .foregroundStyle(theme.textSecondary)
                    } else {
                        ZStack {
                            if !isFlipped {
                                GeometryReader { geo in
                                    ZStack {
                                        AsyncCachedImage(
                                            urlString: item.imageURLString,
                                            localFilename: item.localImageFilename,
                                            fallbackText: item.name
                                        )
                                        .frame(width: geo.size.width, height: geo.size.height)
                                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))

                                        // Loupe Macro ×4 while holding finger
                                        if let pt = macroLoupePoint {
                                            AsyncCachedImage(
                                                urlString: item.imageURLString,
                                                localFilename: item.localImageFilename,
                                                fallbackText: item.name
                                            )
                                            .frame(width: geo.size.width, height: geo.size.height)
                                            .scaleEffect(3.4, anchor: UnitPoint(
                                                x: max(0, min(1, pt.x / max(geo.size.width, 1))),
                                                y: max(0, min(1, pt.y / max(geo.size.height, 1)))
                                            ))
                                            .frame(width: 112, height: 112)
                                            .clipShape(Circle())
                                            .overlay(Circle().strokeBorder(accent, lineWidth: 2.5))
                                            .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
                                            .position(x: pt.x, y: max(60, pt.y - 78))
                                            .allowsHitTesting(false)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                    .gesture(
                                        DragGesture(minimumDistance: 12)
                                            .onChanged { val in macroLoupePoint = val.location }
                                            .onEnded { _ in macroLoupePoint = nil }
                                    )
                                }
                                .frame(height: 390)
                            } else {
                                VStack(spacing: 14) {
                                    KardsMonogram(size: 46, accent: accent)
                                    Text("VERSO & CONTRÔLE")
                                        .kardsFont(12, weight: .bold, design: .monospaced)
                                        .tracking(2)
                                        .foregroundStyle(accent)
                                    Text(item.name)
                                        .font(.headline)
                                        .foregroundStyle(theme.textPrimary)
                                    Text("État : \(item.condition.label) · Langue : \(item.language.label)")
                                        .font(.caption)
                                        .foregroundStyle(theme.textSecondary)
                                    Text("Emplacement : \(item.storageLocation.isEmpty ? "Non assigné" : item.storageLocation)")
                                        .font(.caption.monospaced())
                                        .foregroundStyle(theme.textPrimary)
                                    Text(String(format: "PRU %.2f €  ·  Cote %.2f €", item.purchasePriceUnit, item.marketQuoteUnit))
                                        .font(.subheadline.bold().monospaced())
                                        .foregroundStyle(accent)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 390)
                                .kardsCard(theme: theme, radius: 20, padding: 20, borderTint: accent)
                                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                            }
                        }
                        .padding(.horizontal, 28)
                        .rotation3DEffect(.degrees(isFlipped ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                        .onTapGesture {
                            KardsMotion.animate(KardsMotion.spatial) { isFlipped.toggle() }
                            KardsSoundHaptics.curveTick()
                        }

                        Text("Touche pour retourner en 3D · Glisse le doigt pour la Loupe Macro ×4")
                            .font(.caption)
                            .foregroundStyle(theme.textSecondary)
                    }

                    Spacer()
                }
                .padding(.top, 12)
            }
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}
