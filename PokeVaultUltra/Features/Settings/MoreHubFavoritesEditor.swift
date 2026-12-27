import SwiftUI

/// Reorder or remove favourite tools.
struct MoreHubFavoritesEditor: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @Environment(\.kards) private var k

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(KardsToolShortcuts.tools(for: container.pinnedPortalToolIds)) { tool in
                        Label(tool.title, systemImage: tool.icon)
                            .foregroundStyle(k.text)
                            .frame(minHeight: 44)
                    }
                    .onMove { source, destination in
                        var ids = KardsToolShortcuts.tools(for: container.pinnedPortalToolIds).map(\.id)
                        ids.move(fromOffsets: source, toOffset: destination)
                        container.pinnedPortalToolIds = ids
                    }
                    .onDelete { offsets in
                        var ids = KardsToolShortcuts.tools(for: container.pinnedPortalToolIds).map(\.id)
                        ids.remove(atOffsets: offsets)
                        container.pinnedPortalToolIds = ids
                    }
                    .listRowBackground(k.surface)
                } footer: {
                    Text("Jusqu'à \(KardsToolShortcuts.maxFavorites) favoris. Pour en ajouter un : appui long sur un outil, puis « Ajouter aux favoris ».")
                }
            }
            .kardsListStyle()
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Tes outils")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } }
            }
        }
    }
}

extension View {
    /// Long press: add the tool to the favourites or remove it.
    func favoriteMenu(_ tool: KardsPortalToolItem, container: AppContainer) -> some View {
        let isFavorite = container.pinnedPortalToolIds.contains(tool.id)
        let title = isFavorite ? "Retirer des favoris" : "Ajouter aux favoris"
        return contextMenu {
            Button(title, systemImage: isFavorite ? "star.slash" : "star") {
                Haptics.selection()
                container.toggleFavoriteTool(tool.id)
            }
        }
        .accessibilityAction(named: title) { container.toggleFavoriteTool(tool.id) }
    }
}
