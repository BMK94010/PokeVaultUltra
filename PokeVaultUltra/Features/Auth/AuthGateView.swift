import SwiftUI

struct AuthGateView: View {
    @Environment(AppContainer.self) private var container
    @State private var showPokepokaSheet = false

    var body: some View {
        ZStack {
            PVTheme.bgPrimary.ignoresSafeArea()

            VStack(spacing: 28) {
                Spacer()

                VStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(PVTheme.holoGradient.opacity(0.22))
                            .frame(width: 96, height: 96)
                        Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                            .font(.system(size: 44, weight: .semibold))
                            .foregroundStyle(PVTheme.accentPrimary)
                    }

                    Text("PokéVault Ultra")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                        .foregroundStyle(PVTheme.textPrimary)

                    Text("Collection, Scanner Vision & Panel Vendeur\n100 % local • 0 €/mois • Offline-first")
                        .font(PVTypography.body)
                        .foregroundStyle(PVTheme.textSecondary)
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
                        .foregroundStyle(.white)
                        .background(PVTheme.holoGradient)
                        .clipShape(RoundedRectangle(cornerRadius: PVTheme.cornerMedium, style: .continuous))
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
                        .foregroundStyle(PVTheme.textPrimary)
                        .background(PVTheme.bgSurface)
                        .clipShape(RoundedRectangle(cornerRadius: PVTheme.cornerMedium, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: PVTheme.cornerMedium, style: .continuous)
                                .stroke(PVTheme.borderSubtle, lineWidth: 1)
                        )
                    }
                }
                .padding(.horizontal, 24)

                Text("Vos données restent chiffrées sur votre iPhone.\nExport JSON & CSV disponible à tout moment.")
                    .font(PVTypography.caption)
                    .foregroundStyle(PVTheme.textSecondary)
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
