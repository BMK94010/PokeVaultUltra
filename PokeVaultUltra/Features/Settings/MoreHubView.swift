import SwiftUI

/// Tools hub: every entry comes from `KardsFeatureCatalog`, grouped by universe.
struct MoreHubView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.kards) private var k
    @Environment(\.dismiss) private var dismiss
    @State private var activeTool: KardsPortalDestination?
    @State private var isEditingFavorites = false
    @State private var search = ""

    private let mainDestinations: Set<KardsPortalDestination> = [
        .scannerTab, .salesTab, .clients, .parcels, .socialHub, .videoEditor,
        .liveRecorderOBS, .socialConnections, .photoStudio
    ]

    var body: some View {
        NavigationStack {
            KardsScreen("Outils", spacing: KardsMetrics.s5) {
                KardsSearchField(placeholder: "Chercher un outil", text: $search)
                if search.isEmpty {
                    favoritesSection
                    recentsSection
                    ForEach(KardsPortalUniverse.allCases) { universe in
                        let tools = KardsFeatureCatalog.tools.filter {
                            $0.universe == universe && !mainDestinations.contains($0.destination)
                                && !container.pinnedPortalToolIds.contains($0.id) && !container.recentToolIds.contains($0.id)
                        }
                        if !tools.isEmpty { universeSection(universe, tools: tools) }
                    }
                } else {
                    let tools = KardsFeatureCatalog.search(search)
                    if tools.isEmpty {
                        KardsEmptyState(title: "Aucun outil trouvé", message: "Essaie un autre nom.", actionTitle: "Tout afficher") { search = "" }
                    } else {
                        toolRows(tools)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .sheet(item: $activeTool) { KardsFeatureScreen(destination: $0) }
            .sheet(isPresented: $isEditingFavorites) { MoreHubFavoritesEditor() }
        }
    }

    @ViewBuilder
    private var favoritesSection: some View {
        let favorites = KardsToolShortcuts.tools(for: container.pinnedPortalToolIds)
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            KardsSection("Tes outils", subtitle: favorites.isEmpty ? nil : "Appui long sur un outil pour l'ajouter ou le retirer") {
                KardsSectionLink(title: "Modifier") { isEditingFavorites = true }
            }
            if favorites.isEmpty {
                Text("Aucun favori. Fais un appui long sur un outil, puis « Ajouter aux favoris ».")
                    .kardsText(.caption)
                    .foregroundStyle(k.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .kardsCard(padding: KardsMetrics.s3)
            } else {
                toolRows(favorites)
            }
        }
    }

    @ViewBuilder
    private var recentsSection: some View {
        let favoriteIds = Set(container.pinnedPortalToolIds)
        let recents = KardsToolShortcuts.tools(for: container.recentToolIds).filter { !favoriteIds.contains($0.id) && !mainDestinations.contains($0.destination) }
        if !recents.isEmpty {
            VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                KardsSection("Récents")
                toolRows(recents)
            }
        }
    }

    private func universeSection(_ universe: KardsPortalUniverse, tools: [KardsPortalToolItem]) -> some View {
        let isCollapsed = container.collapsedHubSections.contains(universe.rawValue)
        return VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            Button {
                Haptics.selection()
                KardsMotion.animate(KardsMotion.snappy) {
                    if isCollapsed {
                        container.collapsedHubSections.removeAll { $0 == universe.rawValue }
                    } else {
                        container.collapsedHubSections.append(universe.rawValue)
                    }
                }
            } label: {
                HStack(spacing: KardsMetrics.s2) {
                    KardsSection(universe.rawValue, subtitle: isCollapsed ? "\(tools.count) outils" : nil)
                    Image(systemName: isCollapsed ? "chevron.down" : "chevron.up")
                        .foregroundStyle(k.textMuted)
                        .frame(width: 44, height: 44)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(universe.rawValue), \(tools.count) outils")
            .accessibilityValue(isCollapsed ? "Replié" : "Déplié")
            .accessibilityHint(isCollapsed ? "Déplie la section" : "Replie la section")
            if !isCollapsed { toolRows(tools) }
        }
    }

    private func toolRows(_ tools: [KardsPortalToolItem]) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(tools.enumerated()), id: \.element.id) { index, tool in
                Button { open(tool.destination) } label: {
                    KardsRow(tool.title, subtitle: tool.subtitle, showsChevron: true, leading: {
                        KardsIconBadge(icon: tool.icon, tint: tint(for: tool.destination))
                    })
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(KardsPressStyle(scale: 0.99))
                .favoriteMenu(tool, container: container)
                if index < tools.count - 1 {
                    Rectangle().fill(k.line).frame(height: 1).padding(.leading, 52)
                }
            }
        }
        .kardsCard(padding: KardsMetrics.s3)
    }

    private func tint(for destination: KardsPortalDestination) -> Color {
        switch KardsFeatureCatalog.tool(destination)?.universe {
        case .business: return KardsTokens.warning
        case .studio: return KardsTokens.studio
        case .printing: return KardsTokens.gain
        case .sourcing: return KardsTokens.info
        case .system: return KardsTokens.textSecondary
        default: return KardsTokens.accent()
        }
    }

    private func open(_ destination: KardsPortalDestination) {
        Haptics.selection()
        container.recordToolUse(destination)
        switch destination {
        case .scannerTab: dismiss(); KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = .scanner }
        case .salesTab: dismiss(); KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = .sales }
        case .socialHub: dismiss(); KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = .social }
        default: activeTool = destination
        }
    }
}
