import SwiftUI
import SwiftData

// MARK: - Predictive Dynamic Command Bar (Idea #1 · v8.0)

enum PredictiveChipAction: Identifiable, Equatable, Sendable {
    case prepareParcels(count: Int)
    case editLatestVideo(videoID: UUID)
    case raiseUnderpricedCards(count: Int)
    case openDevinScanner(channel: DevinCardChannel)
    case openBrocanteStealth

    var id: String {
        switch self {
        case .prepareParcels(let c): return "parcels_\(c)"
        case .editLatestVideo(let id): return "vid_\(id.uuidString)"
        case .raiseUnderpricedCards(let c): return "arb_\(c)"
        case .openDevinScanner(let ch): return "devin_\(ch.rawValue)"
        case .openBrocanteStealth: return "brocante"
        }
    }

    var title: String {
        switch self {
        case .prepareParcels(let c): return "Préparer \(c) colis"
        case .editLatestVideo: return "Monter vidéo 9:16"
        case .raiseUnderpricedCards(let c): return "Arbitrage +\(c) cartes"
        case .openDevinScanner(let ch): return "Devin \(ch.rawValue)"
        case .openBrocanteStealth: return "Mode Brocante"
        }
    }

    var icon: String {
        switch self {
        case .prepareParcels: return "shippingbox.fill"
        case .editLatestVideo: return "wand.and.stars"
        case .raiseUnderpricedCards: return "bolt.badge.a.fill"
        case .openDevinScanner: return "sparkles"
        case .openBrocanteStealth: return "banknote.fill"
        }
    }
}

enum PredictiveChipEngine {
    nonisolated static func topChips(
        pendingParcels: Int,
        underpricedCount: Int,
        latestUneditedVideoID: UUID?,
        preferJapaneseChannel: Bool
    ) -> [PredictiveChipAction] {
        var result: [PredictiveChipAction] = []
        if pendingParcels > 0 { result.append(.prepareParcels(count: pendingParcels)) }
        if underpricedCount > 0 { result.append(.raiseUnderpricedCards(count: underpricedCount)) }
        if let vid = latestUneditedVideoID { result.append(.editLatestVideo(videoID: vid)) }
        result.append(.openDevinScanner(channel: preferJapaneseChannel ? .jp : .fr))
        result.append(.openBrocanteStealth)
        return Array(result.prefix(3))
    }
}

struct DynamicCommandBarSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppContainer.self) private var container
    @Query(sort: \StockItem.updatedAt, order: .reverse) private var items: [StockItem]
    @Query private var parcels: [Parcel]

    @State private var query: String = ""
    @State private var showDevinAI = false
    @State private var showIntelligence = false
    @State private var showBrocante = false
    @State private var showListings = false

    private var chips: [PredictiveChipAction] {
        let pending = parcels.filter { $0.status == .toPrepare }.count
        let underpriced = items.filter { $0.quantity > 0 && $0.targetSalePriceUnit > 0 && $0.marketQuoteUnit >= $0.targetSalePriceUnit * 1.15 }.count
        let latestVid = SocialVideoCloudStore.shared.videos.first(where: { !$0.isEditedWithAI })?.id
        return PredictiveChipEngine.topChips(
            pendingParcels: pending,
            underpricedCount: underpriced,
            latestUneditedVideoID: latestVid,
            preferJapaneseChannel: items.filter { $0.language == .jp }.count > items.filter { $0.language == .fr }.count
        )
    }

    private var matchingItems: [StockItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return Array(items.prefix(6)) }
        return items.filter {
            $0.name.lowercased().contains(q) ||
            $0.setName.lowercased().contains(q) ||
            $0.language.shortCode.lowercased().contains(q)
        }.prefix(10).map { $0 }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    KardsField(placeholder: "Rechercher carte, série, JP, outil, action…", text: $query, icon: "magnifyingglass")

                    // Predictive Action Chips
                    VStack(alignment: .leading, spacing: 8) {
                        Text("ACTIONS PRÉDICTIVES")
                            .font(.caption.bold())
                            .foregroundStyle(KardsTokens.textSecondary)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(chips) { chip in
                                    Button {
                                        handleChip(chip)
                                    } label: {
                                        Label(chip.title, systemImage: chip.icon)
                                            .font(.footnote.bold())
                                            .foregroundStyle(KardsTokens.onAccent)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 9)
                                            .background(KardsTokens.accent(container.activeWorkspace), in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    // Instant Power Shortcuts
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        shortcutTile("Devin IA FR/JP", icon: "sparkles", tint: KardsTokens.info) { showDevinAI = true }
                        shortcutTile("Intelligence (10)", icon: "brain.head.profile", tint: KardsTokens.accent()) { showIntelligence = true }
                        shortcutTile("Mode Brocante", icon: "banknote.fill", tint: KardsTokens.warning) { showBrocante = true }
                        shortcutTile("Fiches Pro/Perso", icon: "doc.text.fill", tint: KardsTokens.gain) { showListings = true }
                    }

                    // Live Stock Matches
                    if !matchingItems.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(query.isEmpty ? "STOCK RÉCENT" : "RÉSULTATS (\(matchingItems.count))")
                                .font(.caption.bold())
                                .foregroundStyle(KardsTokens.textSecondary)
                            ForEach(matchingItems) { item in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name).font(.subheadline.bold())
                                        Text("\(item.setName) · \(item.language.shortCode) · \(item.condition.code) · \(item.isPersonal ? "Perso" : "Pro")")
                                            .font(.caption)
                                            .foregroundStyle(KardsTokens.textSecondary)
                                    }
                                    Spacer()
                                    KardsNumericText(
                                        value: String(format: "%.2f €", item.marketQuoteUnit).replacingOccurrences(of: ".", with: ","),
                                        font: .caption.bold(),
                                        color: KardsTokens.warning
                                    )
                                }
                                .kardsCard(padding: 11, radius: 13)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(KardsTokens.canvas.ignoresSafeArea())
            .navigationTitle("Commande rapide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .sheet(isPresented: $showDevinAI) { SuperVisionAIView() }
            .sheet(isPresented: $showIntelligence) { ProIntelligenceSuiteView() }
            .sheet(isPresented: $showBrocante) { BrocanteStealthCounterView() }
            .sheet(isPresented: $showListings) { ProductListingGeneratorView() }
        }
    }

    private func shortcutTile(_ title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundStyle(tint)
                Text(title).font(.footnote.bold()).foregroundStyle(KardsTokens.text)
                Spacer()
            }
            .kardsCard(padding: 12, radius: 14, tint: tint)
        }
        .buttonStyle(.plain)
    }

    private func handleChip(_ chip: PredictiveChipAction) {
        Haptics.selection()
        switch chip {
        case .prepareParcels:
            container.selectedTab = .sales
            dismiss()
        case .editLatestVideo:
            container.selectedTab = .social
            dismiss()
        case .raiseUnderpricedCards:
            showIntelligence = true
        case .openDevinScanner(let ch):
            DevinCardExpertService.shared.selectedChannel = ch
            showDevinAI = true
        case .openBrocanteStealth:
            showBrocante = true
        }
    }
}
