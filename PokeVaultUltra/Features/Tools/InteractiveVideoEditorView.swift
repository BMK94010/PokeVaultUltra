import SwiftUI
import AVFoundation
import PhotosUI
import Photos

// MARK: - Native AVPlayerLayer View (9:16 Aspect Fill)

private struct PVInteractivePlayerLayerView: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
    }

    final class PlayerContainerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }
}

// MARK: - ViewModel

@MainActor
final class InteractiveVideoEditorViewModel: ObservableObject {
    @Published var project: InteractiveVideoTimelineProject
    @Published var videoURL: URL?
    @Published var duration: Double = 0
    @Published var currentTime: Double = 0
    @Published var isPlaying: Bool = false
    @Published var showSafeZone: Bool = false
    @Published var showBoosterSettings: Bool = false
    @Published var showCustomHitSheet: Bool = false
    @Published var showHitsListSheet: Bool = false
    @Published var showExportSheet: Bool = false
    @Published var editingEvent: TimedHitEvent? = nil

    // Export state
    @Published var isExporting: Bool = false
    @Published var exportProgress: Double = 0
    @Published var exportedVideoURL: URL? = nil
    @Published var exportError: String? = nil
    @Published var toastMessage: String? = nil

    let player = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var lastObservedTime: Double = 0
    private var wasPlayingBeforeSheet: Bool = false

    init(initialVideoURL: URL? = nil, initialBoosterCost: Double = 5.50) {
        let fileName = initialVideoURL?.lastPathComponent ?? "draft_video.mp4"
        if let saved = InteractiveVideoTimelineProject.loadFromDisk(sourceVideoFileName: fileName) {
            self.project = saved
        } else {
            var p = InteractiveVideoTimelineProject(sourceVideoFileName: fileName)
            p.boosterCostEUR = initialBoosterCost
            self.project = p
        }
        if let url = initialVideoURL {
            loadVideo(url: url)
        }
    }

    var currentSnapshot: InteractiveGaugeSnapshot {
        project.snapshot(at: currentTime)
    }

