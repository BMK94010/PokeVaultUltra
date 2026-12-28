import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

extension SocialStudioHubView {
    var plannerSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Best Posting Slots Quick-Schedule
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Horaires suggérés en France", systemImage: "clock.badge.checkmark.fill")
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
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Planifier") {
                            scheduleDate = nextDate(hour: item.hour, minute: item.minute)
                            showScheduleSheet = true
                            Haptics.selection()
                        }
                        .font(.footnote.bold())
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                        .background(KardsTokens.accent().opacity(0.18), in: Capsule())
                    }
                }
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rL))

            // Scheduled Queue
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Publications prévues", systemImage: "calendar")
                        .font(.headline)
                    Spacer()
                    Button {
                        showScheduleSheet = true
                    } label: {
                        Label("Ajouter", systemImage: "plus.circle.fill").frame(minHeight: 44)
                            .font(.footnote.bold())
                    }
                }

                if store.scheduledPosts.isEmpty {
                    Text("Aucune publication prévue. Choisis un horaire pour recevoir un rappel.")
                        .font(.footnote)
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
                                        .frame(width: 44, height: 44)
                                        .foregroundStyle(post.isPublished ? KardsTokens.gain : .secondary)
                                }
                                .accessibilityLabel(post.isPublished ? "Marquer non publié" : "Marquer publié")
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(post.title)
                                        .font(.subheadline.bold())
                                        .strikethrough(post.isPublished)
                                    HStack(spacing: 6) {
                                        Text(post.scheduledAt.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption.bold())
                                            .foregroundStyle(KardsTokens.warning)
                                        ForEach(post.platforms) { p in
                                            Text(p.rawValue)
                                                .font(.caption.bold())
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.secondary.opacity(0.16), in: Capsule())
                                        }
                                    }
                                }
                                Spacer()
                                Button(role: .destructive) {
                                    pendingPostDeletion = post
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.footnote)
                                        .foregroundStyle(KardsTokens.loss).frame(width: 44, height: 44)
                                }
                                .accessibilityLabel("Supprimer la publication \(post.title)")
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
                                            Label("Publier sur \(plat.rawValue)", systemImage: plat.icon).frame(minHeight: 44)
                                                .font(.caption.bold())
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
                        .background(KardsTokens.canvas.opacity(0.55), in: RoundedRectangle(cornerRadius: KardsMetrics.rM))
                    }
                }
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rL))
        }
    }

    // MARK: - 4. Cloud Video Library Section (0€ SideStore)

    var cloudLibrarySection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Vidéothèque", systemImage: "icloud.and.arrow.up.fill")
                        .font(.headline)
                    Spacer()
                    PhotosPicker(selection: $pickedPhotoItem, matching: .videos) {
                        Label("Importer", systemImage: "plus").frame(minHeight: 44)
                            .font(.footnote.bold())
                    }
                    .disabled(pickedPhotoItem != nil)
                }
                Text("Retrouve tes vidéos et leur bilan. Partage un lien ou exporte le fichier.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                if let msg = store.uploadStatusMessage {
                    Text(msg)
                        .font(.footnote.bold())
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
                            .font(.footnote.bold())
                            .foregroundStyle(KardsTokens.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                    }
                }
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rL))

            if store.videos.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "film.stack")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("Aucune vidéo enregistrée")
                        .font(.subheadline.bold())
                    Text("Lance la Caméra 9:16 pour enregistrer ton 1er booster ou importe une vidéo.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(28)
                .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rL))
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
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                Button {
                                    editorVideoURL = vid.localURL
                                    showInteractiveEditor = true
                                    Haptics.selection()
                                } label: {
                                    Label("Monter la vidéo", systemImage: "wand.and.stars")
                                        .font(.caption.bold())
                                        .foregroundStyle(KardsTokens.onAccent)
                                        .padding(.horizontal, 10)
                                        .frame(minHeight: 44)
                                        .background(KardsTokens.accent(), in: Capsule())
                                }
                                .padding(.top, 4)
                            }
                            Spacer()
                            Text(vid.netProfitEUR.formattedSignedEUR()).currencyStyle()
                                .font(.footnote.bold())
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
                                    .font(.caption.monospacedDigit())
                                    .lineLimit(1)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button("Copier le lien") {
                                    UIPasteboard.general.string = urlStr
                                    Haptics.notification(.success)
                                    showToast("Lien copié !")
                                }
                                .frame(minHeight: 44)
                                .font(.caption.bold())
                            }
                        }

                        KardsAdaptiveStack {
                            Button {
                                Task { await store.uploadToCloud(video: vid) }
                            } label: {
                                if store.isUploadingVideoId == vid.id {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Label(vid.cloudShareURL == nil ? "Sauvegarder" : "Synchroniser", systemImage: "icloud.and.arrow.up")
                                }
                            }
                            .font(.footnote.bold())
                            .padding(.horizontal, 10)
                            .frame(minHeight: 44)
                            .background(KardsTokens.info.opacity(0.18), in: Capsule())

                            Button {
                                shareURL = ShareableURL(url: vid.localURL)
                            } label: {
                                Label("Partager", systemImage: "square.and.arrow.up")
                            }
                            .font(.footnote.bold())
                            .padding(.horizontal, 10)
                            .frame(minHeight: 44)
                            .background(Color.secondary.opacity(0.16), in: Capsule())

                            Spacer()

                            Button(role: .destructive) {
                                pendingVideoDeletion = vid
                                Haptics.selection()
                            } label: {
                                Image(systemName: "trash")
                                    .font(.footnote)
                                    .foregroundStyle(KardsTokens.loss)
                                    .frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Supprimer la vidéo \(vid.boosterTitle)")
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(14)
                    .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rM))
                }
            }
        }
    }

    // MARK: - 5. Creator Growth Toolbox (Hooks, Hashtags, Weekly Goal, OBS Quick Status)
}
