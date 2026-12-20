import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

extension SocialStudioHubView {
    var heroCreatorCard: some View {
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
                        .font(.footnote.bold().monospacedDigit())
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
                    .background(KardsTokens.accent(.pro), in: RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous))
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

    func statusPill(icon: String, label: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(color)
            Text(label)
                .font(.caption.bold())
                .foregroundStyle(.white.opacity(0.92))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(.black.opacity(0.32), in: Capsule())
    }

    // MARK: - 2. Studio & Montage Auto IA Section

    var studioAndAISection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Video Picker / Source Card
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Montage Automatique IA (0 €)", systemImage: "wand.and.stars")
                        .font(.headline)
                    Spacer()
                    PhotosPicker(selection: $pickedPhotoItem, matching: .videos) {
                        Label("Importer", systemImage: "plus.circle.fill")
                            .font(.footnote.bold())
                            .foregroundStyle(KardsTokens.accent())
                    }
                }

                if store.videos.isEmpty {
                    Text("Enregistre une ouverture 9:16 avec la Caméra ou importe une vidéo depuis Photos pour lancer le montage auto TikTok / YouTube Shorts.")
                        .font(.footnote)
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
                                                .font(.caption.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(vid.boosterTitle)
                                            .font(.footnote.bold())
                                            .lineLimit(1)
                                            .foregroundStyle(.primary)
                                        Text(String(format: "%+.2f €", vid.netProfitEUR))
                                            .font(.caption.bold())
                                            .foregroundStyle(vid.isProfitable ? KardsTokens.gain : KardsTokens.loss)
                                    }
                                    .frame(width: 148, alignment: .leading)
                                    .padding(10)
                                    .background(
                                        isSelected ? KardsTokens.accent().opacity(0.18) : KardsTokens.surface,
                                        in: RoundedRectangle(cornerRadius: KardsMetrics.rM)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: KardsMetrics.rM)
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
                        .font(.footnote)
                    TextField("Texte Outro", text: $outroText)
                        .textFieldStyle(.roundedBorder)
                        .font(.footnote)
                }

                if isEditingAI {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(editProgressText)
                            .font(.footnote.bold())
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
                            .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: KardsMetrics.rM))
                    }
                    .disabled(store.videos.isEmpty)
                }
            }
            .padding(16)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rL))

            // 1-Tap Direct Publish Bar (TikTok + YouTube Shorts)
            if let activeVideo = selectedVideoForEdit ?? store.videos.first {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Publication Directe 1-Tap", systemImage: "paperplane.fill")
                        .font(.headline)

                    Text(activeVideo.title)
                        .font(.subheadline.bold())
                    Text("\(activeVideo.viralCaption)\n\(activeVideo.viralHashtags)")
                        .font(.footnote)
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
                                .font(.footnote.bold())
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                        }

                        Button {
                            Task {
                                let msg = await SocialPublisherService.publish(video: activeVideo, platform: .youtubeShorts)
                                Haptics.notification(.success)
                                showToast(msg)
                            }
                        } label: {
                            Label("YouTube Shorts", systemImage: "play.rectangle.fill")
                                .font(.footnote.bold())
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(KardsTokens.loss, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                        }
                    }

                    HStack(spacing: 10) {
                        Button {
                            UIPasteboard.general.string = "\(activeVideo.title)\n\n\(activeVideo.viralCaption)\n\n\(activeVideo.viralHashtags)"
                            Haptics.notification(.success)
                            showToast("Titre + description + hashtags copiés !")
                        } label: {
                            Label("Copier Texte & Tags", systemImage: "doc.on.doc")
                                .font(.footnote.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                        }

                        Button {
                            scheduleTitle = activeVideo.title
                            scheduleCaption = activeVideo.viralCaption
                            scheduleHashtags = activeVideo.viralHashtags
                            scheduleVideoId = activeVideo.id
                            showScheduleSheet = true
                        } label: {
                            Label("Programmer", systemImage: "calendar.badge.clock")
                                .font(.footnote.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(KardsTokens.warning.opacity(0.18), in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
                .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rL))
            }
        }
    }

    // MARK: - 3. Planner / Scheduler Section (TikTok & YouTube Shorts)
}