    func loadVideo(url: URL) {
        cleanupObservers()
        videoURL = url
        exportedVideoURL = nil
        exportError = nil

        if project.sourceVideoFileName != url.lastPathComponent {
            if let saved = InteractiveVideoTimelineProject.loadFromDisk(sourceVideoFileName: url.lastPathComponent) {
                project = saved
            } else {
                var fresh = InteractiveVideoTimelineProject(sourceVideoFileName: url.lastPathComponent)
                fresh.boosterCostEUR = project.boosterCostEUR
                project = fresh
            }
        }

        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        isPlaying = false
        currentTime = 0
        lastObservedTime = 0

        Task {
            let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
            if let dur = try? await asset.load(.duration) {
                let sec = CMTimeGetSeconds(dur)
                if sec.isFinite && sec > 0 {
                    self.duration = sec
                }
            }
        }

        let interval = CMTime(value: 1, timescale: 30)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                guard let self else { return }
                let sec = CMTimeGetSeconds(time)
                guard sec.isFinite else { return }

                // Replay SFX automatically when playing forward past a hit marker
                if self.isPlaying && sec > self.lastObservedTime && (sec - self.lastObservedTime) < 0.25 && self.project.includeSoundEffects {
                    for ev in self.project.events where ev.customSoundEnabled {
                        if ev.timestamp > self.lastObservedTime && ev.timestamp <= sec {
                            HitSoundFXSynthesizer.shared.playPreview(for: ev.tier, volume: self.project.sfxVolume)
                        }
                    }
                }
                self.lastObservedTime = sec
                self.currentTime = sec
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.isPlaying = false
            }
        }
    }

    func cleanupObservers() {
        player.pause()
        isPlaying = false
        if let token = timeObserver {
            player.removeTimeObserver(token)
            timeObserver = nil
        }
        if let endObs = endObserver {
            NotificationCenter.default.removeObserver(endObs)
            endObserver = nil
        }
    }

    func togglePlayPause() {
        guard videoURL != nil else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            if duration > 0 && currentTime >= duration - 0.12 {
                seek(to: 0)
            }
            try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
            player.play()
            player.rate = Float(project.playbackSpeed)
            isPlaying = true
        }
    }

    func seek(to seconds: Double) {
        let clamped = min(max(seconds, 0), max(duration, 0))
        currentTime = clamped
        lastObservedTime = clamped
        let cm = CMTime(seconds: clamped, preferredTimescale: 600)
        player.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func seekRelative(by delta: Double) {
        seek(to: currentTime + delta)
    }

    func addQuickHit(amountEUR: Double, cardName: String = "") {
        guard amountEUR > 0, videoURL != nil else { return }
        let safeDur = max(duration, currentTime + 1.0)
        let clampedTime = min(max(currentTime, 0.05), max(0.05, safeDur - 0.15))
        let wasProfitable = currentSnapshot.isProfitable

        let event = TimedHitEvent(timestamp: clampedTime, amountEUR: amountEUR, cardName: cardName)
        KardsMotion.animate(KardsMotion.expressive) {
            project.events.append(event)
            project.events.sort { $0.timestamp < $1.timestamp }
            project.updatedAt = Date()
        }

        if project.includeSoundEffects {
            HitSoundFXSynthesizer.shared.playPreview(for: event.tier, volume: project.sfxVolume)
        }

        let isNowProfitable = currentSnapshot.isProfitable
        if !wasProfitable && isNowProfitable {
            Haptics.success()
        } else if event.tier == .maxiHit {
            Haptics.heavy()
        } else if event.tier == .bigHit {
            Haptics.medium()
        } else {
            Haptics.light()
        }

        project.saveToDisk()
    }

    func undoLastHit() {
        guard !project.events.isEmpty else { return }
        KardsMotion.animate(KardsMotion.snappy) {
            project.events.removeLast()
            project.updatedAt = Date()
        }
        Haptics.light()
        project.saveToDisk()
        showToast("Dernier hit annulé")
    }

    func updateEvent(_ updated: TimedHitEvent) {
        guard let idx = project.events.firstIndex(where: { $0.id == updated.id }) else { return }
        KardsMotion.animate(KardsMotion.snappy) {
            project.events[idx] = updated
            project.events.sort { $0.timestamp < $1.timestamp }
            project.updatedAt = Date()
        }
        project.saveToDisk()
    }

    func deleteEvent(_ event: TimedHitEvent) {
        KardsMotion.animate(KardsMotion.snappy) {
            project.events.removeAll { $0.id == event.id }
            project.updatedAt = Date()
        }
        project.saveToDisk()
    }

    func openCustomHitSheet() {
        wasPlayingBeforeSheet = isPlaying
        if isPlaying {
            player.pause()
            isPlaying = false
        }
        showCustomHitSheet = true
    }

    func closeCustomHitSheet(resumeIfNeeded: Bool) {
        showCustomHitSheet = false
        if resumeIfNeeded && wasPlayingBeforeSheet {
            player.play()
            isPlaying = true
        }
        wasPlayingBeforeSheet = false
    }

    func runExport() {
        guard let sourceURL = videoURL, !isExporting else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
        }
        isExporting = true
        exportProgress = 0.02
        exportError = nil
        exportedVideoURL = nil

        let projSnapshot = project
        Task {
            do {
                let outURL = try await InteractiveGaugeVideoExporter.export(
                    sourceURL: sourceURL,
                    project: projSnapshot
                ) { [weak self] progress in
                    self?.exportProgress = progress
                }

                // Import into Cloud Library & Photos
                var overlayState = OBSLiveOverlayState()
                overlayState.boosterTitle = projSnapshot.boosterTitle
                overlayState.boosterStartPriceEUR = projSnapshot.boosterCostEUR
                overlayState.hits = projSnapshot.events.map {
                    OBSLiveHit(
                        id: $0.id,
                        cardName: $0.cardName.isEmpty ? "Hit \($0.formattedDelta)" : $0.cardName,
                        setName: projSnapshot.boosterTitle,
                        quoteEUR: $0.amountEUR,
                        timestamp: Date()
                    )
                }
                _ = SocialVideoCloudStore.shared.importVideo(from: outURL, state: overlayState, isEditedWithAI: true)
                saveToPhotosLibrary(url: outURL)

                self.exportedVideoURL = outURL
                self.isExporting = false
                Haptics.success()
                self.showToast("MP4 1080×1920 enregistré dans Photos & Cloud !")
            } catch {
                self.exportError = error.localizedDescription
                self.isExporting = false
                Haptics.error()
            }
        }
    }

    private func saveToPhotosLibrary(url: URL) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }
        }
    }

    func showToast(_ message: String) {
        KardsMotion.animate(KardsMotion.snappy) {
            toastMessage = message
        }
        Task {
            try? await Task.sleep(nanoseconds: 2_300_000_000)
            await MainActor.run {
                if self.toastMessage == message {
                    KardsMotion.animate(KardsMotion.snappy) { self.toastMessage = nil }
                }
            }
        }
    }
}

// MARK: - Main Interactive 9:16 Video Editor View

