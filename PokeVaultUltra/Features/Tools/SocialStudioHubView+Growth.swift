import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

extension SocialStudioHubView {
    var growthToolboxSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(SocialCopilotTool.allCases.filter { $0 != .live2h && $0 != .liveClips }) { tool in
                Button { activeCopilotTool = tool } label: {
                    KardsRow(tool.rawValue, showsChevron: true, leading: { KardsIconBadge(icon: tool.icon) })
                        .kardsCard(padding: KardsMetrics.s3)
                }
                .buttonStyle(.plain)
            }
            // Weekly Goal Card
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Objectif de la semaine", systemImage: "target")
                        .font(.headline)
                    Spacer()
                    Stepper("Vidéos par semaine", value: $store.weeklyGoalPosts, in: 1...21)
                        .labelsHidden()
                        .accessibilityValue("\(store.weeklyGoalPosts)")
                        .onChange(of: store.weeklyGoalPosts) { _, _ in store.saveAll() }
                }
                let progress = min(1.0, Double(store.publishedThisWeekCount) / Double(max(1, store.weeklyGoalPosts)))
                ProgressView(value: progress)
                    .tint(KardsTokens.gain)
                Text("\(store.publishedThisWeekCount) / \(store.weeklyGoalPosts) vidéos publiées cette semaine")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rL))

            // Viral Hooks Bank
            VStack(alignment: .leading, spacing: 10) {
                Label("Accroches à copier", systemImage: "bolt.fill")
                    .font(.headline)
                ForEach(ViralSocialCopyGenerator.viralHooks, id: \.hook) { item in
                    Button {
                        hookText = item.hook
                        UIPasteboard.general.string = item.hook
                        Haptics.selection()
                        showToast("Accroche copiée et ajoutée au montage.")
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.category.uppercased())
                                    .kardsFont(10, weight: .black)
                                    .foregroundStyle(KardsTokens.accent())
                                Text(item.hook)
                                    .font(.footnote.bold())
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer()
                            Image(systemName: "doc.on.doc")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding(10)
                        .background(KardsTokens.canvas.opacity(0.55), in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rL))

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
                                .font(.footnote.bold())
                                .foregroundStyle(.primary)
                            Text(pack.tags)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(KardsTokens.canvas.opacity(0.55), in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rL))
        }
    }

    // MARK: - Schedule Post Sheet

    var schedulePostSheet: some View {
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
                        .font(.footnote)
                }
            }
                .listRowBackground(KardsListRowBackground())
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
                        guard !plats.isEmpty else { return }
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
                        showToast("Publication planifiée. Le rappel dépend des autorisations iOS.")
                    }
                    .disabled(!scheduleTikTok && !scheduleYouTube)
                }
            }
        }
    }

    // MARK: - Helpers

    func runAIAutoEdit(on video: SavedSocialVideo) async {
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
            let saved = await store.importVideo(from: editedURL, state: synthState, isEditedWithAI: true)
            if let saved { selectedVideoForEdit = saved }
            let photos = await VideoHUDBurnInExporter.saveVideoToPhotosLibrary(url: editedURL)
            reportVideoSave(studio: saved != nil, photos: photos)
        } catch {
            showToast("Erreur montage IA : \(error.localizedDescription)")
        }
    }

    func importPickedVideo(_ item: PhotosPickerItem) async {
        defer { pickedPhotoItem = nil }
        do {
            guard let file = try await item.loadTransferable(type: StudioVideoFile.self) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            selectedVideoForEdit = try store.register(file, state: nil, isEditedWithAI: false)
            Haptics.notification(.success)
            showToast("Vidéo ajoutée à la vidéothèque.")
        } catch {
            showToast("Import vidéo impossible")
        }
    }

    func reportVideoSave(studio: Bool, photos: Bool) {
        Haptics.notification(studio || photos ? .success : .error)
        showToast(SocialVideoCloudStore.saveMessage(studio: studio, photos: photos))
    }

    func nextDate(hour: Int, minute: Int) -> Date {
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

    func showToast(_ msg: String) {
        KardsMotion.animate { toastMessage = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
            KardsMotion.animate {
                if toastMessage == msg { toastMessage = nil }
            }
        }
    }
}
