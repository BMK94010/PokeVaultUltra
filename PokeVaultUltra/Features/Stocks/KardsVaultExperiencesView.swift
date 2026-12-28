import SwiftUI
import SwiftData

struct Kards3DBinderView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @Query(
        filter: #Predicate<StockItem> { $0.quantity > 0 },
        sort: \StockItem.updatedAt,
        order: .reverse
    ) private var inStockItems: [StockItem]

    @State private var currentPage: Int = 0
    @State private var museumMode: Bool = false
    @State private var selectedItem: StockItem? = nil

    private static let slotsPerPage = 9

    private func scopedCards() -> [StockItem] {
        let workspace = container.activeWorkspace
        return inStockItems.filter {
            workspace.matches(isPersonal: $0.isPersonal) && $0.itemType == .singleCard
        }
    }

    private static func pageSlots(_ cards: [StockItem], page: Int) -> [StockItem?] {
        let slice: [StockItem?] = Array(cards.dropFirst(page * slotsPerPage).prefix(slotsPerPage))
        return slice + Array(repeating: nil, count: slotsPerPage - slice.count)
    }

    var body: some View {
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)
        let cards = scopedCards()
        let cardCount = cards.count
        let totalPages = max(1, (cardCount + Self.slotsPerPage - 1) / Self.slotsPerPage)
        let pageItems = Self.pageSlots(cards, page: currentPage)

        NavigationStack {
            ZStack {
                (museumMode ? Color.black : theme.canvas).ignoresSafeArea()

                VStack(spacing: 16) {
                    if !museumMode {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("CLASSEUR 3×3")
                                    .kardsFont(11, weight: .bold)
                                    .tracking(1.6)
                                    .foregroundStyle(accent)
                                Text("Page \(currentPage + 1) / \(totalPages) · \(cardCount) cartes")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(theme.textSecondary)
                            }
                            Spacer()
                            Button {
                                KardsMotion.animate(KardsMotion.spatial) { museumMode.toggle() }
                                Haptics.selection()
                            } label: {
                                Label("Musée", systemImage: "sparkles.tv")
                                    .font(.footnote.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(theme.surfaceElevated, in: Capsule())
                                    .foregroundStyle(theme.textPrimary)
                            }
                        }
                        .padding(.horizontal, 18)
                    }

                    // 3D Page Binder Sheet
                    KardsBinderPageTurner(currentPage: $currentPage, totalPages: totalPages) {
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
                                                fallbackText: item.name,
                                                maxPointSize: 180
                                            )
                                            .aspectRatio(0.715, contentMode: .fill)
                                            .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous)
                                                    .strokeBorder(.white.opacity(0.18), lineWidth: 0.7)
                                            )

                                            if !museumMode {
                                                Text(item.marketQuoteUnit.formattedEUR(fractionDigits: 0))
                                                    .lineLimit(1)
                                                    .minimumScaleFactor(0.75)
                                                    .kardsFont(9.5, weight: .bold)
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
                                    RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous)
                                        .fill((museumMode ? Color.white : theme.textPrimary).opacity(0.04))
                                        .aspectRatio(0.715, contentMode: .fit)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous)
                                                .strokeBorder((museumMode ? Color.white : theme.textPrimary).opacity(0.08), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                                        )
                                        .overlay(
                                            Text("#\(currentPage * 9 + slot + 1)")
                                                .kardsFont(10, weight: .medium)
                                                .foregroundStyle(theme.textSecondary.opacity(0.45))
                                        )
                                }
                            }
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous)
                                .fill(museumMode ? Color(white: 0.06) : theme.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous)
                                .strokeBorder(theme.zenithalHighlight, lineWidth: 0.8)
                        )
                    }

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
                            .font(.footnote.bold())
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                        } else {
                            Text("Glisser pour tourner la page")
                                .font(.footnote)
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

/// Owns the per-frame drag state so a page-turn gesture only re-renders the 3D effect,
/// not the parent binder (and its inventory filtering).
private struct KardsBinderPageTurner<Content: View>: View {
    @Binding var currentPage: Int
    let totalPages: Int
    @ViewBuilder let content: Content

    @State private var dragOffset: CGFloat = 0

    var body: some View {
        content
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
    }
}

// MARK: - 2. Tri Rapide Gestuel (Swipe Deck)
