import SwiftUI

struct AuthGateView: View {
    @Environment(AppContainer.self) private var container
    @State private var showPokepokaSheet = false

    var body: some View {
        ZStack {
            KardsBackdrop()
            ScrollView {
                VStack(spacing: KardsMetrics.s5) {
                    Image(systemName: "rectangle.stack.badge.plus")
                        .font(.largeTitle.weight(.semibold))
                        .foregroundStyle(KardsTokens.accent())
                        .frame(width: 88, height: 88)
                        .background(KardsTokens.accent().opacity(0.16), in: Circle())
                        .accessibilityHidden(true)
                    Text("KARDS").kardsText(.display).foregroundStyle(KardsTokens.text)
                        .accessibilityAddTraits(.isHeader)
                    Text("Scanne tes cartes, prépare tes annonces Vinted et suis tes ventes.")
                        .kardsText(.body).foregroundStyle(KardsTokens.textSecondary)
                    VStack(spacing: KardsMetrics.s3) {
                        KardsButton("Démarrer sans compte", icon: "iphone.gen3") {
                            Task { await container.authManager.continueLocally() }
                        }
                        KardsButton("Connecter PokéPoka", icon: "arrow.triangle.2.circlepath", kind: .secondary) {
                            showPokepokaSheet = true
                        }
                        .accessibilityHint("Permet d’importer tes cartes depuis PokéPoka")
                    }
                    Text("En mode local, ton stock reste sur cet iPhone. Tu peux l’exporter depuis les réglages.")
                        .kardsText(.caption).foregroundStyle(KardsTokens.textSecondary)
                }
                .multilineTextAlignment(.center)
                .padding(KardsMetrics.s6)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.center)
        }
        .sheet(isPresented: $showPokepokaSheet) {
            PokePokaSyncSheet()
        }
    }
}
