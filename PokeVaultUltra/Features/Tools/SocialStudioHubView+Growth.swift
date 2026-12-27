import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

extension SocialStudioHubView {
    var growthToolboxSection: some View {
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
                                    .font(.footnote.bold())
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
                            .background(KardsTokens.canvas.opacity(0.6), in: RoundedRectangle(cornerRadius: KardsMetrics.rM))
                            .overlay(
                                RoundedRectangle(cornerRadius: KardsMetrics.rM)
                                    .strokeBorder(Color.secondary.opacity(0.16), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rL))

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
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rL))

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

    func importPickedVideo(_ item: PhotosPickerItem) async {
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

    func pipelineStepChip(number: String, title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 5) {
                Text(number)
                    .font(.caption.weight(.black))
                    .foregroundStyle(KardsTokens.onAccent)
                    .frame(width: 18, height: 18)
                    .background(active ? KardsTokens.loss : KardsTokens.accent(), in: Circle())
                Text(title)
                    .font(.caption.bold())
                    .foregroundStyle(KardsTokens.text)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(KardsTokens.surfaceElevated, in: Capsule())
        }
        .buttonStyle(.plain)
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