struct InteractiveVideoEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var cloudStore = SocialVideoCloudStore.shared
    @StateObject private var vm: InteractiveVideoEditorViewModel
    @State private var pickedPhotoItem: PhotosPickerItem? = nil

    // Custom hit form
    @State private var customAmountText: String = ""
    @State private var customCardName: String = ""
    @State private var shareURL: ShareableURL? = nil
    @State private var showEpisodeSplit: Bool = false
    @State private var showSafeZones: Bool = false

    init(initialVideoURL: URL? = nil, initialBoosterCost: Double = 5.50) {
        _vm = StateObject(wrappedValue: InteractiveVideoEditorViewModel(
            initialVideoURL: initialVideoURL,
            initialBoosterCost: initialBoosterCost
        ))
    }

    var body: some View {
        ZStack {
            KardsTokens.canvas.ignoresSafeArea()

            VStack(spacing: 0) {
                topToolbar

                if vm.videoURL != nil {
                    ZStack(alignment: .topLeading) {
                        videoPreviewStage
                        if showSafeZones {
                            tiktokShortsSafeZonesOverlay
                        }
                        Button {
                            KardsMotion.animate(KardsMotion.snappy) { showSafeZones.toggle() }
                            Haptics.selection()
                        } label: {
                            Label(showSafeZones ? "Zones ON" : "Zones TikTok", systemImage: "viewfinder")
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(showSafeZones ? KardsTokens.info.opacity(0.88) : Color.black.opacity(0.62), in: Capsule())
                        }
                        .padding(10)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)

                    bottomInteractiveDock
                } else {
                    emptyVideoPickerStage
                }
            }

            if let toast = vm.toastMessage {
                VStack {
                    Text(toast)
                        .font(.caption.bold())
                        .foregroundStyle(KardsTokens.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(KardsTokens.gain.opacity(0.95), in: Capsule())
                        .shadow(radius: 10)
                        .padding(.top, 56)
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .onDisappear {
            vm.cleanupObservers()
        }
        .onChange(of: pickedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task { await loadPickedPhotoVideo(newItem) }
        }
        .sheet(isPresented: $vm.showBoosterSettings) { boosterSettingsSheet }
        .sheet(isPresented: $vm.showCustomHitSheet) { customHitSheet }
        .sheet(isPresented: $vm.showHitsListSheet) { hitsListSheet }
        .sheet(isPresented: $vm.showExportSheet) { exportSheet }
        .sheet(item: $vm.editingEvent) { ev in editSingleHitSheet(event: ev) }
        .sheet(item: $shareURL) { item in ShareSheet(activityItems: [item.url]) }
        .sheet(isPresented: $showEpisodeSplit) {
            if let url = vm.videoURL {
                MultiBoosterEpisodeSplitSheet(
                    sourceVideoURL: url,
                    totalDurationSeconds: vm.duration,
                    project: $vm.project
                )
            }
        }
    }

    // MARK: - 1. Top Toolbar

    private var tiktokShortsSafeZonesOverlay: some View {
        ZStack {
            // Right column: Like / Comment / Share dead zone
            HStack {
                Spacer()
                VStack(spacing: 14) {
                    Spacer()
                    ForEach(["heart.fill", "bubble.right.fill", "arrowshape.turn.up.right.fill"], id: \.self) { ic in
                        Image(systemName: ic)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                            .frame(width: 30, height: 30)
                            .background(KardsTokens.loss.opacity(0.32), in: Circle())
                    }
                }
                .padding(.trailing, 10)
                .padding(.bottom, 84)
            }
            // Bottom caption dead zone
            VStack {
                Spacer()
                Rectangle()
                    .fill(KardsTokens.loss.opacity(0.24))
                    .frame(height: 76)
                    .overlay(
                        Text("ZONE DESCRIPTION TIKTOK / SHORTS")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.8))
                    )
            }
        }
        .allowsHitTesting(false)
    }

    private var topToolbar: some View {
        HStack(spacing: 10) {
            Button {
                vm.cleanupObservers()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(KardsTokens.text)
                    .frame(width: 34, height: 34)
                    .background(KardsTokens.surface, in: Circle())
                    .overlay(Circle().strokeBorder(KardsTokens.hairline, lineWidth: 1))
            }
            .accessibilityLabel("Fermer")

            Button {
                vm.showBoosterSettings = true
                Haptics.selection()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "shippingbox.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(KardsTokens.warning)
                    Text(vm.project.boostersCount > 1
                         ? "B\(vm.project.currentBoosterIndex)/\(vm.project.boostersCount) · \(vm.project.boosterTitle)"
                         : vm.project.boosterTitle)
                        .font(.system(size: 11.5, weight: .bold))
                        .lineLimit(1)
                    Text("· \(formatEUR(vm.project.totalBoosterCostEUR))")
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(KardsTokens.warning)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(KardsTokens.textSecondary)
                }
                .foregroundStyle(KardsTokens.text)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(KardsTokens.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(KardsTokens.hairline, lineWidth: 1))
            }

            Spacer()

            Button {
                KardsMotion.animate(KardsMotion.snappy) { vm.showSafeZone.toggle() }
                Haptics.selection()
            } label: {
                Image(systemName: vm.showSafeZone ? "viewfinder.circle.fill" : "viewfinder.circle")
                    .font(.system(size: 18))
                    .foregroundStyle(vm.showSafeZone ? KardsTokens.accent() : KardsTokens.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(KardsTokens.surface, in: Circle())
            }

            Button {
                vm.showExportSheet = true
                Haptics.medium()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "square.and.arrow.up.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text("Exporter")
                        .font(.system(size: 12, weight: .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 13)
                .padding(.vertical, 8)
                .background(
                    vm.videoURL == nil ? KardsTokens.textSecondary.opacity(0.4) : KardsTokens.gain,
                    in: Capsule()
                )
            }
            .disabled(vm.videoURL == nil)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    // MARK: - 2. 9:16 Video Preview Stage with WYSIWYG Gauge & Central +XX € Animations

    private var videoPreviewStage: some View {
        GeometryReader { geo in
            let availH = max(geo.size.height, 100)
            let availW = max(geo.size.width, 100)
            let stageW = min(availW, availH * (9.0 / 16.0))
            let stageH = stageW * (16.0 / 9.0)
            let snap = vm.currentSnapshot

            ZStack {
                PVInteractivePlayerLayerView(player: vm.player)
                    .frame(width: stageW, height: stageH)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        vm.togglePlayPause()
                    }

                // Hook Preview (0..2.6s)
                if vm.project.showHookOverlay && vm.currentTime <= 2.6 && !vm.project.hookText.isEmpty {
                    VStack {
                        HStack {
                            Text(vm.project.hookText)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(Color.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .frame(maxWidth: stageW * 0.54, alignment: .leading)
                            Spacer()
                        }
                        .padding(.top, stageH * 0.065)
                        .padding(.leading, 8)
                        Spacer()
                    }
                    .frame(width: stageW, height: stageH)
                    .allowsHitTesting(false)
                }

                // Top-Right WYSIWYG Profitability Gauge HUD
                if vm.project.showGaugeOverlay {
                    VStack {
                        HStack {
                            Spacer()
                            wysiwygGaugeHUD(snapshot: snap, stageWidth: stageW)
                                .padding(.top, stageH * 0.065)
                                .padding(.trailing, 8)
                        }
                        Spacer()
                    }
                    .frame(width: stageW, height: stageH)
                    .allowsHitTesting(false)
                }

                // Center WYSIWYG +XX,XX € Animated Popups
                if vm.project.showCentralPopups {
                    ZStack {
                        ForEach(snap.activePopups) { event in
                            let elapsed = max(0, vm.currentTime - event.timestamp)
                            let slotY = InteractiveVideoTimelineProject.popupSlotOffsetY(
                                for: event,
                                in: vm.project.events,
                                step: 44
                            )
                            centralPopupPreview(event: event, elapsed: elapsed)
                                .offset(y: -slotY)
                        }
                    }
                    .frame(width: stageW, height: stageH)
                    .allowsHitTesting(false)
                }

                // Optional TikTok/Shorts Safe Zone Guide
                if vm.showSafeZone {
                    VStack(spacing: 0) {
                        Rectangle().fill(KardsTokens.loss.opacity(0.14)).frame(height: stageH * 0.065)
                        Spacer()
                        HStack {
                            Spacer()
                            Rectangle().fill(KardsTokens.loss.opacity(0.14)).frame(width: stageW * 0.16, height: stageH * 0.34)
                        }
                        Rectangle().fill(KardsTokens.loss.opacity(0.14)).frame(height: stageH * 0.19)
                    }
                    .frame(width: stageW, height: stageH)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .allowsHitTesting(false)
                }

                // Play indicator overlay when paused
                if !vm.isPlaying {
                    Image(systemName: "play.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(width: 56, height: 56)
                        .background(.ultraThinMaterial, in: Circle())
                        .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func wysiwygGaugeHUD(snapshot: InteractiveGaugeSnapshot, stageWidth: CGFloat) -> some View {
        let hudW = max(116, stageWidth * 0.36)
        let barColor: Color = snapshot.isProfitable
            ? KardsTokens.gain
            : (snapshot.progressRatio >= 0.5 ? KardsTokens.warning : KardsTokens.loss)
        let theme = vm.project.hudTheme
        let bgFill: Color = switch theme {
        case .pokepoka: Color(red: 0.05, green: 0.06, blue: 0.11).opacity(0.88)
        case .goldVIP: Color(red: 0.11, green: 0.08, blue: 0.03).opacity(0.90)
        case .cyberNeon: Color(red: 0.04, green: 0.05, blue: 0.15).opacity(0.90)
        case .minimalApple: Color(red: 0.07, green: 0.08, blue: 0.10).opacity(0.84)
        }
        let borderColor: Color = snapshot.isProfitable
            ? KardsTokens.gain.opacity(0.8)
            : (theme == .goldVIP ? KardsTokens.warning.opacity(0.8)
               : (theme == .cyberNeon ? KardsTokens.info.opacity(0.8)
                  : (theme == .pokepoka ? KardsTokens.loss.opacity(0.65) : Color.white.opacity(0.18))))
        let headerTitle = (vm.project.boostersCount > 1
            ? "B\(vm.project.currentBoosterIndex)/\(vm.project.boostersCount) · "
            : "") + vm.project.boosterTitle

        return VStack(alignment: .leading, spacing: 4) {
            Text(headerTitle.uppercased())
                .font(.system(size: 7.2, weight: .black))
                .tracking(0.4)
                .foregroundStyle(theme == .goldVIP ? KardsTokens.warning : (theme == .cyberNeon ? KardsTokens.info : KardsTokens.textSecondary))
                .lineLimit(1)

            Text(formatEUR(snapshot.totalValueEUR))
                .font(.system(size: 16, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(snapshot.isProfitable ? KardsTokens.gain : .white)

            Text((snapshot.isProfitable ? "RENTABLE " : "Net ") + formatSignedEUR(snapshot.netResultEUR))
                .font(.system(size: 8.5, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(snapshot.isProfitable ? KardsTokens.gain : KardsTokens.loss)
                .lineLimit(1)

            GeometryReader { barGeo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.14))
                    Capsule()
                        .fill(barColor)
                        .frame(width: barGeo.size.width * CGFloat(snapshot.progressRatio))
                        .kardsAnimation(KardsMotion.expressive, value: snapshot.progressRatio)
                }
            }
            .frame(height: 6)

            if !snapshot.recentHits.isEmpty {
                VStack(alignment: .leading, spacing: 1.5) {
                    ForEach(snapshot.recentHits.prefix(3)) { hit in
                        Text("\(hit.formattedDelta) \(hit.cardName)")
                            .font(.system(size: 7.5, weight: .semibold))
                            .foregroundStyle(hit.tier == .maxiHit ? KardsTokens.warning : .white.opacity(0.85))
                            .lineLimit(1)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(8)
        .frame(width: hudW, alignment: .leading)
        .background(bgFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(borderColor, lineWidth: 1.2)
        )
    }

    private func centralPopupPreview(event: TimedHitEvent, elapsed: Double) -> some View {
        let p = min(max(elapsed / event.popupDuration, 0), 1)
        let opacity: Double = p < 0.12 ? (p / 0.12) : (p > 0.78 ? max(0, (1.0 - p) / 0.22) : 1.0)
        let scale: CGFloat = p < 0.14 ? (0.45 + CGFloat(p / 0.14) * 0.72) : (p < 0.28 ? (1.17 - CGFloat((p - 0.14) / 0.14) * 0.17) : 1.0)
        let riseY: CGFloat = -CGFloat(p) * 26

        let tier = event.tier
        return ZStack {
            if tier == .bigHit || tier == .maxiHit {
                Circle()
                    .stroke(tier == .maxiHit ? KardsTokens.warning : KardsTokens.warning, lineWidth: tier == .maxiHit ? 3 : 2)
                    .frame(width: 96, height: 96)
                    .scaleEffect(0.6 + CGFloat(min(p * 2.4, 1.5)))
                    .opacity(max(0, 0.85 - p * 1.9))
            }

            VStack(spacing: 2) {
                if tier != .normal {
                    Text(tier == .maxiHit ? "✦ MAXI HIT ✦" : "★ GROS HIT ★")
                        .font(.system(size: 9, weight: .black))
                        .tracking(1.2)
                        .foregroundStyle(Color(red: 0.99, green: 0.92, blue: 0.54))
                }
                Text(event.formattedDelta)
                    .font(.system(size: tier == .maxiHit ? 30 : (tier == .bigHit ? 26 : 22), weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(tier == .normal ? KardsTokens.gain : .white)
                if !event.cardName.isEmpty {
                    Text(event.cardName)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, tier == .maxiHit ? 22 : 16)
            .padding(.vertical, tier == .normal ? 9 : 12)
            .background {
                if tier == .maxiHit {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(KardsTokens.accent())
                } else if tier == .bigHit {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.20, green: 0.14, blue: 0.03), Color(red: 0.36, green: 0.24, blue: 0.05)], startPoint: .topLeading, endPoint: .bottomTrailing))
                } else {
                    Capsule()
                        .fill(Color(red: 0.05, green: 0.07, blue: 0.12).opacity(0.92))
                }
            }
            .overlay {
                if tier == .normal {
                    Capsule().strokeBorder(KardsTokens.gain.opacity(0.9), lineWidth: 1.5)
                } else {
                    RoundedRectangle(cornerRadius: tier == .maxiHit ? 16 : 15, style: .continuous)
                        .strokeBorder(KardsTokens.warning, lineWidth: tier == .maxiHit ? 2.2 : 1.8)
                }
            }
            .shadow(color: (tier == .normal ? KardsTokens.gain : KardsTokens.warning).opacity(0.55), radius: 14)
        }
        .scaleEffect(scale)
        .offset(y: riseY)
        .opacity(opacity)
    }

    // MARK: - 3. Bottom Interactive Timeline & Gauge Buttons Dock

    private var bottomInteractiveDock: some View {
        VStack(spacing: 10) {
            // Scrubbable Timeline with Colored Hit Markers
            VStack(spacing: 4) {
                HStack {
                    Text(formatTimestamp(vm.currentTime))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(KardsTokens.text)
                    Spacer()
                    Button {
                        vm.showHitsListSheet = true
                        Haptics.selection()
                    } label: {
                        KardsPill(
                            text: "\(vm.project.events.count) hit\(vm.project.events.count > 1 ? "s" : "") · \(formatEUR(vm.currentSnapshot.totalValueEUR))",
                            tint: vm.currentSnapshot.isProfitable ? KardsTokens.gain : KardsTokens.accent()
                        )
                    }
                    Spacer()
                    Text(formatTimestamp(vm.duration))
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(KardsTokens.textSecondary)
                }

                GeometryReader { geo in
                    let w = max(geo.size.width, 1)
                    let progress = vm.duration > 0 ? min(max(vm.currentTime / vm.duration, 0), 1) : 0

                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(KardsTokens.surfaceElevated)
                            .frame(height: 8)

                        Capsule()
                            .fill(KardsTokens.accent())
                            .frame(width: w * CGFloat(progress), height: 8)

                        // Colored markers for each placed hit
                        ForEach(vm.project.events) { ev in
                            let xRatio = vm.duration > 0 ? min(max(ev.timestamp / vm.duration, 0), 1) : 0
                            let markerColor: Color = ev.tier == .maxiHit ? KardsTokens.loss : (ev.tier == .bigHit ? KardsTokens.warning : KardsTokens.gain)
                            Circle()
                                .fill(markerColor)
                                .frame(width: 11, height: 11)
                                .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
                                .position(x: w * CGFloat(xRatio), y: 12)
                                .onTapGesture {
                                    vm.seek(to: ev.timestamp)
                                    vm.editingEvent = ev
                                    Haptics.selection()
                                }
                        }

                        // Playhead
                        Circle()
                            .fill(Color.white)
                            .frame(width: 16, height: 16)
                            .shadow(color: .black.opacity(0.4), radius: 3)
                            .position(x: w * CGFloat(progress), y: 12)
                    }
                    .frame(height: 24)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let ratio = min(max(value.location.x / w, 0), 1)
                                vm.seek(to: Double(ratio) * vm.duration)
                            }
                    )
                }
                .frame(height: 24)
            }

            // Transport Bar (-1s, Play/Pause, +1s, Speed, Trim, Undo)
            HStack(spacing: 7) {
                Button { vm.seekRelative(by: -1.0); Haptics.light() } label: {
                    Text("-1s")
                        .font(.caption.bold())
                        .frame(width: 40, height: 34)
                        .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                Button { vm.togglePlayPause(); Haptics.light() } label: {
                    Image(systemName: vm.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(KardsTokens.onAccent)
                        .frame(width: 50, height: 34)
                        .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }

                Button { vm.seekRelative(by: 1.0); Haptics.light() } label: {
                    Text("+1s")
                        .font(.caption.bold())
                        .frame(width: 40, height: 34)
                        .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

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
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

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
                        .frame(width: 38, height: 34)
                        .background(KardsTokens.accent(.pro), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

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
                        .frame(width: 38, height: 34)
                        .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                    .accessibilityLabel("Découper")

                Button { vm.undoLastHit() } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.caption.bold())
                        .foregroundStyle(vm.project.events.isEmpty ? KardsTokens.textTertiary : KardsTokens.loss)
                        .frame(width: 38, height: 34)
                        .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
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
                                .font(.system(size: 11))
                            Text("Perso")
                                .font(.system(size: 12, weight: .bold))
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

    private func quickHitButton(_ amount: Double, label: String, tier: HitAnimationTier) -> some View {
        Button {
            vm.addQuickHit(amountEUR: amount)
        } label: {
            Text(label)
                .font(.system(size: 12.5, weight: .heavy, design: .rounded))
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

    private var emptyVideoPickerStage: some View {
        ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 10) {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 38))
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
                                        Text("Cotes \(formatEUR(vid.totalQuotesEUR)) · Net \(formatSignedEUR(vid.netProfitEUR))")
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

    private var boosterSettingsSheet: some View {
        NavigationStack {
            Form {
                Group {
                Section("Changer le Booster Ouvert (Catalogue FR / KR)") {
                    TextField("Nom du booster (ex : 151 FR, Terastal KR…)", text: $vm.project.boosterTitle)
                        .font(.subheadline.bold())

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(BoosterPreset.catalog) { preset in
                                Button {
                                    vm.project.applyBoosterPreset(preset)
                                    Haptics.selection()
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(preset.languageTag)
                                            .font(.system(size: 9, weight: .black))
                                            .foregroundStyle(preset.languageTag == "KR" ? KardsTokens.warning : KardsTokens.accent())
                                        Text(preset.name)
                                            .font(.caption.bold())
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Text(formatEUR(preset.defaultPriceEUR))
                                            .font(.caption2.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(
                                        vm.project.boosterTitle == preset.name
                                            ? KardsTokens.accent().opacity(0.18)
                                            : Color.secondary.opacity(0.12),
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Coût & Mode Multi-Boosters") {
                    HStack {
                        Text("Prix unitaire (€)")
                        Spacer()
                        TextField("5,50", value: $vm.project.boosterCostEUR, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    Stepper("Nombre de boosters : \(vm.project.boostersCount)", value: $vm.project.boostersCount, in: 1...36)
                    if vm.project.boostersCount > 1 {
                        Stepper("Booster en cours : \(vm.project.currentBoosterIndex) / \(vm.project.boostersCount)", value: $vm.project.currentBoosterIndex, in: 1...vm.project.boostersCount)
                    }
                    HStack {
                        Text("Coût total seuil jauge")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(formatEUR(vm.project.totalBoosterCostEUR))
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(KardsTokens.warning)
                    }
                }

                Section("Thème Visuel de la Jauge (1 Tap)") {
                    Picker("Style HUD", selection: $vm.project.hudTheme) {
                        ForEach(GaugeHUDTheme.allCases) { theme in
                            Text(theme.rawValue).tag(theme)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Section("Textes Visuels ASMR (Sans Voix)") {
                    Toggle("Hook visuel 3s", isOn: $vm.project.showHookOverlay)
                    if vm.project.showHookOverlay {
                        TextField("Texte du Hook", text: $vm.project.hookText)
                    }
                    Toggle("Outro pokepoka.com", isOn: $vm.project.showOutroOverlay)
                    if vm.project.showOutroOverlay {
                        TextField("Texte Outro", text: $vm.project.outroText)
                    }
                }

                Section("Overlays & Audio") {
                    Toggle("Jauge Rentabilité haut-droite", isOn: $vm.project.showGaugeOverlay)
                    Toggle("Animation centrale +XX €", isOn: $vm.project.showCentralPopups)
                    Toggle("Sons « gling » & Maxi Hit (> 50 €)", isOn: $vm.project.includeSoundEffects)
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Habillage vidéo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") {
                        vm.project.saveToDisk()
                        vm.showBoosterSettings = false
                    }
                }
            }
        }
        .presentationDetents([.large])
    }

    private var customHitSheet: some View {
        NavigationStack {
            Form {
                Group {
                Section("Ajouter un hit à \(formatTimestamp(vm.currentTime))") {
                    TextField("Montant en € (ex : 14,50)", text: $customAmountText)
                        .keyboardType(.decimalPad)
                        .font(.title3.bold())

                    TextField("Nom de carte (optionnel)", text: $customCardName)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(["Holo", "Reverse", "EX", "AR", "Full Art", "SIR", "Gold"], id: \.self) { tag in
                                Button(tag) {
                                    customCardName = tag
                                    Haptics.selection()
                                }
                                .buttonStyle(KardsQuietStyle())
                            }
                        }
                    }
                }

                Section {
                    Button {
                        let parsed = Double(customAmountText.replacingOccurrences(of: ",", with: ".")) ?? 0
                        if parsed > 0 {
                            vm.addQuickHit(amountEUR: parsed, cardName: customCardName.trimmingCharacters(in: .whitespaces))
                            vm.closeCustomHitSheet(resumeIfNeeded: true)
                        }
                    } label: {
                        Text("Ajouter à la jauge")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .disabled((Double(customAmountText.replacingOccurrences(of: ",", with: ".")) ?? 0) <= 0)
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Montant libre")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { vm.closeCustomHitSheet(resumeIfNeeded: true) }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var hitsListSheet: some View {
        NavigationStack {
            List {
                Group {
                if vm.project.events.isEmpty {
                    Text("Aucun hit posé. Lance la lecture et appuie sur les boutons +0,50 € → +50 € au moment de chaque carte !")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(vm.project.events) { ev in
                        HStack {
                            Text(formatTimestamp(ev.timestamp))
                                .font(.caption.monospaced())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(KardsTokens.surfaceElevated, in: Capsule())

                            VStack(alignment: .leading) {
                                Text(ev.formattedDelta)
                                    .font(.headline.monospacedDigit())
                                    .foregroundStyle(ev.tier == .maxiHit ? KardsTokens.loss : (ev.tier == .bigHit ? KardsTokens.warning : KardsTokens.gain))
                                if !ev.cardName.isEmpty {
                                    Text(ev.cardName).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Button("Modifier") {
                                vm.showHitsListSheet = false
                                vm.editingEvent = ev
                            }
                            .buttonStyle(KardsQuietStyle())
                        }
                    }
                    .onDelete { offsets in
                        for i in offsets {
                            let ev = vm.project.events[i]
                            vm.deleteEvent(ev)
                        }
                    }
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Hits sur la timeline (\(vm.project.events.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { vm.showHitsListSheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func editSingleHitSheet(event: TimedHitEvent) -> some View {
        EditSingleHitView(event: event, duration: vm.duration) { updated in
            vm.updateEvent(updated)
            vm.seek(to: updated.timestamp)
            vm.editingEvent = nil
        } onDelete: {
            vm.deleteEvent(event)
            vm.editingEvent = nil
        }
    }

    private var exportSheet: some View {
        NavigationStack {
            VStack(spacing: 18) {
                let finalSnap = vm.project.snapshot(at: vm.duration > 0 ? vm.duration : 999)

                VStack(spacing: 8) {
                    HStack {
                        KardsStatTile(label: "Total Cotes", value: formatEUR(finalSnap.totalValueEUR), tint: KardsTokens.accent())
                        KardsStatTile(
                            label: "Bilan Net",
                            value: formatSignedEUR(finalSnap.netResultEUR),
                            tint: finalSnap.isProfitable ? KardsTokens.gain : KardsTokens.loss
                        )
                    }
                    Text("\(vm.project.events.count) animations centrales +XX € · Sons ASMR + gling/Maxi Hit · MP4 1080×1920")
                        .font(.caption)
                        .foregroundStyle(KardsTokens.textSecondary)
                }

                if vm.isExporting {
                    VStack(spacing: 10) {
                        ProgressView(value: vm.exportProgress)
                            .tint(KardsTokens.gain)
                        Text("Rendu MP4 1080×1920 en cours… \(Int(vm.exportProgress * 100)) %")
                            .font(.subheadline.bold())
                            .monospacedDigit()
                    }
                    .kardsCard()
                } else if let outURL = vm.exportedVideoURL {
                    VStack(spacing: 12) {
                        Label("Vidéo finale prête & enregistrée !", systemImage: "checkmark.circle.fill")
                            .font(.headline)
                            .foregroundStyle(KardsTokens.gain)

                        HStack(spacing: 10) {
                            Button {
                                if let saved = cloudStore.videos.first(where: { $0.localURL == outURL }) {
                                    Task {
                                        let msg = await SocialPublisherService.publish(video: saved, platform: .tiktok)
                                        vm.showToast(msg)
                                    }
                                } else {
                                    shareURL = ShareableURL(url: outURL)
                                }
                            } label: {
                                Label("TikTok", systemImage: "music.note")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color.black, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }

                            Button {
                                if let saved = cloudStore.videos.first(where: { $0.localURL == outURL }) {
                                    Task {
                                        let msg = await SocialPublisherService.publish(video: saved, platform: .youtubeShorts)
                                        vm.showToast(msg)
                                    }
                                } else {
                                    shareURL = ShareableURL(url: outURL)
                                }
                            } label: {
                                Label("Shorts", systemImage: "play.rectangle.fill")
                                    .font(.subheadline.bold())
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(KardsTokens.loss, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }

                        Button {
                            shareURL = ShareableURL(url: outURL)
                        } label: {
                            Label("Partager / Enregistrer Fichiers", systemImage: "square.and.arrow.up")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                    .kardsCard()
                } else {
                    if let err = vm.exportError {
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(KardsTokens.loss)
                    }

                    Button {
                        vm.runExport()
                    } label: {
                        Label("Exporter MP4 1080×1920", systemImage: "sparkles")
                            .font(.headline)
                            .foregroundStyle(KardsTokens.onAccent)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(KardsTokens.gain, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(KardsPressStyle())
                }

                Spacer()
            }
            .padding(16)
            .background(KardsTokens.canvas.ignoresSafeArea())
            .navigationTitle("Exporter la vidéo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { vm.showExportSheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: - Helpers

    private func loadPickedPhotoVideo(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        let importsDir = SocialVideoCloudStore.videosDirectory.appendingPathComponent("imports", isDirectory: true)
        try? FileManager.default.createDirectory(at: importsDir, withIntermediateDirectories: true)
        let dest = importsDir.appendingPathComponent("import_\(UUID().uuidString.prefix(8)).mp4")
        do {
            try data.write(to: dest, options: .atomic)
            await MainActor.run {
                vm.loadVideo(url: dest)
                vm.showToast("Vidéo importée — prête pour la jauge !")
            }
        } catch {
            await MainActor.run {
                vm.showToast("Erreur import vidéo")
            }
        }
    }

    private func formatEUR(_ val: Double) -> String {
        String(format: "%.2f €", val).replacingOccurrences(of: ".", with: ",")
    }

    private func formatSignedEUR(_ val: Double) -> String {
        String(format: "%+.2f €", val).replacingOccurrences(of: ".", with: ",")
    }

    private func formatTimestamp(_ sec: Double) -> String {
        let s = max(0, sec)
        let mins = Int(s) / 60
        let rem = s - Double(mins * 60)
        return String(format: "%02d:%04.1f", mins, rem)
    }
}

// MARK: - Single Hit Fine-Tuning Sheet (-0.2s / +0.2s)

private struct EditSingleHitView: View {
    @State private var timestamp: Double
    @State private var amountText: String
    @State private var cardName: String
    let eventId: UUID
    let duration: Double
    let onSave: (TimedHitEvent) -> Void
    let onDelete: () -> Void

    init(event: TimedHitEvent, duration: Double, onSave: @escaping (TimedHitEvent) -> Void, onDelete: @escaping () -> Void) {
        self.eventId = event.id
        self.duration = duration
        self.onSave = onSave
        self.onDelete = onDelete
        _timestamp = State(initialValue: event.timestamp)
        _amountText = State(initialValue: String(format: "%.2f", event.amountEUR).replacingOccurrences(of: ".", with: ","))
        _cardName = State(initialValue: event.cardName)
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section("Calage précis sur la vidéo") {
                    HStack {
                        Button("-0,2 s") { timestamp = max(0.05, timestamp - 0.2) }
                            .buttonStyle(KardsQuietStyle())
                        Spacer()
                        Text(String(format: "%.1f s", timestamp))
                            .font(.headline.monospacedDigit())
                        Spacer()
                        Button("+0,2 s") { timestamp = min(max(duration - 0.1, 0.1), timestamp + 0.2) }
                            .buttonStyle(KardsQuietStyle())
                    }
                }
                Section("Montant & Carte") {
                    TextField("Montant (€)", text: $amountText)
                        .keyboardType(.decimalPad)
                    TextField("Nom de carte", text: $cardName)
                }
                Section {
                    Button("Supprimer ce hit", role: .destructive) {
                        onDelete()
                    }
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Ajuster le hit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        let amt = Double(amountText.replacingOccurrences(of: ",", with: ".")) ?? 1.0
                        onSave(TimedHitEvent(id: eventId, timestamp: timestamp, amountEUR: max(0.01, amt), cardName: cardName))
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
