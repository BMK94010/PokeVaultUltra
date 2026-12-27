import SwiftUI

/// Tools hub: every entry comes from `KardsFeatureCatalog`, grouped by universe.
struct MoreHubView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.kards) private var k
    @Environment(\.dismiss) private var dismiss
    @State private var activeTool: KardsPortalDestination?
    @State private var isEditingFavorites = false

    var body: some View {
        NavigationStack {
            KardsScreen("Outils", spacing: KardsMetrics.s5) {
                searchButton
                favoritesSection
                recentsSection

                ForEach(KardsPortalUniverse.allCases) { universe in
                    let tools = KardsFeatureCatalog.tools.filter { $0.universe == universe }
                    if !tools.isEmpty { universeSection(universe, tools: tools) }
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
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(favorites) { tool in
                        Button { open(tool.destination) } label: {
                            quickHubCard(title: tool.title, subtitle: tool.subtitle, icon: tool.icon, tint: tint(for: tool.destination))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(tool.title), \(tool.subtitle)")
                        .favoriteMenu(tool, container: container)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var recentsSection: some View {
        let favoriteIds = Set(container.pinnedPortalToolIds)
        let recents = KardsToolShortcuts.tools(for: container.recentToolIds).filter { !favoriteIds.contains($0.id) }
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
                    KardsRow(tool.title, subtitle: tool.subtitle, showsChevron: true) {
                        KardsIconBadge(icon: tool.icon, tint: tint(for: tool.destination))
                    }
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

    /// Looks like a search field and opens the universal search.
    private var searchButton: some View {
        Button {
            Haptics.selection()
            container.showQuickCommand = true
        } label: {
            HStack(spacing: KardsMetrics.s3) {
                Image(systemName: "magnifyingglass").foregroundStyle(k.textMuted)
                Text("Rechercher un outil ou un réglage")
                    .kardsText(.body)
                    .foregroundStyle(k.textMuted)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .kardsCard(padding: KardsMetrics.s3)
        }
        .buttonStyle(KardsPressStyle(scale: 0.99))
        .accessibilityLabel("Rechercher partout dans KARDS")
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
        case .scannerTab: KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = .scanner }
        case .salesTab: KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = .sales }
        case .socialHub: KardsMotion.animate(KardsMotion.snappy) { container.selectedTab = .social }
        default: activeTool = destination
        }
    }

    private var v21Banner: some View {
        HStack(spacing: KardsMetrics.s3) {
            KardsIconBadge(icon: "sparkles", tint: KardsTokens.studio)
            VStack(alignment: .leading, spacing: 2) {
                Text("Nouveautés")
                    .font(.headline)
                    .foregroundStyle(KardsTokens.text)
                Text("Ouvertures · Révision des prix · Master sets · Photo IA · Fiscalité")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(KardsTokens.textSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(KardsMetrics.s4)
        .background(
            LinearGradient(colors: [KardsTokens.studio.opacity(0.22), KardsTokens.surface],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous)
                .strokeBorder(KardsTokens.studio.opacity(0.35), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }

    private func quickHubCard(title: String, subtitle: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon)
                .font(.body.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .accessibilityHidden(true)
                .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(KardsTokens.text)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(subtitle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(KardsTokens.textSecondary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        .kardsCard(padding: 12, radius: 18, tint: tint.opacity(0.35))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
