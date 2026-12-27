import SwiftUI
import AVFoundation
import PhotosUI
import Photos

extension InteractiveVideoEditorView {
    var bottomInteractiveDock: some View {
        VStack(spacing: 10) {
            // Scrubbable Timeline with Colored Hit Markers
            VStack(spacing: 4) {
                HStack {
                    Text(formatTimestamp(vm.currentTime))
                        .kardsFont(11, weight: .bold, design: .monospaced)
                        .foregroundStyle(KardsTokens.text)
                    Spacer()
                    Button {
                        vm.showHitsListSheet = true
                        Haptics.selection()
                    } label: {
                        KardsPill(
                            text: "\(vm.project.events.count) hit\(vm.project.events.count > 1 ? "s" : "") · \(vm.currentSnapshot.totalValueEUR.formattedEUR())",
                            tint: vm.currentSnapshot.isProfitable ? KardsTokens.gain : KardsTokens.accent()
                        )
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Liste des hits, \(vm.project.events.count) hit\(vm.project.events.count > 1 ? "s" : ""), total \(vm.currentSnapshot.totalValueEUR.formattedEUR())")
                    .accessibilityActions {
                        ForEach(vm.project.events) { ev in
                            Button("Modifier \(hitAccessibilityLabel(ev))") { editHit(ev) }
                        }
                    }
                    Spacer()
                    Text(formatTimestamp(vm.duration))
                        .kardsFont(11, weight: .medium, design: .monospaced)
                        .foregroundStyle(KardsTokens.textSecondary)
                }

                GeometryReader { geo in
                    let w = max(geo.size.width, 1)
                    let progress = vm.duration > 0 ? min(max(vm.currentTime / vm.duration, 0), 1) : 0
                    let markerXs = vm.project.events.map { markerX($0, width: w) }.sorted()

                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.10))
                            .frame(height: 8)

                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [KardsTokens.accent(.pro), KardsTokens.vinted],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: w * CGFloat(progress), height: 8)

                        // Colored markers for each placed hit
                        ForEach(vm.project.events) { ev in
                            let x = markerX(ev, width: w)
                            let reach = markerHitReach(at: x, among: markerXs)
                            let markerColor: Color = ev.tier == .maxiHit ? KardsTokens.loss : (ev.tier == .bigHit ? KardsTokens.accent(.perso) : KardsTokens.gain)
                            Button { editHit(ev) } label: {
                                Circle()
                                    .fill(markerColor)
                                    .frame(width: 12, height: 12)
                                    .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                                    .shadow(color: markerColor.opacity(0.6), radius: 4)
                                    .offset(x: (reach.left - reach.right) / 2)
                                    .frame(width: reach.left + reach.right, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .position(x: x + (reach.right - reach.left) / 2, y: 22)
                            .accessibilityLabel(hitAccessibilityLabel(ev))
                            .accessibilityHint("Place la lecture sur ce hit et ouvre son édition")
                        }

                        // Playhead
                        Capsule()
                            .fill(Color.white)
                            .frame(width: 4, height: 22)
                            .shadow(color: KardsTokens.accent(.pro).opacity(0.8), radius: 5)
                            .position(x: w * CGFloat(progress), y: 22)
                            .allowsHitTesting(false)
                    }
                    .frame(height: 44)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let ratio = min(max(value.location.x / w, 0), 1)
                                vm.seek(to: Double(ratio) * vm.duration)
                            }
                    )
                }
                .frame(height: 44)
            }

            // Transport Bar (-1s, Play/Pause, +1s, Speed, Trim, Undo)
            HStack(spacing: 6) {
                Button { vm.seekRelative(by: -1.0); Haptics.light() } label: {
                    Text("-1s")
                        .font(.caption.bold())
                        .frame(width: 44, height: 44)
                        .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .accessibilityLabel("Reculer d'une seconde")

                Button { vm.togglePlayPause(); Haptics.light() } label: {
                    Image(systemName: vm.isPlaying ? "pause.fill" : "play.fill")
                        .kardsFont(15, weight: .bold)
                        .foregroundStyle(KardsTokens.onAccent)
                        .frame(width: 50, height: 44)
                        .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .accessibilityLabel(vm.isPlaying ? "Pause" : "Lire")

                Button { vm.seekRelative(by: 1.0); Haptics.light() } label: {
                    Text("+1s")
                        .font(.caption.bold())
                        .frame(width: 44, height: 44)
                        .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .accessibilityLabel("Avancer d'une seconde")

                // Speed cycle 1× -> 1.25× -> 1.5× -> 2×
                Button {
                    let speeds = [1.0, 1.25, 1.5, 2.0]
                    let nextIdx = ((speeds.firstIndex(of: vm.project.playbackSpeed) ?? 0) + 1) % speeds.count
                    vm.project.playbackSpeed = speeds[nextIdx]
                    if vm.isPlaying { vm.player.rate = Float(vm.project.playbackSpeed) }
                    vm.project.saveToDisk()
                    Haptics.selection()
                } label: {
                    Text(String(format: "×%.2g", vm.project.playbackSpeed))
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(vm.project.playbackSpeed > 1.0 ? KardsTokens.warning : KardsTokens.text)
                        .frame(minWidth: 44, maxWidth: .infinity)
                        .frame(height: 44)
                        .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .accessibilityLabel("Vitesse de lecture")
                .accessibilityValue(String(format: "×%.2g", vm.project.playbackSpeed))

                // 1-Tap "Fin Booster" marker for ~1 min Multi-Booster Episode Splitting
                Button {
                    let t = vm.currentTime
                    vm.project.boosterEndTimestamps.append(t)
                    vm.project.boosterEndTimestamps.sort()
                    vm.project.saveToDisk()
                    Haptics.impact(.medium)
                    vm.showToast("Fin Booster #\(vm.project.boosterEndTimestamps.count) marquée à \(formatTimestamp(t))")
                } label: {
                    Image(systemName: "flag.checkered")
                        .font(.caption.bold())
                        .foregroundStyle(.black)
                        .frame(width: 44, height: 44)
                        .background(KardsTokens.accent(.pro), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .accessibilityLabel("Marquer la fin du booster")

                // Trim Start / End quick markers + Multi-Booster ~1 min Episode Splitter
                Menu {
                    Button("Découper en vidéos ~1 min (\(vm.project.boosterEndTimestamps.count) repères)") {
                        showEpisodeSplit = true
                    }
                    Divider()
                    Button("Auto-Détecter les Hits (IA Vision)") {
                        guard let url = vm.videoURL else { return }
                        vm.showToast("Analyse Vision des cartes en cours…")
                        Task {
                            let found = await VideoTimelineAutoDetector.detectSuggestedHits(in: url)
                            await MainActor.run {
                                if found.isEmpty {
                                    vm.showToast("Aucun hit détecté auto — ajoute-les en direct !")
                                } else {
                                    vm.project.events.append(contentsOf: found)
                                    vm.project.events.sort { $0.timestamp < $1.timestamp }
                                    vm.project.saveToDisk()
                                    Haptics.success()
                                    vm.showToast("\(found.count) hit(s) pré-placés sur la timeline !")
                                }
                            }
                        }
                    }
                    Divider()
                    Button("Couper DÉBUT ici (\(formatTimestamp(vm.currentTime)))") {
                        vm.project.trimStartSeconds = vm.currentTime
                        vm.project.saveToDisk()
                        vm.showToast("Début vidéo calé à \(formatTimestamp(vm.currentTime))")
                    }
                    Button("Couper FIN ici (\(formatTimestamp(vm.currentTime)))") {
                        vm.project.trimEndSeconds = vm.currentTime
                        vm.project.saveToDisk()
                        vm.showToast("Fin vidéo calée à \(formatTimestamp(vm.currentTime))")
                    }
                    Button("Réinitialiser Trim", role: .destructive) {
                        vm.project.trimStartSeconds = 0
                        vm.project.trimEndSeconds = nil
                        vm.project.saveToDisk()
                        vm.showToast("Trim réinitialisé")
                    }
                } label: {
                    Image(systemName: "scissors")
                        .font(.caption.bold())
                        .foregroundStyle((vm.project.trimStartSeconds > 0 || vm.project.trimEndSeconds != nil) ? KardsTokens.gain : KardsTokens.text)
                        .frame(width: 44, height: 44)
                        .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                    .accessibilityLabel("Découper")

                Button { vm.undoLastHit() } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.caption.bold())
                        .foregroundStyle(vm.project.events.isEmpty ? KardsTokens.textTertiary : KardsTokens.loss)
                        .frame(width: 44, height: 44)
                        .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .accessibilityLabel("Annuler le dernier hit")
                .disabled(vm.project.events.isEmpty)
            }
            .foregroundStyle(KardsTokens.text)

            // 2-Row Gauge Quick-Add Buttons (Instant tap while video plays!)
            VStack(spacing: 7) {
                HStack(spacing: 7) {
                    quickHitButton(0.5, label: "+0,50 €", tier: .normal)
                    quickHitButton(1.0, label: "+1 €", tier: .normal)
                    quickHitButton(2.0, label: "+2 €", tier: .normal)
                    quickHitButton(5.0, label: "+5 €", tier: .normal)
                }
                HStack(spacing: 7) {
                    quickHitButton(10.0, label: "+10 €", tier: .normal)
                    quickHitButton(20.0, label: "+20 €", tier: .bigHit)
                    quickHitButton(50.0, label: "+50 €", tier: .maxiHit)
                    Button {
                        customAmountText = ""
                        customCardName = ""
                        vm.openCustomHitSheet()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "plus.circle.fill")
                                .kardsFont(11)
                            Text("Perso")
                                .kardsFont(12, weight: .bold)
                        }
                        .foregroundStyle(KardsTokens.onAccent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(KardsPressStyle())
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 12)
        .background(KardsTokens.surface)
        .overlay(alignment: .top) {
            Rectangle().fill(KardsTokens.hairline).frame(height: 1)
        }
    }

    func editHit(_ ev: TimedHitEvent) {
        vm.seek(to: ev.timestamp)
        vm.editingEvent = ev
        Haptics.selection()
    }

    func markerX(_ ev: TimedHitEvent, width: CGFloat) -> CGFloat {
        let ratio = vm.duration > 0 ? min(max(ev.timestamp / vm.duration, 0), 1) : 0
        return width * CGFloat(ratio)
    }

    /// Tap zone of a marker: 22 pt on each side, shrunk to the midpoint with a closer neighbour
    /// so a tap always opens the nearest hit instead of a later one drawn on top.
    func markerHitReach(at x: CGFloat, among sortedXs: [CGFloat]) -> (left: CGFloat, right: CGFloat) {
        let half: CGFloat = 22
        let left = sortedXs.last(where: { $0 < x }).map { min(half, (x - $0) / 2) } ?? half
        let right = sortedXs.first(where: { $0 > x }).map { min(half, ($0 - x) / 2) } ?? half
        return (left, right)
    }

    func hitAccessibilityLabel(_ ev: TimedHitEvent) -> String {
        let name = ev.cardName.isEmpty ? "" : ", \(ev.cardName)"
        return "Hit \(ev.formattedDelta)\(name) à \(formatTimestamp(ev.timestamp))"
    }

    func quickHitButton(_ amount: Double, label: String, tier: HitAnimationTier) -> some View {
        Button {
            vm.addQuickHit(amountEUR: amount)
        } label: {
            Text(label)
                .kardsFont(12.5, weight: .heavy, design: .rounded)
                .monospacedDigit()
                .foregroundStyle(tier == .maxiHit ? .white : (tier == .bigHit ? KardsTokens.warning : KardsTokens.gain))
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .background {
                    if tier == .maxiHit {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(KardsTokens.accent())
                    } else if tier == .bigHit {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(KardsTokens.warning.opacity(0.14))
                    } else {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(KardsTokens.surfaceElevated)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            tier == .maxiHit ? KardsTokens.warning : (tier == .bigHit ? KardsTokens.warning.opacity(0.55) : KardsTokens.gain.opacity(0.28)),
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(KardsPressStyle())
    }

    // MARK: - Empty Picker Stage

    var emptyVideoPickerStage: some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 10) {
                    Image(systemName: "wand.and.stars")
                        .kardsFont(38)
                        .foregroundStyle(KardsTokens.accent())
                        .frame(width: 72, height: 72)
                        .background(KardsTokens.accent().opacity(0.14), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                    Text("Monteur Vidéo 9:16 · Jauge Live")
                        .font(.title3.bold())
                        .foregroundStyle(KardsTokens.text)

                    Text("Choisis une vidéo d'ouverture : appuie sur +0,50 € → +50 € pendant la lecture pour animer la jauge et afficher le pop-up +XX € au centre de l'écran.")
                        .font(.subheadline)
                        .foregroundStyle(KardsTokens.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 24)

                PhotosPicker(selection: $pickedPhotoItem, matching: .videos) {
                    Label("Importer une vidéo depuis Photos", systemImage: "photo.on.rectangle.angled")
                        .font(.headline)
                        .foregroundStyle(KardsTokens.onAccent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(KardsPressStyle())

                if !cloudStore.videos.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        KardsSection("Tes vidéos récentes", subtitle: "Bibliothèque PokéVault")
                        ForEach(cloudStore.videos.prefix(8)) { vid in
                            Button {
                                if FileManager.default.fileExists(atPath: vid.localURL.path) {
                                    vm.loadVideo(url: vid.localURL)
                                    Haptics.selection()
                                }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "film.fill")
                                        .foregroundStyle(KardsTokens.accent())
                                        .frame(width: 40, height: 40)
                                        .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(vid.title)
                                            .font(.subheadline.bold())
                                            .foregroundStyle(KardsTokens.text)
                                            .lineLimit(1)
                                        Text("Cotes \(vid.totalQuotesEUR.formattedEUR()) · Net \(vid.netProfitEUR.formattedSignedEUR())")
                                            .font(.caption)
                                            .foregroundStyle(KardsTokens.textSecondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption.bold())
                                        .foregroundStyle(KardsTokens.textSecondary)
                                }
                                .kardsCard(padding: 12, radius: 14)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(18)
        }
    }

    // MARK: - Sheets (Booster Settings, Custom Hit, Hits List, Edit Hit, Export)
}
