import SwiftUI

/// What the search shows before anything is typed, and how each result opens.
extension KardsSearchView {
    static let defaultSuggestions: [KardsPortalDestination] = [
        .thermalCropper, .bluetoothPrinter, .photoStudio, .repricing, .parcels, .fiscal
    ]

    var recentSearches: [String] {
        recentSearchesRaw.split(separator: "\n").map(String.init)
    }

    private var recentTools: [KardsPortalToolItem] {
        recentToolIdsRaw.split(separator: ",").compactMap { KardsFeatureCatalog.tool(id: String($0)) }
    }

    private var predictiveChips: [PredictiveChipAction] {
        let pending = parcels.filter { $0.status == .toPrepare }.count
        let underpriced = items.filter {
            $0.quantity > 0 && $0.targetSalePriceUnit > 0 && $0.marketQuoteUnit >= $0.targetSalePriceUnit * 1.15
        }.count
        return PredictiveChipEngine.topChips(
            pendingParcels: pending,
            underpricedCount: underpriced,
            latestUneditedVideoID: SocialVideoCloudStore.shared.videos.first(where: { !$0.isEditedWithAI })?.id,
            preferJapaneseChannel: items.filter { $0.language == .jp }.count > items.filter { $0.language == .fr }.count
        )
        .filter { chip in
            if case .openDevinScanner = chip { return false }
            if case .openBrocanteStealth = chip { return false }
            return true
        }
    }

    @ViewBuilder
    var startContent: some View {
        if !recentSearches.isEmpty {
            VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                KardsSection("Recherches récentes") {
                    KardsSectionLink(title: "Effacer") { recentSearchesRaw = "" }
                }
                chipStrip {
                    ForEach(recentSearches, id: \.self) { text in
                        KardsChip(text, icon: "clock.arrow.circlepath") { query = text }
                    }
                }
            }
        }

        if !predictiveChips.isEmpty {
            VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                KardsSection("À faire maintenant")
                chipStrip {
                    ForEach(predictiveChips) { chip in
                        KardsChip(chip.title, icon: chip.icon, tint: KardsTokens.accent()) { run(chip) }
                    }
                }
            }
        }

        let suggested = suggestions
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            KardsSection(recentTools.isEmpty ? "Suggestions" : "Tes outils récents et suggestions") {
                KardsSectionLink(title: "Tous les outils") { openAllTools() }
            }
            VStack(spacing: 0) {
                ForEach(Array(suggested.enumerated()), id: \.element.id) { index, tool in
                    row(tool.title, tool.subtitle, icon: tool.icon) { open(tool.destination) }
                    if index < suggested.count - 1 {
                        Rectangle().fill(k.line).frame(height: 1).padding(.leading, 52)
                    }
                }
            }
            .kardsCard(padding: KardsMetrics.s3)
        }
    }

    /// Recently opened tools first, completed with the everyday ones, six at most.
    private var suggestions: [KardsPortalToolItem] {
        var result = recentTools
        for destination in Self.defaultSuggestions where !result.contains(where: { $0.destination == destination }) {
            if let tool = KardsFeatureCatalog.tool(destination) { result.append(tool) }
        }
        return Array(result.prefix(6))
    }

    private func chipStrip<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: KardsMetrics.s2) { content() }
                .padding(.horizontal, KardsMetrics.s5)
        }
        .padding(.horizontal, -KardsMetrics.s5)
    }

    // MARK: - Opening

    /// Keeps the six latest searches that led somewhere.
    func remember() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2 else { return }
        var recents = recentSearches.filter { $0.normalizedForSearch != text.normalizedForSearch }
        recents.insert(text, at: 0)
        recentSearchesRaw = recents.prefix(6).joined(separator: "\n")
    }

    func open(_ destination: KardsPortalDestination) {
        remember()
        Haptics.selection()
        var recents = recentToolIdsRaw.split(separator: ",").map(String.init).filter { $0 != destination.rawValue }
        recents.insert(destination.rawValue, at: 0)
        recentToolIdsRaw = recents.prefix(5).joined(separator: ",")
        switch destination {
        case .scannerTab: switchTab(.scanner)
        case .salesTab: switchTab(.sales)
        case .socialHub: switchTab(.social)
        default: activeTool = destination
        }
    }

    func run(_ action: KardsQuickAction) {
        remember()
        Haptics.selection()
        switch action {
        case .scanCard: switchTab(.scanner)
        case .openSales: switchTab(.sales)
        case .importVintedPDF: activeTool = .thermalCropper
        case .printQueue: activeTool = .bluetoothPrinter
        case .togglePrivacy:
            container.privacyManager.toggleBlur()
            dismiss()
        case .backupNow: settingsFocus = .backups
        case .changeTheme: settingsFocus = .appearance
        }
    }

    private func run(_ chip: PredictiveChipAction) {
        Haptics.selection()
        switch chip {
        case .prepareParcels: switchTab(.sales)
        case .editLatestVideo: switchTab(.social)
        case .raiseUnderpricedCards: activeTool = .repricing
        case .openDevinScanner(let channel):
            DevinCardExpertService.shared.selectedChannel = channel
            activeTool = .devinAI
        case .openBrocanteStealth: activeTool = .brocanteStealth
        }
    }

    private func switchTab(_ tab: MainTab) {
        container.selectedTab = tab
        dismiss()
    }

    func openAllTools() {
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            container.showUniversalPortal = true
        }
    }
}

/// Magnifier shown at the same place on every tab; opens the universal search.
struct KardsSearchButton: View {
    @Environment(AppContainer.self) private var container

    var body: some View {
        KardsIconButton("magnifyingglass", label: "Rechercher partout") {
            Haptics.selection()
            container.showQuickCommand = true
        }
    }
}
