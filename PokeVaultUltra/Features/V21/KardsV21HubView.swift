import SwiftUI

/// Entry point for the five v21 additions.
struct KardsV21HubView: View {
    var body: some View {
        KardsScreen("Nouveautés v21") {
            KardsSection("5 outils pros", subtitle: "100 % local, 0 €, FR et JP")
            VStack(spacing: KardsMetrics.s3) {
                link("Drop & Rip Live", "Ouverture filmée sans parler, jauge de rentabilité en direct", "flame.fill", KardsTokens.loss) {
                    DropAndRipLiveView()
                }
                link("Smart Repricing", "Baisses de prix sûres au-dessus du prix plancher et lots auto", "arrow.down.right.circle.fill", KardsTokens.warning) {
                    SmartRepricingView()
                }
                link("Master Sets & doublons", "Progression FR / JP et doublons à revendre", "square.grid.3x3.fill", KardsTokens.gain) {
                    MasterSetRadarView()
                }
                link("Studio Photo IA", "Redressement et lumière automatiques, sans réseau", "camera.filters", KardsTokens.info) {
                    StudioPhotoAIView()
                }
                link("Fiscalité & trésorerie", "Bénéfice net, seuils DAC7, livre des recettes CSV", "building.columns.fill", KardsTokens.accent()) {
                    FiscalDashboardView()
                }
            }
        }
    }

    private func link<Destination: View>(
        _ title: String,
        _ subtitle: String,
        _ icon: String,
        _ tint: Color,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        NavigationLink {
            destination()
        } label: {
            KardsRow(title, subtitle: subtitle, showsChevron: true) {
                KardsIconBadge(icon: icon, tint: tint)
            }
            .kardsCard(padding: KardsMetrics.s3)
        }
        .buttonStyle(KardsPressStyle(scale: 0.99))
        .accessibilityHint(Text(subtitle))
    }
}
