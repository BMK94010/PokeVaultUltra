import SwiftUI
import UIKit

// MARK: - Official YouTube Data API v3 & TikTok API v2 Hub (Direct Upload + Live Analytics · v7.2)

struct SocialAPIConnectionsAndAnalyticsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var api = SocialAPIOAuthAndUploadService.shared
    @ObservedObject private var cloudStore = SocialVideoCloudStore.shared

    enum HubTab: String, CaseIterable, Identifiable {
        case analytics = "Stats Live"
        case publish = "Publier API"
        case connections = "Connexions"
        var id: String { rawValue }
    }

    @State private var selectedTab: HubTab = .analytics
    @State private var ytClientInput: String = ""
    @State private var ttKeyInput: String = ""
    @State private var ttSecretInput: String = ""

    // Direct API Publish State
    @State private var selectedVideoId: UUID? = nil
    @State private var postTitle: String = "Ouverture Booster Pokémon ASMR #Shorts"
    @State private var postCaption: String = "Booster rentable ou flop ? Cotes & jauge en direct · pokepoka.com #pokemon #ouverturebooster #pokepoka #shorts"
    @State private var ytPrivacy: YouTubePrivacyStatus = .public
    @State private var ytScheduleEnabled: Bool = false
    @State private var ytScheduleDate: Date = Date().addingTimeInterval(3600 * 3)
    @State private var ttMode: TikTokUploadMode = .inboxDraft
    @State private var bannerMessage: String? = nil
    @State private var isErrorBanner: Bool = false

    private var selectedVideo: SavedSocialVideo? {
        if let id = selectedVideoId, let v = cloudStore.videos.first(where: { $0.id == id }) {
            return v
        }
        return cloudStore.videos.first
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    PVProSegmentedBar(items: HubTab.allCases, selection: $selectedTab, title: { $0.rawValue })

                    if let banner = bannerMessage {
                        Text(banner)
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background((isErrorBanner ? PVTheme.negative : PVTheme.positive).opacity(0.92), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    switch selectedTab {
                    case .analytics:
                        analyticsSection
                    case .publish:
                        directPublishSection
                    case .connections:
                        connectionsSection
                    }
                }
                .padding(16)
            }
            .background(PVProAmbientBackdrop(accent: PVTheme.accentPrimary))
            .navigationTitle("API TikTok & YouTube")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        Task { await api.syncAllConnectedAnalytics() }
                    } label: {
                        if api.isSyncingAnalytics {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(!api.isYouTubeConnected && !api.isTikTokConnected)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .task {
                await api.reloadStoredCredentials()
                ytClientInput = api.youtubeClientID
                ttKeyInput = api.tiktokClientKey
                ttSecretInput = api.tiktokClientSecret
                if let first = cloudStore.videos.first {
                    selectedVideoId = first.id
                    postTitle = first.title
                    if !first.viralCaption.isEmpty {
                        postCaption = "\(first.viralCaption)\n\n\(first.viralHashtags)"
                    }
                }
            }
        }
    }

    // MARK: - 1. Live Analytics Dashboard (Real API Data)

    private var analyticsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !api.isYouTubeConnected && !api.isTikTokConnected {
                VStack(spacing: 10) {
                    Image(systemName: "chart.bar.xaxis")
                        .font(.largeTitle)
                        .foregroundStyle(PVTheme.accentPrimary)
                    Text("Connecte YouTube ou TikTok")
                        .font(.headline)
                    Text("Active tes clés gratuites dans l'onglet Connexions pour suivre automatiquement tes abonnés, vues, likes et taux d'engagement vidéo par vidéo.")
                        .font(.caption)
                        .foregroundStyle(PVTheme.textSecondary)
                        .multilineTextAlignment(.center)
                    Button("Configurer les API gratuites") {
                        withAnimation(PVTheme.snappySpring) { selectedTab = .connections }
                    }
                    .font(.subheadline.bold())
                    .foregroundStyle(KardsTokens.onAccent)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(PVTheme.accentPrimary, in: Capsule())
                }
                .frame(maxWidth: .infinity)
                .pvCardSurface(padding: 22)
            } else {
                // Combined KPIs
                let totalSubs = (api.analytics.youtubeProfile?.followersCount ?? 0) + (api.analytics.tiktokProfile?.followersCount ?? 0)
                let totalViews = (api.analytics.youtubeProfile?.totalViewsCount ?? 0) + (api.analytics.tiktokProfile?.totalViewsCount ?? 0)
                let totalLikes = (api.analytics.youtubeProfile?.totalLikesCount ?? 0) + (api.analytics.tiktokProfile?.totalLikesCount ?? 0)
                let totalVids = (api.analytics.youtubeProfile?.videoCount ?? 0) + (api.analytics.tiktokProfile?.videoCount ?? 0)

                HStack(spacing: 10) {
                    PVProKPITile(label: "Abonnés", value: formatCompact(totalSubs), tint: PVTheme.accentPrimary, icon: "person.2.fill")
                    PVProKPITile(label: "Vues", value: formatCompact(totalViews), tint: PVTheme.positive, icon: "eye.fill")
                }
                HStack(spacing: 10) {
                    PVProKPITile(label: "Likes", value: formatCompact(totalLikes), tint: PVTheme.accentCrimson, icon: "heart.fill")
                    PVProKPITile(label: "Vidéos", value: "\(totalVids)", tint: PVTheme.accentGold, icon: "play.rectangle.fill")
                }

                // Per-channel cards
                if let yt = api.analytics.youtubeProfile {
                    channelSummaryCard(profile: yt, color: PVTheme.accentCrimson, icon: "play.rectangle.fill")
                }
                if let tt = api.analytics.tiktokProfile {
                    channelSummaryCard(profile: tt, color: PVTheme.accentViolet, icon: "music.note")
                }

                // Latest Videos Performance
                let allRemote = (api.analytics.youtubeVideos + api.analytics.tiktokVideos)
                    .sorted { $0.publishedAt > $1.publishedAt }
                if !allRemote.isEmpty {
                    PVProSectionHeader("Performances par Vidéo", subtitle: "\(allRemote.count) dernières vidéos synchronisées")
                    ForEach(allRemote) { vid in
                        HStack(spacing: 12) {
                            if let thumb = vid.thumbnailURL, let u = URL(string: thumb) {
                                AsyncImage(url: u) { img in
                                    img.resizable().scaledToFill()
                                } placeholder: { PVTheme.bgElevated }
                                .frame(width: 48, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    PVProPill(
                                        text: vid.platform == .tiktok ? "TikTok" : "Shorts",
                                        tint: vid.platform == .tiktok ? PVTheme.accentViolet : PVTheme.accentCrimson,
                                        showDot: false
                                    )
                                    Text(String(format: "%.1f%% eng.", vid.engagementRatePercent))
                                        .font(.caption2.bold().monospacedDigit())
                                        .foregroundStyle(PVTheme.positive)
                                }
                                Text(vid.title)
                                    .font(.caption.bold())
                                    .lineLimit(2)
                                HStack(spacing: 10) {
                                    Label(formatCompact(vid.views), systemImage: "eye")
                                    Label(formatCompact(vid.likes), systemImage: "heart")
                                    Label(formatCompact(vid.comments), systemImage: "bubble.right")
                                    if vid.shares > 0 {
                                        Label(formatCompact(vid.shares), systemImage: "arrowshape.turn.up.right")
                                    }
                                }
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(PVTheme.textSecondary)
                            }
                            Spacer()
                        }
                        .pvCardSurface(padding: 12, cornerRadius: 14)
                    }
                }
            }
        }
    }

    private func channelSummaryCard(profile: SocialChannelProfileStats, color: Color, icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.displayName)
                    .font(.subheadline.bold())
                Text("\(formatCompact(profile.followersCount)) abonnés · \(formatCompact(profile.totalViewsCount)) vues · \(profile.videoCount) vidéos")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(PVTheme.textSecondary)
            }
            Spacer()
        }
        .pvCardSurface(padding: 12, cornerRadius: 14)
    }

    // MARK: - 2. Direct Official API Video Upload

    private var directPublishSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            if cloudStore.videos.isEmpty {
                Text("Enregistre ou monte d'abord une vidéo 9:16 pour la publier directement via l'API.")
                    .font(.subheadline)
                    .foregroundStyle(PVTheme.textSecondary)
                    .pvCardSurface()
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    PVProSectionHeader("1. Vidéo MP4 à envoyer")
                    Picker("Vidéo", selection: Binding(
                        get: { selectedVideo?.id ?? cloudStore.videos.first!.id },
                        set: { newId in
                            selectedVideoId = newId
                            if let v = cloudStore.videos.first(where: { $0.id == newId }) {
                                postTitle = v.title
                                postCaption = "\(v.viralCaption)\n\n\(v.viralHashtags)"
                            }
                        }
                    )) {
                        ForEach(cloudStore.videos) { vid in
                            Text("\(vid.boosterTitle) (\(vid.createdAt.formatted(date: .abbreviated, time: .shortened)))").tag(vid.id)
                        }
                    }
                    .pickerStyle(.menu)

                    TextField("Titre YouTube Shorts (#Shorts ajouté auto)", text: $postTitle)
                        .textFieldStyle(.roundedBorder)

                    TextEditor(text: $postCaption)
                        .frame(height: 82)
                        .font(.caption)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(PVTheme.bgPrimary.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                }
                .pvCardSurface()

                // YouTube Direct Upload Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("YouTube Shorts · API v3", systemImage: "play.rectangle.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(PVTheme.accentCrimson)
                        Spacer()
                        PVProPill(text: api.isYouTubeConnected ? "Connecté" : "Non connecté", tint: api.isYouTubeConnected ? PVTheme.positive : PVTheme.warning)
                    }
                    Picker("Visibilité", selection: $ytPrivacy) {
                        ForEach(YouTubePrivacyStatus.allCases) { st in
                            Text(st.label).tag(st)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(ytScheduleEnabled)

                    Toggle("Programmer serveur YouTube (publishAt)", isOn: $ytScheduleEnabled)
                        .font(.caption.bold())
                    if ytScheduleEnabled {
                        DatePicker("Date de publication auto", selection: $ytScheduleDate, in: Date().addingTimeInterval(600)..., displayedComponents: [.date, .hourAndMinute])
                            .font(.caption)
                    }

                    Button {
                        guard let vid = selectedVideo else { return }
                        Task {
                            do {
                                let url = try await api.uploadYouTubeShort(
                                    videoURL: vid.localURL,
                                    title: postTitle,
                                    description: postCaption,
                                    tags: ["pokemon", "ouverturebooster", "pokepoka", "shorts", "asmr"],
                                    privacy: ytPrivacy,
                                    scheduledPublishAt: ytScheduleEnabled ? ytScheduleDate : nil
                                )
                                cloudStore.markPublished(videoId: vid.id, platform: .youtubeShorts)
                                UIPasteboard.general.string = url
                                showBanner(ytScheduleEnabled
                                    ? "Programmé sur serveur YouTube ✓ (\(ytScheduleDate.formatted(date: .abbreviated, time: .shortened)))"
                                    : "Publié sur YouTube Shorts ! Lien copié : \(url)", isError: false)
                                Haptics.success()
                            } catch {
                                showBanner(error.localizedDescription, isError: true)
                                Haptics.error()
                            }
                        }
                    } label: {
                        HStack {
                            if api.isUploading { ProgressView().tint(.white) }
                            Text(api.isUploading ? api.uploadStatusText : (ytScheduleEnabled ? "Programmer sur serveur YouTube" : "Uploader directement sur YouTube Shorts"))
                                .font(.subheadline.bold())
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(api.isYouTubeConnected ? PVTheme.accentCrimson : Color.gray, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .disabled(!api.isYouTubeConnected || api.isUploading)
                }
                .pvCardSurface()

                // TikTok Direct Upload Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("TikTok · Content Posting API v2", systemImage: "music.note")
                            .font(.subheadline.bold())
                            .foregroundStyle(PVTheme.accentViolet)
                        Spacer()
                        PVProPill(text: api.isTikTokConnected ? "Connecté" : "Non connecté", tint: api.isTikTokConnected ? PVTheme.positive : PVTheme.warning)
                    }
                    Picker("Mode TikTok", selection: $ttMode) {
                        ForEach(TikTokUploadMode.allCases) { m in
                            Text(m.label).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)

                    Button {
                        guard let vid = selectedVideo else { return }
                        Task {
                            do {
                                let pubId = try await api.uploadTikTokVideo(
                                    videoURL: vid.localURL,
                                    caption: postCaption,
                                    mode: ttMode
                                )
                                cloudStore.markPublished(videoId: vid.id, platform: .tiktok)
                                showBanner("Envoyé via API TikTok v2 ✓ (ID \(pubId.prefix(10)))", isError: false)
                                Haptics.success()
                            } catch {
                                showBanner(error.localizedDescription, isError: true)
                                Haptics.error()
                            }
                        }
                    } label: {
                        HStack {
                            if api.isUploading { ProgressView().tint(.white) }
                            Text(api.isUploading ? api.uploadStatusText : "Uploader directement sur TikTok")
                                .font(.subheadline.bold())
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(api.isTikTokConnected ? PVTheme.accentViolet : Color.gray, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .disabled(!api.isTikTokConnected || api.isUploading)
                }
                .pvCardSurface()
            }
        }
    }

    // MARK: - 3. OAuth2 PKCE Connections & Keychain Setup (0 €)

    private var connectionsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // YouTube OAuth Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("YouTube Data API v3 (Gratuit)", systemImage: "play.rectangle.fill")
                        .font(.subheadline.bold())
                        .foregroundStyle(PVTheme.accentCrimson)
                    Spacer()
                    PVProPill(text: api.isYouTubeConnected ? "Connecté ✓" : "Déconnecté", tint: api.isYouTubeConnected ? PVTheme.positive : PVTheme.textSecondary)
                }
                Text("1. Crée un projet gratuit sur console.cloud.google.com → active YouTube Data API v3.\n2. Crée un ID client OAuth iOS avec URI de redirection : pokevault://oauth/youtube")
                    .font(.caption2)
                    .foregroundStyle(PVTheme.textSecondary)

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
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(PVTheme.accentCrimson, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    if api.isYouTubeConnected {
                        Button("Déconnecter", role: .destructive) {
                            Task { await api.disconnectYouTube() }
                        }
                        .font(.caption.bold())
                        .buttonStyle(.bordered)
                    }
                }
            }
            .pvCardSurface()

            // TikTok OAuth Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("TikTok API v2 (Gratuit)", systemImage: "music.note")
                        .font(.subheadline.bold())
                        .foregroundStyle(PVTheme.accentViolet)
                    Spacer()
                    PVProPill(text: api.isTikTokConnected ? "Connecté ✓" : "Déconnecté", tint: api.isTikTokConnected ? PVTheme.positive : PVTheme.textSecondary)
                }
                Text("1. Crée une Sandbox gratuite sur developers.tiktok.com → ajoute Login Kit, Display API & Content Posting API.\n2. Mets l'URI de redirection HTTPS : https://bmk94010.github.io/PokeVaultUltra/tiktok-callback.html")
                    .font(.caption2)
                    .foregroundStyle(PVTheme.textSecondary)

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
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(PVTheme.accentViolet, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    if api.isTikTokConnected {
                        Button("Déconnecter", role: .destructive) {
                            Task { await api.disconnectTikTok() }
                        }
                        .font(.caption.bold())
                        .buttonStyle(.bordered)
                    }
                }
            }
            .pvCardSurface()
        }
    }

    private func showBanner(_ text: String, isError: Bool) {
        isErrorBanner = isError
        bannerMessage = text
    }

    private func formatCompact(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1_000_000) }
        if n >= 1_000 { return String(format: "%.1fk", Double(n) / 1_000) }
        return "\(n)"
    }
}
