import SwiftUI
import UIKit

extension SocialAPIConnectionsAndAnalyticsView {
    var connectionsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // YouTube OAuth Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("YouTube Data API v3 (Gratuit)", systemImage: "play.rectangle.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(KardsTokens.loss)
                    Spacer()
                    KardsPill(text: api.isYouTubeConnected ? "Connecté ✓" : "Déconnecté", tint: api.isYouTubeConnected ? KardsTokens.gain : KardsTokens.textSecondary)
                }
                Text("1. Crée un projet gratuit sur console.cloud.google.com → active YouTube Data API v3.\n2. Crée un ID client OAuth iOS avec URI de redirection : pokevault://oauth/youtube")
                    .font(.caption)
                    .foregroundStyle(KardsTokens.textSecondary)

                TextField("Google OAuth Client ID (xxx.apps.googleusercontent.com)", text: $ytClientInput)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)

                HStack(spacing: 8) {
                    Button {
                        Task {
                            await api.saveYouTubeConfig(clientID: ytClientInput)
                            do {
                                try await api.connectYouTube()
                                showBanner("Compte YouTube connecté & stats synchronisées !", isError: false)
                                Haptics.success()
                            } catch {
                                showBanner(error.localizedDescription, isError: true)
                            }
                        }
                    } label: {
                        Text(api.isYouTubeConnected ? "Reconnecter YouTube" : "Connecter YouTube (OAuth2)")
                            .font(.footnote.bold())
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(KardsTokens.loss, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                    }
                    if api.isYouTubeConnected {
                        Button("Déconnecter", role: .destructive) {
                            Task { await api.disconnectYouTube() }
                        }
                        .font(.footnote.bold())
                        .buttonStyle(KardsQuietStyle())
                    }
                }
            }
            .kardsCard()

            // TikTok OAuth Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("TikTok API v2 (Gratuit)", systemImage: "music.note")
                        .font(.subheadline.bold())
                        .foregroundStyle(KardsTokens.info)
                    Spacer()
                    KardsPill(text: api.isTikTokConnected ? "Connecté ✓" : "Déconnecté", tint: api.isTikTokConnected ? KardsTokens.gain : KardsTokens.textSecondary)
                }
                Text("1. Crée une Sandbox gratuite sur developers.tiktok.com → ajoute Login Kit, Display API & Content Posting API.\n2. Mets l'URI de redirection HTTPS : https://bmk94010.github.io/PokeVaultUltra/tiktok-callback.html")
                    .font(.caption)
                    .foregroundStyle(KardsTokens.textSecondary)

                TextField("TikTok Client Key", text: $ttKeyInput)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)

                SecureField("TikTok Client Secret (optionnel si PKCE public)", text: $ttSecretInput)
                    .textFieldStyle(.roundedBorder)

                HStack(spacing: 8) {
                    Button {
                        Task {
                            await api.saveTikTokConfig(clientKey: ttKeyInput, clientSecret: ttSecretInput)
                            do {
                                try await api.connectTikTok()
                                showBanner("Compte TikTok connecté & stats synchronisées !", isError: false)
                                Haptics.success()
                            } catch {
                                showBanner(error.localizedDescription, isError: true)
                            }
                        }
                    } label: {
                        Text(api.isTikTokConnected ? "Reconnecter TikTok" : "Connecter TikTok (OAuth2)")
                            .font(.footnote.bold())
                            .foregroundStyle(KardsTokens.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(KardsTokens.info, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                    }
                    if api.isTikTokConnected {
                        Button("Déconnecter", role: .destructive) {
                            Task { await api.disconnectTikTok() }
                        }
                        .font(.footnote.bold())
                        .buttonStyle(KardsQuietStyle())
                    }
                }
            }
            .kardsCard()
        }
    }

    func showBanner(_ text: String, isError: Bool) {
        isErrorBanner = isError
        bannerMessage = text
    }

    func formatCompact(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1_000_000) }
        if n >= 1_000 { return String(format: "%.1fk", Double(n) / 1_000) }
        return "\(n)"
    }
}
