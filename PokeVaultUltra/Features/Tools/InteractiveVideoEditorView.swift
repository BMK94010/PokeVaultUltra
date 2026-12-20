import SwiftUI
import AVFoundation
import PhotosUI
import Photos

struct PVInteractivePlayerLayerView: UIViewRepresentable {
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
