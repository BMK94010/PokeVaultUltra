import SwiftUI

struct AuthGateView: View {
    @Environment(AppContainer.self) private var container
    @State private var showPokepokaSheet = false

    var body: some View {
        ZStack {
            KardsTokens.canvas.ignoresSafeArea()

            VStack(spacing: 28) {
                Spacer()

                VStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(KardsTokens.accent().opacity(0.22))
                            .frame(width: 96, height: 96)
                        Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                            .kardsFont(44, weight: .semibold)
                            .foregroundStyle(KardsTokens.accent())
                    }

                    Text("KARDS")
                        .kardsFont(32, weight: .bold, design: .rounded)
                        .foregroundStyle(KardsTokens.text)

                    Text("Collection, Scanner Vision & Panel Vendeur\n100 % local • 0 €/mois • Offline-first")
                        .font(KardsFont.body)
                        .foregroundStyle(KardsTokens.textSecondary)
                        .multilineTextAlignment(.center)
                }

                VStack(spacing: 12) {
                    Button {
                        Task { await container.authManager.continueLocally() }
                    } label: {
                        HStack {
                            Image(systemName: "iphone.gen3")
                            Text("Démarrer en mode 100 % local")
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(KardsTokens.onAccent)
                        .background(KardsTokens.accent())
                        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                    }

                    Button {
                        showPokepokaSheet = true
                    } label: {
                        HStack {
                            Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                            Text("Connecter / Importer depuis PokéPoka")
                                .font(.subheadline.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(KardsTokens.text)
                        .background(KardsTokens.surface)
                        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous)
                                .stroke(KardsTokens.hairline, lineWidth: 1)
                        )
                    }
                }
                .padding(.horizontal, 24)

                Text("Vos données restent chiffrées sur votre iPhone.\nExport JSON & CSV disponible à tout moment.")
                    .font(KardsFont.caption)
                    .foregroundStyle(KardsTokens.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                Spacer()
            }
        }
        .sheet(isPresented: $showPokepokaSheet) {
            PokePokaSyncSheet()
        }
    }
}
