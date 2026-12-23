import SwiftUI
import SwiftData

/// KARDS Universal Portal (100 % of App Features in 6 Universes + Live Search + Pinned Favorites).
struct UniversalPortalMenuView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @Environment(\.kards) private var k

    @State private var searchText: String = ""
    @State private var selectedUniverse: KardsPortalUniverse? = nil
    @AppStorage("kards.portal.recentTools") private var recentToolIdsRaw: String = ""
    @State private var activeSheet: KardsPortalDestination? = nil

    private var filteredTools: [KardsPortalToolItem] {
        let words = searchText.normalizedForSearch.split(separator: " ").map(String.init)
        return KardsPortalCatalog.tools.filter { item in
            let haystack = "\(item.title) \(item.subtitle)".normalizedForSearch
            return words.allSatisfy { word in
                haystack.contains(word)
                    || (KardsPortalCatalog.searchSynonyms[word] ?? []).contains { haystack.contains($0) }
            }
        }
    }

    private var pinnedTools: [KardsPortalToolItem] {
        container.pinnedPortalToolIds.compactMap { id in KardsPortalCatalog.tools.first { $0.id == id } }
    }

    private var recentTools: [KardsPortalToolItem] {
        recentToolIdsRaw.split(separator: ",").compactMap { id in KardsPortalCatalog.tools.first { $0.id == String(id) } }
    }

    var body: some View {
        let searching = !searchText.isEmpty
        NavigationStack {
            KardsScreen("Tous les outils", spacing: KardsMetrics.s5) {
                KardsSearchField(placeholder: "Rechercher un outil (scan, Vinted, JP, vidéo…)", text: $searchText)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: KardsMetrics.s2) {
                        KardsChip("Tout", isSelected: selectedUniverse == nil) {
                            KardsMotion.animate(KardsMotion.quick) { selectedUniverse = nil }
                        }
                        ForEach(KardsPortalUniverse.allCases) { u in
                            KardsChip(u.rawValue, icon: u.icon, isSelected: selectedUniverse == u) {
                                KardsMotion.animate(KardsMotion.quick) { selectedUniverse = (selectedUniverse == u ? nil : u) }
                            }
                        }
                    }
                    .padding(.horizontal, KardsMetrics.s5)
                }
                .padding(.horizontal, -KardsMetrics.s5)

                if !searching && selectedUniverse == nil && !pinnedTools.isEmpty {
                    shortcutStrip("Épinglés", tools: pinnedTools)
                }
                if !searching && selectedUniverse == nil && !recentTools.isEmpty {
                    shortcutStrip("Récents", tools: recentTools)
                }

                if searching && filteredTools.isEmpty {
                    KardsEmptyState(title: "Aucun outil trouvé", message: "Essaie un autre mot : cote, colis, vidéo, sauvegarde.")
                }

                ForEach(KardsPortalUniverse.allCases.filter { selectedUniverse == nil || selectedUniverse == $0 }) { universe in
                    let tools = filteredTools.filter { $0.universe == universe }
                    if !tools.isEmpty {
                        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                            KardsSection(universe.rawValue)
                            VStack(spacing: 0) {
                                ForEach(Array(tools.enumerated()), id: \.element.id) { index, tool in
                                    toolRow(tool)
                                    if index < tools.count - 1 {
                                        Rectangle().fill(k.line).frame(height: 1).padding(.leading, 52)
                                    }
                                }
                            }
                            .kardsCard(padding: KardsMetrics.s3)
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermer") { dismiss() }
                }
            }
            .sheet(item: $activeSheet) { dest in
                KardsPortalCatalog.destinationView(for: dest)
            }
        }
    }

    private func toolRow(_ tool: KardsPortalToolItem) -> some View {
        let isPinned = container.pinnedPortalToolIds.contains(tool.id)
        return Button { open(tool.destination) } label: {
            KardsRow(tool.title, subtitle: tool.subtitle, showsChevron: true) {
                KardsIconBadge(icon: tool.icon, tint: KardsTokens.accent())
            } trailing: {
                if isPinned {
                    Image(systemName: "pin.fill")
                        .font(.footnote)
                        .foregroundStyle(k.textFaint)
                        .accessibilityLabel("Épinglé")
                }
            }
        }
        .buttonStyle(KardsPressStyle(scale: 0.99))
        .contextMenu {
            Button(isPinned ? "Retirer des épinglés" : "Épingler", systemImage: isPinned ? "pin.slash" : "pin") {
                togglePin(tool.id)
            }
        }
        .accessibilityAction(named: isPinned ? "Retirer des épinglés" : "Épingler") { togglePin(tool.id) }
    }

    private func shortcutStrip(_ title: String, tools: [KardsPortalToolItem]) -> some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            KardsMicroLabel(text: title)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: KardsMetrics.s2) {
                    ForEach(tools) { tool in
                        KardsChip(tool.title, icon: tool.icon) { open(tool.destination) }
                    }
                }
                .padding(.horizontal, KardsMetrics.s5)
            }
            .padding(.horizontal, -KardsMetrics.s5)
        }
    }

    private func togglePin(_ id: String) {
        if let idx = container.pinnedPortalToolIds.firstIndex(of: id) {
            container.pinnedPortalToolIds.remove(at: idx)
        } else {
            container.pinnedPortalToolIds.insert(id, at: 0)
            if container.pinnedPortalToolIds.count > 6 {
                container.pinnedPortalToolIds = Array(container.pinnedPortalToolIds.prefix(6))
            }
        }
        Haptics.selection()
    }

    private func open(_ dest: KardsPortalDestination) {
        var recents = recentToolIdsRaw.split(separator: ",").map(String.init).filter { $0 != dest.rawValue }
        recents.insert(dest.rawValue, at: 0)
        recentToolIdsRaw = recents.prefix(5).joined(separator: ",")
        Haptics.selection()
        switch dest {
        case .scannerTab:
            container.selectedTab = .scanner
            dismiss()
        case .salesTab:
            container.selectedTab = .sales
            dismiss()
        case .socialHub:
            container.selectedTab = .social
            dismiss()
        default:
            activeSheet = dest
        }
    }
}
