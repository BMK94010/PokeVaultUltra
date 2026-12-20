import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

// MARK: - Onglet Réseaux Sociaux (TikTok & YouTube Shorts Creator Studio · PokéPoka)

struct SocialStudioHubView: View {
    @Environment(AppContainer.self) private var container
    @StateObject private var store = SocialVideoCloudStore.shared
    @StateObject private var obsServer = OBSLocalHTTPServer.shared

    enum StudioSection: String, CaseIterable, Identifiable {
        case studio = "Studio & IA"
        case planner = "Planning"
        case cloud = "Cloud"
        case toolbox = "Croissance"

        var id: String { rawValue }
    }

    @State private var selectedSection: StudioSection = .studio
    @State private var showLiveCamera = false
    @State private var showInteractiveEditor = false
    @State private var editorVideoURL: URL? = nil
    @State private var showLiveBuyerCart = false
    @State private var showSocialAPIHub = false
    @State private var showProCameraSheet = false
    @State private var proSettings = ProCameraSettings.load()

    // AI Auto-Edit State (Default: ASMR / Sans Voix — keeps booster sound + visual Hook/Outro!)
    @State private var selectedVideoForEdit: SavedSocialVideo? = nil
    @State private var autoCutSilences = false
    @State private var autoSubtitlesFR = false
    @State private var addHookAndOutro = true
    @State private var hookText = "Ce booster à 5,50 € est-il rentable ?"
    @State private var outroText = "pokepoka.com · Abonne-toi !"
    @State private var isEditingAI = false
    @State private var editProgressText = ""

    // Schedule Sheet State
    @State private var showScheduleSheet = false
    @State private var scheduleTitle = "Ouverture Booster 30e Anniversaire #Shorts"
    @State private var scheduleCaption = "Coût vs Cotes en direct — Dis en commentaire si on est rentable ! pokepoka.com"
    @State private var scheduleHashtags = "#pokemon #ouverturebooster #pokepoka #tcg #shorts"
    @State private var scheduleDate = Date().addingTimeInterval(3600)
    @State private var scheduleTikTok = true
    @State private var scheduleYouTube = true
    @State private var scheduleVideoId: UUID? = nil

    // Video Import / Share
    @State private var pickedPhotoItem: PhotosPickerItem? = nil
    @State private var shareURL: ShareableURL? = nil
    @State private var activeCopilotTool: SocialCopilotTool? = nil
    @State private var toastMessage: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // 1. Hero Creator Studio Card
                    heroCreatorCard

                    // 1b. v8.0 3-Step Creator Pipeline (Capturer -> Jauge & Hits -> Publier API)
                    HStack(spacing: 6) {
                        pipelineStepChip(number: "1", title: "Capturer", active: selectedSection == .studio) {
                            showLiveCamera = true
                        }
                        Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(KardsTokens.textSecondary)
                        pipelineStepChip(number: "2", title: "Monter", active: false) {
                            showInteractiveEditor = true
                        }
                        Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(KardsTokens.textSecondary)
                        pipelineStepChip(number: "3", title: "Publier", active: false) {
                            showSocialAPIHub = true
                        }
                    }
                    .kardsCard(padding: 10, radius: 14)

                    // 2. Clean 120 Hz Pro Segmented Switcher
                    KardsSegmented(
                        items: StudioSection.allCases,
                        selection: $selectedSection,
                        title: { $0.rawValue }
                    )

