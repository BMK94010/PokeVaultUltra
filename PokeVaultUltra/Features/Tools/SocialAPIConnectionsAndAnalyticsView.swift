import SwiftUI
import UIKit

struct SocialAPIConnectionsAndAnalyticsView: View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var api = SocialAPIOAuthAndUploadService.shared
    @ObservedObject var cloudStore = SocialVideoCloudStore.shared
    enum HubTab: String, CaseIterable, Identifiable {
        case analytics = "Stats Live"
        case publish = "Publier API"
        case connections = "Connexions"
        var id: String { rawValue }
    }

    @State var selectedTab: HubTab = .analytics
    @State var ytClientInput: String = ""
    @State var ttKeyInput: String = ""
    @State var ttSecretInput: String = ""
    // Direct API Publish State
    @State var selectedVideoId: UUID? = nil

    @State var postTitle: String = "Ouverture Booster Pokémon ASMR #Shorts"
    @State var postCaption: String = "Booster rentable ou flop ? Cotes & jauge en direct · pokepoka.com #pokemon #ouverturebooster #pokepoka #shorts"
    @State var ytPrivacy: YouTubePrivacyStatus = .public
    @State var ytScheduleEnabled: Bool = false
    @State var ytScheduleDate: Date = Date().addingTimeInterval(3600 * 3)
    @State var ttMode: TikTokUploadMode = .inboxDraft
    @State var bannerMessage: String? = nil
    @State var isErrorBanner: Bool = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    KardsSegmented(items: HubTab.allCases, selection: $selectedTab, title: { $0.rawValue })

                    if let banner = bannerMessage {
                        Text(banner)
                            .font(.footnote.bold())
                            .foregroundStyle(KardsTokens.onAccent)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background((isErrorBanner ? KardsTokens.loss : KardsTokens.gain).opacity(0.92), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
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
            .background(KardsBackdrop(accent: KardsTokens.accent()))
            .navigationTitle("Comptes YouTube et TikTok")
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
                    .accessibilityLabel("Actualiser")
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
}

extension SocialAPIConnectionsAndAnalyticsView {
    var selectedVideo: SavedSocialVideo? {
        if let id = selectedVideoId, let v = cloudStore.videos.first(where: { $0.id == id }) {
            return v
        }
        return cloudStore.videos.first
    }

    var analyticsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !api.isYouTubeConnected && !api.isTikTokConnected {
                VStack(spacing: 10) {
                    Image(systemName: "chart.bar.xaxis")
                        .font(.largeTitle)
                        .foregroundStyle(KardsTokens.accent())
                    Text("Connecte YouTube ou TikTok")
                        .font(.headline)
                    Text("Active tes clés gratuites dans l'onglet Connexions pour suivre automatiquement tes abonnés, vues, likes et taux d'engagement vidéo par vidéo.")
                        .font(.footnote)
                        .foregroundStyle(KardsTokens.textSecondary)
                        .multilineTextAlignment(.center)
                    Button("Configurer les API gratuites") {
                        KardsMotion.animate(KardsMotion.snappy) { selectedTab = .connections }
                    }
                    .font(.subheadline.bold())
                    .foregroundStyle(KardsTokens.onAccent)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(KardsTokens.accent(), in: Capsule())
                }
                .frame(maxWidth: .infinity)
                .kardsCard(padding: 22)
            } else {
                // Combined KPIs
                let totalSubs = (api.analytics.youtubeProfile?.followersCount ?? 0) + (api.analytics.tiktokProfile?.followersCount ?? 0)
                let totalViews = (api.analytics.youtubeProfile?.totalViewsCount ?? 0) + (api.analytics.tiktokProfile?.totalViewsCount ?? 0)
                let totalLikes = (api.analytics.youtubeProfile?.totalLikesCount ?? 0) + (api.analytics.tiktokProfile?.totalLikesCount ?? 0)
                let totalVids = (api.analytics.youtubeProfile?.videoCount ?? 0) + (api.analytics.tiktokProfile?.videoCount ?? 0)

                HStack(spacing: 10) {
                    KardsStatTile(label: "Abonnés", value: formatCompact(totalSubs), tint: KardsTokens.accent(), icon: "person.2.fill")
                    KardsStatTile(label: "Vues", value: formatCompact(totalViews), tint: KardsTokens.gain, icon: "eye.fill")
                }
                HStack(spacing: 10) {
                    KardsStatTile(label: "Likes", value: formatCompact(totalLikes), tint: KardsTokens.loss, icon: "heart.fill")
                    KardsStatTile(label: "Vidéos", value: "\(totalVids)", tint: KardsTokens.warning, icon: "play.rectangle.fill")
                }

                // Per-channel cards
                if let yt = api.analytics.youtubeProfile {
                    channelSummaryCard(profile: yt, color: KardsTokens.loss, icon: "play.rectangle.fill")
                }
                if let tt = api.analytics.tiktokProfile {
                    channelSummaryCard(profile: tt, color: KardsTokens.info, icon: "music.note")
                }

                // Latest Videos Performance
                let allRemote = (api.analytics.youtubeVideos + api.analytics.tiktokVideos)
                    .sorted { $0.publishedAt > $1.publishedAt }
                if !allRemote.isEmpty {
                    KardsSection("Performances par Vidéo", subtitle: "\(allRemote.count) dernières vidéos synchronisées")
                    ForEach(allRemote) { vid in
                        HStack(spacing: 12) {
                            if let thumb = vid.thumbnailURL, let u = URL(string: thumb) {
                                AsyncImage(url: u) { img in
                                    img.resizable().scaledToFill()
                                } placeholder: { KardsTokens.surfaceElevated }
                                .frame(width: 48, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous))
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    KardsPill(
                                        text: vid.platform == .tiktok ? "TikTok" : "Shorts",
                                        tint: vid.platform == .tiktok ? KardsTokens.info : KardsTokens.loss,
                                        showDot: false
                                    )
                                    Text(String(format: "%.1f%% eng.", vid.engagementRatePercent))
                                        .font(.caption.bold().monospacedDigit())
                                        .foregroundStyle(KardsTokens.gain)
                                }
                                Text(vid.title)
                                    .font(.footnote.bold())
                                    .lineLimit(2)
                                HStack(spacing: 10) {
                                    Label(formatCompact(vid.views), systemImage: "eye")
                                    Label(formatCompact(vid.likes), systemImage: "heart")
                                    Label(formatCompact(vid.comments), systemImage: "bubble.right")
                                    if vid.shares > 0 {
                                        Label(formatCompact(vid.shares), systemImage: "arrowshape.turn.up.right")
                                    }
                                }
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(KardsTokens.textSecondary)
                            }
                            Spacer()
                        }
                        .kardsCard(padding: 12, radius: 14)
                    }
                }
            }
        }
    }

    func channelSummaryCard(profile: SocialChannelProfileStats, color: Color, icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(KardsTokens.onAccent)
                .frame(width: 42, height: 42)
                .background(color, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(profile.displayName)
                    .font(.subheadline.bold())
                Text("\(formatCompact(profile.followersCount)) abonnés · \(formatCompact(profile.totalViewsCount)) vues · \(profile.videoCount) vidéos")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(KardsTokens.textSecondary)
            }
            Spacer()
        }
        .kardsCard(padding: 12, radius: 14)
    }

    // MARK: - 2. Direct Official API Video Upload

    var directPublishSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            if cloudStore.videos.isEmpty {
                Text("Enregistre ou monte d'abord une vidéo 9:16 pour la publier directement via l'API.")
                    .font(.subheadline)
                    .foregroundStyle(KardsTokens.textSecondary)
                    .kardsCard()
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    KardsSection("1. Vidéo MP4 à envoyer")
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
                        .font(.footnote)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(KardsTokens.canvas.opacity(0.6), in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                }
                .kardsCard()

                // YouTube Direct Upload Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("YouTube Shorts · API v3", systemImage: "play.rectangle.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(KardsTokens.loss)
                        Spacer()
                        KardsPill(text: api.isYouTubeConnected ? "Connecté" : "Non connecté", tint: api.isYouTubeConnected ? KardsTokens.gain : KardsTokens.warning)
                    }
                    Picker("Visibilité", selection: $ytPrivacy) {
                        ForEach(YouTubePrivacyStatus.allCases) { st in
                            Text(st.label).tag(st)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(ytScheduleEnabled)

                    Toggle("Programmer serveur YouTube (publishAt)", isOn: $ytScheduleEnabled)
                        .font(.footnote.bold())
                    if ytScheduleEnabled {
                        DatePicker("Date de publication auto", selection: $ytScheduleDate, in: Date().addingTimeInterval(600)..., displayedComponents: [.date, .hourAndMinute])
                            .font(.footnote)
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
                        .background(api.isYouTubeConnected ? KardsTokens.loss : KardsTokens.textSecondary, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                    }
                    .disabled(!api.isYouTubeConnected || api.isUploading)
                }
                .kardsCard()

                // TikTok Direct Upload Card
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("TikTok · Content Posting API v2", systemImage: "music.note")
                            .font(.subheadline.bold())
                            .foregroundStyle(KardsTokens.info)
                        Spacer()
                        KardsPill(text: api.isTikTokConnected ? "Connecté" : "Non connecté", tint: api.isTikTokConnected ? KardsTokens.gain : KardsTokens.warning)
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
                        .foregroundStyle(KardsTokens.onAccent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(api.isTikTokConnected ? KardsTokens.info : KardsTokens.textSecondary, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                    }
                    .disabled(!api.isTikTokConnected || api.isUploading)
                }
                .kardsCard()
            }
        }
    }

    // MARK: - 3. OAuth2 PKCE Connections & Keychain Setup (0 €)
}
