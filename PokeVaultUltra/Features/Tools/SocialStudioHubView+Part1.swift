import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

extension SocialStudioHubView {
    var heroCreatorCard: some View {
        let accentPro = KardsTokens.accent(.pro)
        let accentGold = KardsTokens.accent(.perso)
        return VStack(alignment: .leading, spacing: 14) {
            // Header with live creator status + streak
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Color(kardsHex: 0xFF4557))
                            .frame(width: 7, height: 7)
                        Text("STUDIO 9:16 · SANS VOIX")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(KardsTokens.textSecondary)
                    }
                    Text("Créateur")
                        .kardsText(.display)
                        .foregroundStyle(KardsTokens.text)
                }
                Spacer()
                HStack(spacing: 5) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(accentGold)
                    Text("\(store.currentStreakDays)j")
                        .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(KardsTokens.text)
                    Text("·")
                        .foregroundStyle(KardsTokens.textSecondary)
                    Text("\(store.publishedThisWeekCount)/\(store.weeklyGoalPosts)")
                        .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(KardsTokens.textSecondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(KardsTokens.surfaceRaised, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
            }

            // Primary Cinema Recording Deck
            Button {
                Haptics.impact(.medium)
                showLiveCamera = true
            } label: {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(Color(kardsHex: 0xFF4557).opacity(0.18))
                            .frame(width: 54, height: 54)
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [Color(kardsHex: 0xFF4D5E), Color(kardsHex: 0xD92638)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 40, height: 40)
                            .shadow(color: Color(kardsHex: 0xFF4557).opacity(0.45), radius: 10, y: 3)
                        Image(systemName: "video.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Enregistrer une ouverture 9:16")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(KardsTokens.text)
                        Text("Caméra Pro · Jauge rentabilité · ASMR sans voix")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(KardsTokens.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(KardsTokens.textSecondary)
                }
                .padding(14)
                .background(
                    ZStack {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(KardsTokens.surface)
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color(kardsHex: 0xFF4557).opacity(0.14), accentPro.opacity(0.08), .clear],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color(kardsHex: 0xFF4557).opacity(0.45), Color.white.opacity(0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
                .shadow(color: .black.opacity(0.30), radius: 14, y: 6)
            }
            .buttonStyle(KardsPressStyle())

            // Compact 3-Action Studio Strip (Montage / Publier / Live)
            HStack(spacing: 10) {
                studioQuickTile(
                    icon: "wand.and.stars",
                    title: "Jauge +XX €",
                    subtitle: "Montage",
                    tint: accentGold
                ) {
                    editorVideoURL = store.videos.first?.localURL
                    showInteractiveEditor = true
                }

                studioQuickTile(
                    icon: "paperplane.fill",
                    title: "Publier",
                    subtitle: "TikTok · YT",
                    tint: accentPro
                ) {
                    showSocialAPIHub = true
                }

                studioQuickTile(
                    icon: "cart.fill",
                    title: "Live",
                    subtitle: "Panier",
                    tint: KardsTokens.gain
                ) {
                    showLiveBuyerCart = true
                }
            }
        }
    }

    private func studioQuickTile(icon: String, title: String, subtitle: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 32, height: 32)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(KardsTokens.text)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(KardsTokens.textSecondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .kardsCard(padding: 12, radius: 18, tint: tint.opacity(0.45))
        }
        .buttonStyle(KardsPressStyle())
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
                VStack(spacing: 10) {
                    Toggle("Hook visuel + Outro PokéPoka (sans voix)", isOn: $addHookAndOutro)
                        .font(.system(size: 14, weight: .medium))
                        .tint(KardsTokens.accent())
                    Toggle("Couper les temps morts longs", isOn: $autoCutSilences)
                        .font(.system(size: 14, weight: .medium))
                        .tint(KardsTokens.accent())
                    Toggle("Sous-titres vocaux FR (si tu parles)", isOn: $autoSubtitlesFR)
                        .font(.system(size: 14, weight: .medium))
                        .tint(KardsTokens.accent())
                }

                if addHookAndOutro {
                    VStack(spacing: 8) {
                        TextField("Hook (2 premières secondes)", text: $hookText)
                            .font(.system(size: 13))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(KardsTokens.surfaceRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                        TextField("Texte Outro", text: $outroText)
                            .font(.system(size: 13))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(KardsTokens.surfaceRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
                    }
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
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(KardsTokens.onAccent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(KardsPressStyle())
                    .disabled(store.videos.isEmpty)
                    .opacity(store.videos.isEmpty ? 0.55 : 1)
                }
            }
            .kardsCard(padding: 16, radius: 22)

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