                    // 3. Active Section Content
                    switch selectedSection {
                    case .studio:
                        studioAndAISection
                    case .planner:
                        plannerSection
                    case .cloud:
                        cloudLibrarySection
                    case .toolbox:
                        growthToolboxSection
                    }
                }
                .padding(.horizontal, KardsMetrics.s5)
                .padding(.top, KardsMetrics.s2)
                .padding(.bottom, KardsMetrics.dockClearance)
            }
            .background(KardsTokens.canvas.ignoresSafeArea())
            .navigationTitle("Studio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        showSocialAPIHub = true
                        Haptics.selection()
                    } label: {
                        Image(systemName: "chart.bar.xaxis")
                            .font(.subheadline.bold())
                    }
                    .accessibilityLabel("Statistiques")
                    Button {
                        showLiveBuyerCart = true
                        Haptics.selection()
                    } label: {
                        Image(systemName: "cart.fill")
                            .font(.subheadline.bold())
                    }
                    .accessibilityLabel("Panier de live")
                    Button {
                        showProCameraSheet = true
                        Haptics.selection()
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.subheadline.bold())
                    }
                    .accessibilityLabel("Réglages")
                }
            }
            .overlay(alignment: .top) {
                if let toast = toastMessage {
                    Text(toast)
                        .font(.caption.bold())
                        .foregroundStyle(KardsTokens.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(KardsTokens.accent().opacity(0.95), in: Capsule())
                        .shadow(radius: 8)
                        .padding(.top, 6)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .fullScreenCover(isPresented: $showLiveCamera) {
                LiveVideoRecorderAndOBSView()
            }
            .fullScreenCover(isPresented: $showInteractiveEditor) {
                InteractiveVideoEditorView(initialVideoURL: editorVideoURL)
            }
            .sheet(isPresented: $showProCameraSheet) {
                ProCameraSettingsSheet(settings: Binding(
                    get: { proSettings },
                    set: {
                        proSettings = $0
                        $0.save()
                    }
                ))
            }
            .sheet(isPresented: $showScheduleSheet) {
                schedulePostSheet
            }
            .sheet(item: $shareURL) { item in
                ShareSheet(activityItems: [item.url])
            }
            .sheet(item: $activeCopilotTool) { tool in
                SocialCopilotToolDetailView(tool: tool)
            }
            .sheet(isPresented: $showLiveBuyerCart) {
                LiveBuyerCartView()
            }
            .sheet(isPresented: $showSocialAPIHub) {
                SocialAPIConnectionsAndAnalyticsView()
            }
            .onChange(of: pickedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task { await importPickedVideo(newItem) }
            }
        }
    }

    // MARK: - 1. v9.0 Obsidian Director's Deck (2-Giant-Bento Hero)

    private var heroCreatorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    KardsMicroLabel(text: "Vidéos 9:16 sans voix")
                    Text("Studio")
                        .kardsText(.display)
                        .foregroundStyle(KardsTokens.text)
                }
                Spacer()
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill").foregroundStyle(KardsTokens.accent(.pro))
                    Text("\(store.currentStreakDays)j · \(store.publishedThisWeekCount)/\(store.weeklyGoalPosts)")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(KardsTokens.text)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(KardsTokens.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(KardsTokens.hairline, lineWidth: 1))
            }

            // 2 Giant Asymmetric Bento Launch Cards
            HStack(spacing: 12) {
                Button {
                    Haptics.impact(.medium)
                    showLiveCamera = true
                } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        Image(systemName: "video.fill")
                            .kardsFont(20, weight: .semibold)
                            .foregroundStyle(KardsTokens.onAccent)
                            .frame(width: 40, height: 40)
                            .background(KardsTokens.onAccent.opacity(0.15), in: Circle())
                        Spacer(minLength: 8)
                        KardsMicroLabel(text: "Caméra", color: KardsTokens.onAccent.opacity(0.8))
                        Text("Filmer 9:16")
                            .kardsFont(18, weight: .bold, design: .rounded)
                            .foregroundStyle(KardsTokens.onAccent)
                    }
                    .frame(maxWidth: .infinity, minHeight: 132, alignment: .topLeading)
                    .padding(16)
                    .background(KardsTokens.accent(.pro), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .buttonStyle(KardsPressStyle())

                Button {
                    Haptics.impact(.medium)
                    editorVideoURL = store.videos.first?.localURL
                    showInteractiveEditor = true
                } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        Image(systemName: "wand.and.stars")
                            .kardsFont(22, weight: .bold)
                            .foregroundStyle(KardsTokens.accent(.perso))
                            .frame(width: 42, height: 42)
                            .background(KardsTokens.accent(.perso).opacity(0.15), in: Circle())
                        Spacer(minLength: 8)
                        KardsMicroLabel(text: "Montage")
                        Text("Jauge +XX €")
                            .kardsFont(18, weight: .black, design: .rounded)
                            .foregroundStyle(KardsTokens.text)
                    }
                    .frame(maxWidth: .infinity, minHeight: 138, alignment: .topLeading)
                    .kardsCard(padding: 16, radius: 24, tint: KardsTokens.accent(.perso))
                }
                .buttonStyle(KardsPressStyle())
            }
        }
    }

    private func statusPill(icon: String, label: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption2)
                .foregroundStyle(color)
            Text(label)
                .font(.caption2.bold())
                .foregroundStyle(.white.opacity(0.92))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(.black.opacity(0.32), in: Capsule())
    }

    // MARK: - 2. Studio & Montage Auto IA Section

    private var studioAndAISection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Video Picker / Source Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Montage Automatique IA (0 €)", systemImage: "wand.and.stars")
                        .font(.headline)
                    Spacer()
                    PhotosPicker(selection: $pickedPhotoItem, matching: .videos) {
                        Label("Importer", systemImage: "plus.circle.fill")
                            .font(.caption.bold())
                            .foregroundStyle(KardsTokens.accent())
                    }
                }

                if store.videos.isEmpty {
                    Text("Enregistre une ouverture 9:16 avec la Caméra ou importe une vidéo depuis Photos pour lancer le montage auto TikTok / YouTube Shorts.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(store.videos.prefix(8)) { vid in
                                let isSelected = (selectedVideoForEdit?.id ?? store.videos.first?.id) == vid.id
                                Button {
                                    selectedVideoForEdit = vid
                                    Haptics.selection()
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Image(systemName: vid.isEditedWithAI ? "sparkles" : "film")
                                                .foregroundStyle(vid.isEditedWithAI ? KardsTokens.warning : .secondary)
                                            Spacer()
                                            Text("\(Int(vid.durationSeconds))s")
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(vid.boosterTitle)
                                            .font(.caption.bold())
                                            .lineLimit(1)
                                            .foregroundStyle(.primary)
                                        Text(String(format: "%+.2f €", vid.netProfitEUR))
                                            .font(.caption2.bold())
                                            .foregroundStyle(vid.isProfitable ? KardsTokens.gain : KardsTokens.loss)
                                    }
                                    .frame(width: 148, alignment: .leading)
                                    .padding(10)
                                    .background(
                                        isSelected ? KardsTokens.accent().opacity(0.18) : KardsTokens.surface,
                                        in: RoundedRectangle(cornerRadius: 14)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14)
                                            .strokeBorder(isSelected ? KardsTokens.accent() : Color.secondary.opacity(0.18), lineWidth: 1.4)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                Divider()

                // AI Auto-Edit Toggles (ASMR / Sans Voix ready by default!)
                Toggle("Hook visuel d'accroche + Outro PokéPoka (sans voix)", isOn: $addHookAndOutro)
                    .font(.subheadline)
                Toggle("Couper les temps morts longs (optionnel si tu parles)", isOn: $autoCutSilences)
                    .font(.subheadline)
                Toggle("Sous-titres vocaux FR (uniquement si tu parles)", isOn: $autoSubtitlesFR)
                    .font(.subheadline)

                if addHookAndOutro {
                    TextField("Texte du Hook (2 premières secondes)", text: $hookText)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                    TextField("Texte Outro", text: $outroText)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                }

                if isEditingAI {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(editProgressText)
                            .font(.caption.bold())
                            .foregroundStyle(KardsTokens.accent())
                    }
                    .padding(.vertical, 6)
                } else {
                    Button {
                        if let target = selectedVideoForEdit ?? store.videos.first {
                            Task { await runAIAutoEdit(on: target) }
                        } else {
                            showToast("Enregistre ou importe d'abord une vidéo 9:16")
                        }
                    } label: {
                        Label("Lancer le Montage Auto IA (0 €)", systemImage: "sparkles")
                            .font(.subheadline.bold())
                            .foregroundStyle(KardsTokens.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(store.videos.isEmpty)
                }
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 18))

            // 1-Tap Direct Publish Bar (TikTok + YouTube Shorts)
            if let activeVideo = selectedVideoForEdit ?? store.videos.first {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Publication Directe 1-Tap", systemImage: "paperplane.fill")
                        .font(.headline)

                    Text(activeVideo.title)
                        .font(.subheadline.bold())
                    Text("\(activeVideo.viralCaption)\n\(activeVideo.viralHashtags)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(4)

                    HStack(spacing: 10) {
                        Button {
                            Task {
                                let msg = await SocialPublisherService.publish(video: activeVideo, platform: .tiktok)
                                Haptics.notification(.success)
                                showToast(msg)
                            }
                        } label: {
                            Label("Publier TikTok", systemImage: "music.note.tv.fill")
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Color(red: 0.96, green: 0.14, blue: 0.36), in: RoundedRectangle(cornerRadius: 12))
                        }

                        Button {
                            Task {
                                let msg = await SocialPublisherService.publish(video: activeVideo, platform: .youtubeShorts)
                                Haptics.notification(.success)
                                showToast(msg)
                            }
                        } label: {
                            Label("YouTube Shorts", systemImage: "play.rectangle.fill")
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Color(red: 0.88, green: 0.08, blue: 0.08), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }

                    HStack(spacing: 10) {
                        Button {
                            UIPasteboard.general.string = "\(activeVideo.title)\n\n\(activeVideo.viralCaption)\n\n\(activeVideo.viralHashtags)"
                            Haptics.notification(.success)
                            showToast("Titre + description + hashtags copiés !")
                        } label: {
                            Label("Copier Texte & Tags", systemImage: "doc.on.doc")
                                .font(.caption.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                        }

                        Button {
                            scheduleTitle = activeVideo.title
                            scheduleCaption = activeVideo.viralCaption
                            scheduleHashtags = activeVideo.viralHashtags
                            scheduleVideoId = activeVideo.id
                            showScheduleSheet = true
                        } label: {
                            Label("Programmer", systemImage: "calendar.badge.clock")
                                .font(.caption.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(KardsTokens.warning.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
                .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 18))
            }
        }
    }

    // MARK: - 3. Planner / Scheduler Section (TikTok & YouTube Shorts)

    private var plannerSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Best Posting Slots Quick-Schedule
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Meilleurs Créneaux FR (TikTok & Shorts)", systemImage: "clock.badge.checkmark.fill")
                        .font(.headline)
                    Spacer()
                }
                ForEach(ViralSocialCopyGenerator.bestPostingSlotsFR, id: \.slot) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.slot)
                                .font(.subheadline.bold())
                                .foregroundStyle(KardsTokens.accent())
                            Text(item.reason)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Planifier") {
                            scheduleDate = nextDate(hour: item.hour, minute: item.minute)
                            showScheduleSheet = true
                            Haptics.selection()
                        }
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(KardsTokens.accent().opacity(0.18), in: Capsule())
                    }
                }
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 18))

            // Scheduled Queue
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Publications Programmées", systemImage: "calendar")
                        .font(.headline)
                    Spacer()
                    Button {
                        showScheduleSheet = true
                    } label: {
                        Label("Ajouter", systemImage: "plus.circle.fill")
                            .font(.caption.bold())
                    }
                }

                if store.scheduledPosts.isEmpty {
                    Text("Aucune vidéo programmée. Planifie un TikTok ou un YouTube Short pour recevoir une notification iOS à l'heure exacte et publier en 1 tap.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 6)
                } else {
                    ForEach(store.scheduledPosts) { post in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .top) {
                                Button {
                                    store.togglePostPublished(post)
                                    Haptics.selection()
                                } label: {
                                    Image(systemName: post.isPublished ? "checkmark.circle.fill" : "circle")
                                        .font(.title3)
                                        .foregroundStyle(post.isPublished ? KardsTokens.gain : .secondary)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(post.title)
                                        .font(.subheadline.bold())
                                        .strikethrough(post.isPublished)
                                    HStack(spacing: 6) {
                                        Text(post.scheduledAt.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption2.bold())
                                            .foregroundStyle(KardsTokens.warning)
                                        ForEach(post.platforms) { p in
                                            Text(p.rawValue)
                                                .kardsFont(10, weight: .bold)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.secondary.opacity(0.16), in: Capsule())
                                        }
                                    }
                                }
                                Spacer()
                                Button(role: .destructive) {
                                    store.deleteScheduledPost(post)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.caption)
                                        .foregroundStyle(.red.opacity(0.8))
                                }
                                .accessibilityLabel("Supprimer")
                            }

                            if !post.isPublished, let vidId = post.videoId,
                               let vid = store.videos.first(where: { $0.id == vidId }) {
                                HStack(spacing: 8) {
                                    ForEach(post.platforms) { plat in
                                        Button {
                                            Task {
                                                let msg = await SocialPublisherService.publish(
                                                    video: vid,
                                                    platform: plat,
                                                    customCaption: post.caption,
                                                    customHashtags: post.hashtags
                                                )
                                                store.togglePostPublished(post)
                                                showToast(msg)
                                            }
                                        } label: {
                                            Label("Poster sur \(plat.rawValue)", systemImage: plat.icon)
                                                .font(.caption2.bold())
                                                .foregroundStyle(KardsTokens.onAccent)
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .background(KardsTokens.accent(), in: Capsule())
                                        }
                                    }
                                }
                            }
                        }
                        .padding(12)
                        .background(KardsTokens.canvas.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 18))
        }
    }

    // MARK: - 4. Cloud Video Library Section (0€ SideStore)

    private var cloudLibrarySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Cloud Vidéos (0 €)", systemImage: "icloud.and.arrow.up.fill")
                        .font(.headline)
                    Spacer()
                    PhotosPicker(selection: $pickedPhotoItem, matching: .videos) {
                        Label("Importer MP4", systemImage: "plus")
                            .font(.caption.bold())
                    }
                }
                Text("Toutes tes vidéos 9:16 sont archivées ici avec leur bilan. Envoie-les sur le Cloud en 1 tap (lien partageable 0 € ou export Fichiers / iCloud Drive / Google Drive).")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let msg = store.uploadStatusMessage {
                    Text(msg)
                        .font(.caption.bold())
                        .foregroundStyle(KardsTokens.gain)
                }

                if !store.videos.isEmpty {
                    Button {
                        showToast("Assemblage Best-Of 9:16 (Top 5 Hits) en cours…")
                        Task {
                            do {
                                _ = try await WeeklyBestOfCompilerService.compileTopHits(from: store.videos)
                                await MainActor.run {
                                    Haptics.success()
                                    showToast("Compil' Best-Of 9:16 ajoutée à ta bibliothèque !")
                                }
                            } catch {
                                await MainActor.run {
                                    showToast("Best-Of : \(error.localizedDescription)")
                                }
                            }
                        }
                    } label: {
                        Label("Compil' Best-Of Semaine (Top 5 Hits · 9:16)", systemImage: "sparkles.tv.fill")
                            .font(.caption.bold())
                            .foregroundStyle(KardsTokens.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 18))

            if store.videos.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "film.stack")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("Aucune vidéo enregistrée")
                        .font(.subheadline.bold())
                    Text("Lance la Caméra 9:16 pour enregistrer ton 1er booster ou importe une vidéo.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(28)
                .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 18))
            } else {
                ForEach(store.videos) { vid in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(vid.boosterTitle)
                                        .font(.subheadline.bold())
                                    if vid.isEditedWithAI {
                                        Text("IA")
                                            .kardsFont(9, weight: .black)
                                            .foregroundStyle(.black)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 2)
                                            .background(KardsTokens.warning, in: Capsule())
                                    }
                                }
                                Text("\(vid.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(Int(vid.durationSeconds))s · \(vid.hitsCount) hit(s)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)

                                Button {
                                    editorVideoURL = vid.localURL
                                    showInteractiveEditor = true
                                    Haptics.selection()
                                } label: {
                                    Label("Monter & Jauge +XX €", systemImage: "wand.and.stars")
                                        .font(.caption2.bold())
                                        .foregroundStyle(KardsTokens.onAccent)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(KardsTokens.accent(), in: Capsule())
                                }
                                .padding(.top, 4)
                            }
                            Spacer()
                            Text(String(format: "%+.2f €", vid.netProfitEUR))
                                .font(.caption.bold())
                                .foregroundStyle(vid.isProfitable ? KardsTokens.gain : KardsTokens.loss)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background((vid.isProfitable ? KardsTokens.gain : KardsTokens.loss).opacity(0.16), in: Capsule())
                        }

                        if let urlStr = vid.cloudShareURL {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.icloud.fill")
                                    .foregroundStyle(KardsTokens.gain)
                                Text(urlStr)
                                    .font(.caption2.monospaced())
                                    .lineLimit(1)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button("Copier lien") {
                                    UIPasteboard.general.string = urlStr
                                    Haptics.notification(.success)
                                    showToast("Lien Cloud copié !")
                                }
                                .font(.caption2.bold())
                            }
                        }

                        HStack(spacing: 8) {
                            Button {
                                Task { await store.uploadToCloud(video: vid) }
                            } label: {
                                if store.isUploadingVideoId == vid.id {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Label(vid.cloudShareURL == nil ? "Envoyer Cloud" : "Re-sync", systemImage: "icloud.and.arrow.up")
                                }
                            }
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(KardsTokens.info.opacity(0.18), in: Capsule())

                            Button {
                                shareURL = ShareableURL(url: vid.localURL)
                            } label: {
                                Label("Fichiers / Partager", systemImage: "square.and.arrow.up")
                            }
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Color.secondary.opacity(0.16), in: Capsule())

                            Spacer()

                            Button(role: .destructive) {
                                store.deleteVideo(vid)
                                Haptics.selection()
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                                    .foregroundStyle(KardsTokens.loss)
                                    .padding(7)
                            }
                            .accessibilityLabel("Supprimer")
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(14)
                    .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
    }

    // MARK: - 5. Creator Growth Toolbox (Hooks, Hashtags, Weekly Goal, OBS Quick Status)

    private var growthToolboxSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 10-Tool Creator Copilot Grid (TikTok & YouTube Shorts · ASMR Sans Voix)
            VStack(alignment: .leading, spacing: 10) {
                Label("10 Outils Copilote TikTok & Shorts", systemImage: "sparkles")
                    .font(.headline)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(SocialCopilotTool.allCases) { tool in
                        Button {
                            activeCopilotTool = tool
                            Haptics.selection()
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Image(systemName: tool.icon)
                                    .font(.title3)
                                    .foregroundStyle(KardsTokens.accent())
                                Text(tool.rawValue)
                                    .font(.caption.bold())
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(tool.subtitle)
                                    .kardsFont(10)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(11)
                            .background(KardsTokens.canvas.opacity(0.6), in: RoundedRectangle(cornerRadius: 14))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .strokeBorder(Color.secondary.opacity(0.16), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 18))

            // Weekly Goal Card
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Objectif Hebdo (TikTok + Shorts)", systemImage: "target")
                        .font(.headline)
                    Spacer()
                    Stepper("\(store.weeklyGoalPosts)/sem", value: $store.weeklyGoalPosts, in: 1...21)
                        .labelsHidden()
                        .onChange(of: store.weeklyGoalPosts) { _, _ in store.saveAll() }
                }
                let progress = min(1.0, Double(store.publishedThisWeekCount) / Double(max(1, store.weeklyGoalPosts)))
                ProgressView(value: progress)
                    .tint(KardsTokens.gain)
                Text("\(store.publishedThisWeekCount) / \(store.weeklyGoalPosts) vidéos publiées cette semaine · Streak actuel : \(store.currentStreakDays) jour(s)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 18))

            // Viral Hooks Bank
            VStack(alignment: .leading, spacing: 10) {
                Label("Banque de Hooks Viraux Pokémon (1-Tap)", systemImage: "bolt.fill")
                    .font(.headline)
                ForEach(ViralSocialCopyGenerator.viralHooks, id: \.hook) { item in
                    Button {
                        hookText = item.hook
                        UIPasteboard.general.string = item.hook
                        Haptics.selection()
                        showToast("Hook copié & chargé dans le Montage IA !")
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.category.uppercased())
                                    .kardsFont(10, weight: .black)
                                    .foregroundStyle(KardsTokens.accent())
                                Text(item.hook)
                                    .font(.caption.bold())
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer()
                            Image(systemName: "doc.on.doc")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(10)
                        .background(KardsTokens.canvas.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 18))

            // Hashtag Packs
            VStack(alignment: .leading, spacing: 10) {
                Label("Packs Hashtags TikTok & YouTube Shorts", systemImage: "number")
                    .font(.headline)
                ForEach(ViralSocialCopyGenerator.hashtagPacks, id: \.name) { pack in
                    Button {
                        UIPasteboard.general.string = pack.tags
                        Haptics.notification(.success)
                        showToast("Pack hashtags copié !")
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(pack.name)
                                .font(.caption.bold())
                                .foregroundStyle(.primary)
                            Text(pack.tags)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(KardsTokens.canvas.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 18))
        }
    }

    // MARK: - Schedule Post Sheet

    private var schedulePostSheet: some View {
        NavigationStack {
            Form {
                Group {
                Section("Vidéo & Plateformes") {
                    if !store.videos.isEmpty {
                        Picker("Vidéo associée", selection: $scheduleVideoId) {
                            Text("Aucune (rappel seul)").tag(UUID?.none)
                            ForEach(store.videos) { v in
                                Text("\(v.boosterTitle) (\(Int(v.durationSeconds))s)").tag(Optional(v.id))
                            }
                        }
                    }
                    Toggle("TikTok", isOn: $scheduleTikTok)
                    Toggle("YouTube Shorts", isOn: $scheduleYouTube)
                    DatePicker("Date & Heure de publication", selection: $scheduleDate, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                }

                Section("Titre, Description & Hashtags") {
                    TextField("Titre", text: $scheduleTitle)
                    TextField("Description", text: $scheduleCaption, axis: .vertical)
                        .lineLimit(3...6)
                    TextField("Hashtags", text: $scheduleHashtags)
                        .font(.caption)
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Programmer une vidéo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { showScheduleSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Planifier") {
                        var plats: [SocialPlatform] = []
                        if scheduleTikTok { plats.append(.tiktok) }
                        if scheduleYouTube { plats.append(.youtubeShorts) }
                        if plats.isEmpty { plats = [.tiktok] }
                        let post = ScheduledSocialPost(
                            videoId: scheduleVideoId,
                            title: scheduleTitle.isEmpty ? "Ouverture Booster" : scheduleTitle,
                            caption: scheduleCaption,
                            hashtags: scheduleHashtags,
                            platforms: plats,
                            scheduledAt: scheduleDate
                        )
                        store.schedulePost(post)
                        showScheduleSheet = false
                        Haptics.notification(.success)
                        showToast("Publication programmée + rappel iOS activé !")
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private func runAIAutoEdit(on video: SavedSocialVideo) async {
        isEditingAI = true
        editProgressText = "Préparation du montage auto IA…"
        defer { isEditingAI = false }
        do {
            let opts = AutoEditOptions(
                autoCutSilences: autoCutSilences,
                autoSubtitlesFR: autoSubtitlesFR,
                addHookAndOutro: addHookAndOutro,
                hookText: hookText,
                outroSummary: outroText
            )
            let editedURL = try await SocialAutoVideoEditor.runAutoEdit(
                sourceURL: video.localURL,
                options: opts
            ) { status in
                Task { @MainActor in
                    editProgressText = status
                }
            }
            let synthState = OBSLiveOverlayState(
                boosterTitle: video.boosterTitle,
                boosterStartPriceEUR: video.totalCostEUR,
                boostersCount: 1,
                hits: [],
                soundEnabled: true,
                updatedAt: Date()
            )
            if let saved = store.importVideo(from: editedURL, state: synthState, isEditedWithAI: true) {
                selectedVideoForEdit = saved
            }
            _ = await VideoHUDBurnInExporter.saveVideoToPhotosLibrary(url: editedURL)
            Haptics.notification(.success)
            showToast("Montage Auto IA terminé & enregistré dans Photos + Cloud !")
        } catch {
            showToast("Erreur montage IA : \(error.localizedDescription)")
        }
    }

    private func importPickedVideo(_ item: PhotosPickerItem) async {
        defer { pickedPhotoItem = nil }
        do {
            if let data = try await item.loadTransferable(type: Data.self) {
                let tmp = FileManager.default.temporaryDirectory
                    .appendingPathComponent("import_\(Int(Date().timeIntervalSince1970)).mp4")
                try data.write(to: tmp)
                if let saved = store.importVideo(from: tmp, state: nil, isEditedWithAI: false) {
                    selectedVideoForEdit = saved
                    Haptics.notification(.success)
                    showToast("Vidéo importée dans ton Studio Réseaux !")
                }
            }
        } catch {
            showToast("Import vidéo impossible")
        }
    }

    private func nextDate(hour: Int, minute: Int) -> Date {
        let cal = Calendar.current
        var comps = cal.dateComponents([.year, .month, .day], from: Date())
        comps.hour = hour
        comps.minute = minute
        let candidate = cal.date(from: comps) ?? Date().addingTimeInterval(3600)
        if candidate <= Date() {
            return cal.date(byAdding: .day, value: 1, to: candidate) ?? candidate
        }
        return candidate
    }

    private func pipelineStepChip(number: String, title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 5) {
                Text(number)
                    .font(.caption2.weight(.black))
                    .foregroundStyle(KardsTokens.onAccent)
                    .frame(width: 18, height: 18)
                    .background(active ? KardsTokens.loss : KardsTokens.accent(), in: Circle())
                Text(title)
                    .font(.caption2.bold())
                    .foregroundStyle(KardsTokens.text)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(KardsTokens.surfaceElevated, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func showToast(_ msg: String) {
        KardsMotion.animate { toastMessage = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
            KardsMotion.animate {
                if toastMessage == msg { toastMessage = nil }
            }
        }
    }
}
