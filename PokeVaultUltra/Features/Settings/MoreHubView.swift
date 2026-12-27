import SwiftUI

/// Tools hub: every entry comes from `KardsFeatureCatalog`, grouped by universe.
struct MoreHubView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.kards) private var k
    @State private var activeTool: KardsPortalDestination?
    @AppStorage("kards.portal.recentTools") private var recentToolIdsRaw = ""

    private static let quickCards: [(KardsPortalDestination, String, String, String)] = [
        (.socialHub, "Studio Réseaux", "TikTok et Shorts 9:16", "play.rectangle.fill"),
        (.fiscal, "Fiscalité", "DAC7 et micro-entreprise", "building.columns.fill"),
        (.liveRecorderOBS, "Studio 9:16", "Caméra et OBS", "video.badge.waveform.fill"),
        (.photoStudio, "Studio photo", "Galerie et cartes", "camera.on.rectangle.fill"),
        (.masterSet, "Master sets", "Grille 3×3", "square.grid.3x3.topleft.filled"),
        (.brocanteHunter, "Brocante", "Hors ligne et lots", "tag.fill")
    ]

    var body: some View {
        NavigationStack {
            KardsScreen("Outils", spacing: KardsMetrics.s5) {
                searchButton

                Button { open(.whatsNewHub) } label: { v21Banner }
                    .buttonStyle(KardsPressStyle(scale: 0.99))

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(Self.quickCards, id: \.0) { card in
                        Button { open(card.0) } label: {
                            quickHubCard(title: card.1, subtitle: card.2, icon: card.3, tint: tint(for: card.0))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(card.1), \(card.2)")
                    }
                }

                ForEach(KardsPortalUniverse.allCases) { universe in
                    let tools = KardsFeatureCatalog.tools.filter { $0.universe == universe }
                    if !tools.isEmpty {
                        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                            KardsSection(universe.rawValue)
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
            .sheet(item: $activeTool) { KardsFeatureScreen(destination: $0) }
        }
    }

    /// Looks like a search field and opens the universal search.
    private var searchButton: some View {
        Button {
            Haptics.selection()
            container.showQuickCommand = true
        } label: {
            HStack(spacing: KardsMetrics.s3) {
                Image(systemName: "magnifyingglass").foregroundStyle(k.textMuted)
                Text("Rechercher un outil, une carte, un réglage…")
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
        var recents = recentToolIdsRaw.split(separator: ",").map(String.init).filter { $0 != destination.rawValue }
        recents.insert(destination.rawValue, at: 0)
        recentToolIdsRaw = recents.prefix(5).joined(separator: ",")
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
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(KardsTokens.textSecondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kardsCard(padding: 12, radius: 18, tint: tint.opacity(0.35))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
