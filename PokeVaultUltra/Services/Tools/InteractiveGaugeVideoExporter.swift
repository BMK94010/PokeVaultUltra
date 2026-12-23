import Foundation
import AVFoundation
import UIKit
import QuartzCore

// MARK: - Interactive 9:16 Gauge & Central +XX € Popup Video Exporter (v7.0)

enum InteractiveVideoExportError: LocalizedError {
    case missingVideoTrack
    case invalidDuration
    case cannotCreateExportSession
    case exportFailed(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .missingVideoTrack: return "Aucune piste vidéo trouvée dans le fichier sélectionné."
        case .invalidDuration: return "Durée vidéo invalide."
        case .cannotCreateExportSession: return "Impossible d'initialiser l'exporteur MP4 iOS."
        case .exportFailed(let msg): return "Échec de l'export vidéo : \(msg)"
        case .cancelled: return "Export annulé."
        }
    }
}

final class InteractiveGaugeVideoExporter {
    static let renderSize = CGSize(width: 1080, height: 1920)

    /// Computes exact portrait 1080x1920 aspectFill transform regardless of iPhone rotation
    nonisolated static func aspectFillPortraitTransform(
        naturalSize: CGSize,
        preferredTransform: CGAffineTransform,
        renderSize: CGSize = InteractiveGaugeVideoExporter.renderSize
    ) -> CGAffineTransform {
        let transformedRect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
        let displayWidth = abs(transformedRect.width)
        let displayHeight = abs(transformedRect.height)
        guard displayWidth > 0, displayHeight > 0 else { return preferredTransform }

        let normalizeOrigin = CGAffineTransform(
            translationX: -transformedRect.minX,
            y: -transformedRect.minY
        )
        let scale = max(renderSize.width / displayWidth, renderSize.height / displayHeight)
        let scaledWidth = displayWidth * scale
        let scaledHeight = displayHeight * scale
        let tx = (renderSize.width - scaledWidth) / 2.0
        let ty = (renderSize.height - scaledHeight) / 2.0

        let scaleAndCenter = CGAffineTransform(scaleX: scale, y: scale)
            .concatenating(CGAffineTransform(translationX: tx, y: ty))

        return preferredTransform
            .concatenating(normalizeOrigin)
            .concatenating(scaleAndCenter)
    }

    static func export(
        sourceURL: URL,
        project: InteractiveVideoTimelineProject,
        onProgress: @escaping @MainActor (Double) -> Void
    ) async throws -> URL {
        let backgroundTask = await MainActor.run { UIApplication.shared.beginBackgroundTask(withName: "kards.video.export") }
        defer { Task { @MainActor in UIApplication.shared.endBackgroundTask(backgroundTask) } }
        let asset = AVURLAsset(url: sourceURL, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let durationTime = try await asset.load(.duration)
        let rawDurationSec = CMTimeGetSeconds(durationTime)
        guard rawDurationSec.isFinite && rawDurationSec > 0.2 else {
            throw InteractiveVideoExportError.invalidDuration
        }

        // Trim Start / End & Speed Scaling (v7.1)
        let trimStart = min(max(0, project.trimStartSeconds), max(0, rawDurationSec - 0.3))
        let requestedEnd = project.trimEndSeconds ?? rawDurationSec
        let trimEnd = min(max(trimStart + 0.3, requestedEnd), rawDurationSec)
        let trimmedSourceSec = max(0.3, trimEnd - trimStart)
        let speed = min(max(project.playbackSpeed, 0.5), 2.5)
        let durationSec = trimmedSourceSec / speed

        let sourceTrimRange = CMTimeRange(
            start: CMTime(seconds: trimStart, preferredTimescale: 600),
            duration: CMTime(seconds: trimmedSourceSec, preferredTimescale: 600)
        )
        let scaledDurationTime = CMTime(seconds: durationSec, preferredTimescale: 600)
        let fullRange = CMTimeRange(start: .zero, duration: scaledDurationTime)

        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let sourceVideoTrack = videoTracks.first else {
            throw InteractiveVideoExportError.missingVideoTrack
        }

        let naturalSize = try await sourceVideoTrack.load(.naturalSize)
        let preferredTransform = try await sourceVideoTrack.load(.preferredTransform)
        let nominalFrameRate = try await sourceVideoTrack.load(.nominalFrameRate)
        let fps: Int32 = nominalFrameRate >= 50 ? 60 : 30

        let composition = AVMutableComposition()
        guard let compVideoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw InteractiveVideoExportError.missingVideoTrack
        }
        try compVideoTrack.insertTimeRange(sourceTrimRange, of: sourceVideoTrack, at: .zero)
        if abs(speed - 1.0) > 0.01 {
            compVideoTrack.scaleTimeRange(CMTimeRange(start: .zero, duration: sourceTrimRange.duration), toDuration: scaledDurationTime)
        }

        // Audio Mix: Original ASMR booster audio + 2 alternating SFX tracks (gling / maxi_hit)
        var audioInputParams: [AVMutableAudioMixInputParameters] = []

        if let sourceAudioTrack = try? await asset.loadTracks(withMediaType: .audio).first,
           let compAudioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try? compAudioTrack.insertTimeRange(sourceTrimRange, of: sourceAudioTrack, at: .zero)
            if abs(speed - 1.0) > 0.01 {
                compAudioTrack.scaleTimeRange(CMTimeRange(start: .zero, duration: sourceTrimRange.duration), toDuration: scaledDurationTime)
            }
            let origParams = AVMutableAudioMixInputParameters(track: compAudioTrack)
            origParams.setVolume(project.originalAudioVolume, at: .zero)
            audioInputParams.append(origParams)
        }

        // Remap hit timestamps into trimmed + speed-scaled output timeline
        let sortedEvents: [TimedHitEvent] = project.events
            .filter { $0.amountEUR > 0 && $0.timestamp >= trimStart && $0.timestamp <= trimEnd }
            .sorted { $0.timestamp < $1.timestamp }
            .map { ev in
                var mapped = ev
                mapped.timestamp = min(max(0.05, (ev.timestamp - trimStart) / speed), max(0.06, durationSec - 0.1))
                return mapped
            }

        var mappedProject = project
        mappedProject.events = sortedEvents

        if project.includeSoundEffects && !sortedEvents.isEmpty {
            let sfxTrackA = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            let sfxTrackB = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            let glingAsset = AVURLAsset(url: HitSoundFXSynthesizer.shared.glingWAVURL())
            let maxiAsset = AVURLAsset(url: HitSoundFXSynthesizer.shared.maxiHitWAVURL())
            let glingTrack = try? await glingAsset.loadTracks(withMediaType: .audio).first
            let maxiTrack = try? await maxiAsset.loadTracks(withMediaType: .audio).first
            let glingDur = (try? await glingAsset.load(.duration)) ?? CMTime(seconds: 0.38, preferredTimescale: 600)
            let maxiDur = (try? await maxiAsset.load(.duration)) ?? CMTime(seconds: 0.95, preferredTimescale: 600)

            for (idx, event) in sortedEvents.enumerated() where event.customSoundEnabled {
                let targetTrack = (idx % 2 == 0) ? sfxTrackA : sfxTrackB
                let sfxSource = event.tier == .maxiHit ? maxiTrack : glingTrack
                let sfxDur = event.tier == .maxiHit ? maxiDur : glingDur
                guard let targetTrack, let sfxSource else { continue }

                let remaining = max(0.05, durationSec - event.timestamp)
                let clampedSec = min(CMTimeGetSeconds(sfxDur), remaining)
                let insertRange = CMTimeRange(start: .zero, duration: CMTime(seconds: clampedSec, preferredTimescale: 600))
                let insertAt = CMTime(seconds: event.timestamp, preferredTimescale: 600)
                try? targetTrack.insertTimeRange(insertRange, of: sfxSource, at: insertAt)
            }

            for track in [sfxTrackA, sfxTrackB].compactMap({ $0 }) {
                let params = AVMutableAudioMixInputParameters(track: track)
                params.setVolume(project.sfxVolume, at: .zero)
                audioInputParams.append(params)
            }
        }

        // Video Composition + CoreAnimation Overlays
        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: fps)

        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = fullRange
        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: compVideoTrack)
        let transform = aspectFillPortraitTransform(naturalSize: naturalSize, preferredTransform: preferredTransform, renderSize: renderSize)
        layerInstruction.setTransform(transform, at: .zero)
        instruction.layerInstructions = [layerInstruction]
        videoComposition.instructions = [instruction]

        let parentLayer = CALayer()
        parentLayer.frame = CGRect(origin: .zero, size: renderSize)
        let videoLayer = CALayer()
        videoLayer.frame = CGRect(origin: .zero, size: renderSize)
        let overlayLayer = CALayer()
        overlayLayer.frame = CGRect(origin: .zero, size: renderSize)

        buildOverlayLayers(
            into: overlayLayer,
            project: mappedProject,
            sortedEvents: sortedEvents,
            videoDuration: durationSec,
            canvasSize: renderSize
        )

        parentLayer.addSublayer(videoLayer)
        parentLayer.addSublayer(overlayLayer)
        videoComposition.animationTool = AVVideoCompositionCoreAnimationTool(
            postProcessingAsVideoLayer: videoLayer,
            in: parentLayer
        )

        // Export MP4
        let outURL = SocialVideoCloudStore.videosDirectory
            .appendingPathComponent("pv_montage_\(UUID().uuidString.prefix(8)).mp4")
        try? FileManager.default.removeItem(at: outURL)

        guard let exportSession = AVAssetExportSession(asset: composition, presetName: AVAssetExportPreset1920x1080)
                ?? AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw InteractiveVideoExportError.cannotCreateExportSession
        }

        exportSession.outputURL = outURL
        exportSession.outputFileType = .mp4
        exportSession.shouldOptimizeForNetworkUse = true
        exportSession.videoComposition = videoComposition
        if !audioInputParams.isEmpty {
            let mix = AVMutableAudioMix()
            mix.inputParameters = audioInputParams
            exportSession.audioMix = mix
        }

        await MainActor.run {
            UIApplication.shared.isIdleTimerDisabled = true
            onProgress(0.02)
        }
        defer {
            Task { @MainActor in
                UIApplication.shared.isIdleTimerDisabled = false
            }
        }

        let progressTask = Task {
            while !Task.isCancelled {
                let p = Double(exportSession.progress)
                await MainActor.run {
                    onProgress(min(max(p, 0.02), 0.99))
                }
                try? await Task.sleep(nanoseconds: 90_000_000)
            }
        }

        await exportSession.export()
        if exportSession.status == .completed {
            await KardsReminders.notifyVideoExported()
        }
        progressTask.cancel()

        switch exportSession.status {
        case .completed:
            await MainActor.run { onProgress(1.0) }
            return outURL
        case .cancelled:
            try? FileManager.default.removeItem(at: outURL)
            throw InteractiveVideoExportError.cancelled
        default:
            try? FileManager.default.removeItem(at: outURL)
            throw InteractiveVideoExportError.exportFailed(exportSession.error?.localizedDescription ?? "Erreur inconnue")
        }
    }

    // MARK: - CoreAnimation Layer Builder (Bottom-Left Origin Helper)

    private static func caRect(x: CGFloat, topY: CGFloat, width: CGFloat, height: CGFloat, canvasHeight: CGFloat) -> CGRect {
        CGRect(x: x, y: canvasHeight - topY - height, width: width, height: height)
    }

    private static func buildOverlayLayers(
        into overlayLayer: CALayer,
        project: InteractiveVideoTimelineProject,
        sortedEvents: [TimedHitEvent],
        videoDuration: Double,
        canvasSize: CGSize
    ) {
        // 1. Hook Overlay (Top-Left Safe Zone, 0.0s -> 2.6s)
        if project.showHookOverlay && !project.hookText.trimmingCharacters(in: .whitespaces).isEmpty {
            let hookLayer = makeHookBannerLayer(text: project.hookText, canvasSize: canvasSize, duration: min(2.7, videoDuration))
            overlayLayer.addSublayer(hookLayer)
        }

        // 2. Animated Top-Right Profitability Gauge HUD
        if project.showGaugeOverlay {
            let gaugeLayer = makeAnimatedGaugeHUDLayer(
                project: project,
                sortedEvents: sortedEvents,
                videoDuration: videoDuration,
                canvasSize: canvasSize
            )
            overlayLayer.addSublayer(gaugeLayer)
        }

        // 3. Central +XX,XX € Animated Popups + Shockwaves + Particles
        if project.showCentralPopups {
            for event in sortedEvents {
                let offsetY = InteractiveVideoTimelineProject.popupSlotOffsetY(for: event, in: sortedEvents, step: 145)
                if event.tier == .bigHit || event.tier == .maxiHit {
                    addShockwaveAndParticles(
                        to: overlayLayer,
                        event: event,
                        slotOffsetY: offsetY,
                        canvasSize: canvasSize
                    )
                }
                let popup = makeCentralPopupLayer(
                    for: event,
                    slotOffsetY: offsetY,
                    canvasSize: canvasSize
                )
                overlayLayer.addSublayer(popup)
            }
        }

        // 4. Outro Banner (last 2.2s above TikTok safe zone)
        if project.showOutroOverlay && videoDuration > 3.0 {
            let finalSnap = project.snapshot(at: videoDuration)
            let netStr = String(format: "%+.2f €", finalSnap.netResultEUR).replacingOccurrences(of: ".", with: ",")
            let outroText = "\(project.outroText)  ·  Bilan \(netStr)"
            let outroLayer = makeOutroLayer(
                text: outroText,
                isProfitable: finalSnap.isProfitable,
                startTime: max(0.2, videoDuration - 2.3),
                duration: 2.2,
                canvasSize: canvasSize
            )
            overlayLayer.addSublayer(outroLayer)
        }
    }

    // MARK: - Animated Top-Right Gauge HUD

    private static func makeAnimatedGaugeHUDLayer(
        project: InteractiveVideoTimelineProject,
        sortedEvents: [TimedHitEvent],
        videoDuration: Double,
        canvasSize: CGSize
    ) -> CALayer {
        let hudW: CGFloat = 368
        let hudH: CGFloat = 310
        let hud = CALayer()
        hud.frame = caRect(x: canvasSize.width - hudW - 28, topY: 132, width: hudW, height: hudH, canvasHeight: canvasSize.height)
        hud.cornerRadius = 26
        hud.borderWidth = 2.2
        switch project.hudTheme {
        case .pokepoka:
            hud.backgroundColor = UIColor(red: 0.05, green: 0.06, blue: 0.11, alpha: 0.88).cgColor
            hud.borderColor = UIColor(red: 0.94, green: 0.25, blue: 0.35, alpha: 0.72).cgColor
        case .goldVIP:
            hud.backgroundColor = UIColor(red: 0.10, green: 0.08, blue: 0.03, alpha: 0.90).cgColor
            hud.borderColor = UIColor(red: 0.96, green: 0.74, blue: 0.23, alpha: 0.88).cgColor
        case .cyberNeon:
            hud.backgroundColor = UIColor(red: 0.04, green: 0.05, blue: 0.14, alpha: 0.90).cgColor
            hud.borderColor = UIColor(red: 0.24, green: 0.86, blue: 0.98, alpha: 0.88).cgColor
        case .minimalApple:
            hud.backgroundColor = UIColor(red: 0.07, green: 0.08, blue: 0.10, alpha: 0.84).cgColor
            hud.borderColor = UIColor.white.withAlphaComponent(0.20).cgColor
        }
        hud.shadowColor = UIColor.black.cgColor
        hud.shadowOpacity = 0.45
        hud.shadowRadius = 18
        hud.shadowOffset = CGSize(width: 0, height: -6)

        // Header: Selected Booster Name + Multi-Booster counter
        let header = CATextLayer()
        let boosterPrefix = project.boostersCount > 1
            ? "B\(project.currentBoosterIndex)/\(project.boostersCount) · "
            : ""
        header.string = (boosterPrefix + project.boosterTitle).uppercased()
        header.font = UIFont.systemFont(ofSize: 16, weight: .black)
        header.fontSize = 16
        header.truncationMode = .end
        header.contentsScale = 2.0
        header.foregroundColor = (project.hudTheme == .goldVIP
            ? UIColor(red: 0.99, green: 0.88, blue: 0.48, alpha: 1.0)
            : (project.hudTheme == .cyberNeon
                ? UIColor(red: 0.35, green: 0.92, blue: 1.0, alpha: 1.0)
                : UIColor(red: 0.72, green: 0.78, blue: 0.90, alpha: 1.0))).cgColor
        header.frame = CGRect(x: 20, y: hudH - 38, width: hudW - 40, height: 22)
        hud.addSublayer(header)

        // Cost subtitle
        let costLabel = CATextLayer()
        let costStr = String(format: "%.2f €", project.totalBoosterCostEUR).replacingOccurrences(of: ".", with: ",")
        costLabel.string = project.boostersCount > 1
            ? "Coût (\(project.boostersCount) boosters) : \(costStr)"
            : "Coût booster : \(costStr)"
        costLabel.font = UIFont.systemFont(ofSize: 18, weight: .semibold)
        costLabel.fontSize = 18
        costLabel.contentsScale = 2.0
        costLabel.foregroundColor = UIColor.white.withAlphaComponent(0.75).cgColor
        costLabel.frame = CGRect(x: 20, y: hudH - 64, width: hudW - 40, height: 22)
        hud.addSublayer(costLabel)

        // Progress Bar Track
        let barW: CGFloat = hudW - 40
        let barH: CGFloat = 18
        let track = CALayer()
        track.frame = CGRect(x: 20, y: hudH - 170, width: barW, height: barH)
        track.backgroundColor = UIColor.white.withAlphaComponent(0.12).cgColor
        track.cornerRadius = 9
        track.masksToBounds = true
        hud.addSublayer(track)

        // Animated Fill Bar
        let fill = CALayer()
        fill.anchorPoint = CGPoint(x: 0, y: 0.5)
        fill.position = CGPoint(x: 0, y: barH / 2)
        fill.bounds = CGRect(x: 0, y: 0, width: 0, height: barH)
        fill.cornerRadius = 9
        fill.backgroundColor = UIColor(red: 0.96, green: 0.25, blue: 0.37, alpha: 1.0).cgColor
        track.addSublayer(fill)

        // Build strictly non-decreasing keyframes for bar width & color
        var widthValues: [CGFloat] = [0]
        var colorValues: [CGColor] = [UIColor(red: 0.96, green: 0.25, blue: 0.37, alpha: 1.0).cgColor]
        var keyTimes: [NSNumber] = [0.0]

        var runningTotal: Double = 0
        var lastKey: Double = 0.0
        let cost = max(project.totalBoosterCostEUR, 0.01)

        for ev in sortedEvents {
            let tNorm = min(max(ev.timestamp / videoDuration, lastKey + 0.0005), 0.995)
            let prevRatio = min(max(runningTotal / cost, 0.0), 1.0)
            let prevColor = gaugeColor(for: prevRatio)

            // Hold previous value right before hit
            widthValues.append(barW * CGFloat(prevRatio))
            colorValues.append(prevColor)
            keyTimes.append(NSNumber(value: tNorm))

            runningTotal += ev.amountEUR
            let newRatio = min(max(runningTotal / cost, 0.0), 1.0)
            let newColor = gaugeColor(for: newRatio)
            let animEndNorm = min(max((ev.timestamp + 0.28) / videoDuration, tNorm + 0.0005), 0.999)

            widthValues.append(barW * CGFloat(newRatio))
            colorValues.append(newColor)
            keyTimes.append(NSNumber(value: animEndNorm))
            lastKey = animEndNorm
        }

        // Hold final value to 1.0
        widthValues.append(widthValues.last ?? 0)
        colorValues.append(colorValues.last ?? gaugeColor(for: 0))
        keyTimes.append(1.0)

        let widthAnim = CAKeyframeAnimation(keyPath: "bounds.size.width")
        widthAnim.values = widthValues
        widthAnim.keyTimes = keyTimes
        widthAnim.duration = videoDuration
        widthAnim.beginTime = AVCoreAnimationBeginTimeAtZero
        widthAnim.isRemovedOnCompletion = false
        widthAnim.fillMode = .both
        fill.add(widthAnim, forKey: "gaugeWidth")

        let colorAnim = CAKeyframeAnimation(keyPath: "backgroundColor")
        colorAnim.values = colorValues
        colorAnim.keyTimes = keyTimes
        colorAnim.duration = videoDuration
        colorAnim.beginTime = AVCoreAnimationBeginTimeAtZero
        colorAnim.isRemovedOnCompletion = false
        colorAnim.fillMode = .both
        fill.add(colorAnim, forKey: "gaugeColor")

        // Discrete Text State Layers per interval [t_i, t_{i+1}) — 100% crisp & flicker-free
        var boundaries: [Double] = [0.0]
        for ev in sortedEvents {
            let clamped = min(max(ev.timestamp, (boundaries.last ?? 0) + 0.01), videoDuration - 0.01)
            boundaries.append(clamped)
        }
        boundaries.append(videoDuration)

        for idx in 0..<(boundaries.count - 1) {
            let segStart = boundaries[idx]
            let segEnd = boundaries[idx + 1]
            let sampleTime = segStart + 0.005
            let snap = project.snapshot(at: sampleTime)

            let stateLayer = CALayer()
            stateLayer.frame = hud.bounds
            stateLayer.opacity = idx == 0 ? 1.0 : 0.0

            // Total Cotes
            let totalLayer = CATextLayer()
            let totalStr = String(format: "%.2f €", snap.totalValueEUR).replacingOccurrences(of: ".", with: ",")
            totalLayer.string = totalStr
            totalLayer.font = UIFont.systemFont(ofSize: 44, weight: .heavy)
            totalLayer.fontSize = 44
            totalLayer.contentsScale = 2.0
            totalLayer.foregroundColor = (snap.isProfitable
                ? UIColor(red: 0.13, green: 0.85, blue: 0.49, alpha: 1.0)
                : UIColor.white).cgColor
            totalLayer.frame = CGRect(x: 20, y: hudH - 120, width: hudW - 40, height: 52)
            stateLayer.addSublayer(totalLayer)

            // Net + ROI
            let netLayer = CATextLayer()
            let netStr = String(format: "%+.2f €", snap.netResultEUR).replacingOccurrences(of: ".", with: ",")
            let roiStr = snap.boosterCostEUR > 0 ? String(format: " (%+.0f%%)", snap.roiPercent) : ""
            netLayer.string = (snap.isProfitable ? "RENTABLE · " : "Net : ") + netStr + roiStr
            netLayer.font = UIFont.systemFont(ofSize: 18, weight: .bold)
            netLayer.fontSize = 18
            netLayer.contentsScale = 2.0
            netLayer.foregroundColor = (snap.isProfitable
                ? UIColor(red: 0.18, green: 0.90, blue: 0.54, alpha: 1.0)
                : UIColor(red: 0.98, green: 0.55, blue: 0.58, alpha: 1.0)).cgColor
            netLayer.frame = CGRect(x: 20, y: hudH - 144, width: hudW - 40, height: 24)
            stateLayer.addSublayer(netLayer)

            // Recent Hits (up to 3)
            for (hIdx, hit) in snap.recentHits.prefix(3).enumerated() {
                let row = CATextLayer()
                let title = hit.cardName.isEmpty ? "Carte #\(snap.hitCount - hIdx)" : hit.cardName
                row.string = "\(hit.formattedDelta)  \(title)"
                row.font = UIFont.systemFont(ofSize: 17, weight: .semibold)
                row.fontSize = 17
                row.truncationMode = .end
                row.contentsScale = 2.0
                row.foregroundColor = (hit.tier == .maxiHit
                    ? UIColor(red: 0.99, green: 0.85, blue: 0.30, alpha: 1.0)
                    : UIColor.white.withAlphaComponent(0.86)).cgColor
                row.frame = CGRect(x: 20, y: CGFloat(86 - hIdx * 28), width: hudW - 40, height: 24)
                stateLayer.addSublayer(row)
            }

            // Visibility keyframe for this exact interval
            let sNorm = segStart / videoDuration
            let eNorm = segEnd / videoDuration
            let opAnim = CAKeyframeAnimation(keyPath: "opacity")
            if idx == 0 {
                opAnim.values = [1.0, 1.0, 0.0, 0.0]
                opAnim.keyTimes = [0.0, NSNumber(value: max(0.0001, eNorm - 0.0002)), NSNumber(value: min(0.9999, eNorm)), 1.0]
            } else if idx == boundaries.count - 2 {
                opAnim.values = [0.0, 0.0, 1.0, 1.0]
                opAnim.keyTimes = [0.0, NSNumber(value: max(0.0001, sNorm - 0.0002)), NSNumber(value: min(0.9999, sNorm)), 1.0]
            } else {
                opAnim.values = [0.0, 0.0, 1.0, 1.0, 0.0, 0.0]
                opAnim.keyTimes = [
                    0.0,
                    NSNumber(value: max(0.0001, sNorm - 0.0002)),
                    NSNumber(value: sNorm),
                    NSNumber(value: max(sNorm + 0.0001, eNorm - 0.0002)),
                    NSNumber(value: min(0.9999, eNorm)),
                    1.0
                ]
            }
            opAnim.duration = videoDuration
            opAnim.beginTime = AVCoreAnimationBeginTimeAtZero
            opAnim.isRemovedOnCompletion = false
            opAnim.fillMode = .both
            stateLayer.add(opAnim, forKey: "segOpacity_\(idx)")

            hud.addSublayer(stateLayer)
        }

        return hud
    }

    private static func gaugeColor(for ratio: Double) -> CGColor {
        if ratio >= 1.0 {
            return UIColor(red: 0.13, green: 0.85, blue: 0.49, alpha: 1.0).cgColor
        } else if ratio >= 0.5 {
            return UIColor(red: 0.96, green: 0.65, blue: 0.14, alpha: 1.0).cgColor
        } else {
            return UIColor(red: 0.96, green: 0.25, blue: 0.37, alpha: 1.0).cgColor
        }
    }

    // MARK: - Central +XX,XX € Animated Popup (3 Tiers)

    private static func makeCentralPopupLayer(
        for event: TimedHitEvent,
        slotOffsetY: CGFloat,
        canvasSize: CGSize
    ) -> CALayer {
        let tier = event.tier
        let duration = event.popupDuration
        let startTime = AVCoreAnimationBeginTimeAtZero + max(0.02, event.timestamp)

        let boxW: CGFloat = tier == .maxiHit ? 650 : (tier == .bigHit ? 540 : 430)
        let hasName = !event.cardName.trimmingCharacters(in: .whitespaces).isEmpty
        let boxH: CGFloat = hasName
            ? (tier == .normal ? 186 : 244)
            : (tier == .normal ? 136 : 196)

        let centerX = canvasSize.width / 2
        let centerY = (canvasSize.height / 2) + 70 + slotOffsetY

        let container = CALayer()
        container.bounds = CGRect(x: 0, y: 0, width: boxW, height: boxH)
        container.position = CGPoint(x: centerX, y: centerY)
        container.opacity = 0

        let bg = CAGradientLayer()
        bg.frame = container.bounds
        bg.cornerRadius = tier == .normal ? boxH / 2 : 36
        bg.borderWidth = tier == .maxiHit ? 4.5 : (tier == .bigHit ? 3.5 : 2.5)
        switch tier {
        case .normal:
            bg.colors = [
                UIColor(red: 0.05, green: 0.07, blue: 0.12, alpha: 0.92).cgColor,
                UIColor(red: 0.09, green: 0.13, blue: 0.20, alpha: 0.92).cgColor
            ]
            bg.borderColor = UIColor(red: 0.13, green: 0.85, blue: 0.49, alpha: 0.95).cgColor
        case .bigHit:
            bg.colors = [
                UIColor(red: 0.18, green: 0.12, blue: 0.03, alpha: 0.95).cgColor,
                UIColor(red: 0.34, green: 0.22, blue: 0.04, alpha: 0.95).cgColor
            ]
            bg.borderColor = UIColor(red: 0.97, green: 0.75, blue: 0.24, alpha: 1.0).cgColor
        case .maxiHit:
            bg.colors = [
                UIColor(red: 0.64, green: 0.09, blue: 0.14, alpha: 0.96).cgColor,
                UIColor(red: 0.88, green: 0.16, blue: 0.20, alpha: 0.96).cgColor,
                UIColor(red: 0.88, green: 0.52, blue: 0.06, alpha: 0.96).cgColor
            ]
            bg.borderColor = UIColor(red: 0.99, green: 0.88, blue: 0.28, alpha: 1.0).cgColor
        }
        bg.startPoint = CGPoint(x: 0, y: 1)
        bg.endPoint = CGPoint(x: 1, y: 0)
        bg.shadowColor = bg.borderColor
        bg.shadowOpacity = tier == .maxiHit ? 0.85 : 0.55
        bg.shadowRadius = tier == .maxiHit ? 34 : 20
        bg.shadowOffset = .zero
        container.addSublayer(bg)

        if tier != .normal {
            let badge = CATextLayer()
            badge.string = tier == .maxiHit ? "✦ MAXI HIT ✦" : "★ GROS HIT ★"
            badge.font = UIFont.systemFont(ofSize: 24, weight: .black)
            badge.fontSize = 24
            badge.alignmentMode = .center
            badge.contentsScale = 2.0
            badge.foregroundColor = UIColor(red: 0.99, green: 0.93, blue: 0.55, alpha: 1.0).cgColor
            badge.frame = CGRect(x: 16, y: boxH - 46, width: boxW - 32, height: 32)
            container.addSublayer(badge)
        }

        let amountLayer = CATextLayer()
        let fontSize: CGFloat = tier == .maxiHit ? 102 : (tier == .bigHit ? 88 : 76)
        amountLayer.string = event.formattedDelta
        amountLayer.font = UIFont.systemFont(ofSize: fontSize, weight: .heavy)
        amountLayer.fontSize = fontSize
        amountLayer.alignmentMode = .center
        amountLayer.contentsScale = 2.0
        amountLayer.foregroundColor = (tier == .normal
            ? UIColor(red: 0.24, green: 0.96, blue: 0.58, alpha: 1.0)
            : UIColor.white).cgColor
        let amountY: CGFloat = hasName
            ? (tier == .normal ? 64 : 74)
            : (tier == .normal ? (boxH - 92) / 2 : 34)
        amountLayer.frame = CGRect(x: 16, y: amountY, width: boxW - 32, height: 112)
        container.addSublayer(amountLayer)

        if hasName {
            let nameLayer = CATextLayer()
            nameLayer.string = event.cardName
            nameLayer.font = UIFont.systemFont(ofSize: 28, weight: .semibold)
            nameLayer.fontSize = 28
            nameLayer.alignmentMode = .center
            nameLayer.truncationMode = .end
            nameLayer.contentsScale = 2.0
            nameLayer.foregroundColor = UIColor.white.withAlphaComponent(0.92).cgColor
            nameLayer.frame = CGRect(x: 24, y: 20, width: boxW - 48, height: 38)
            container.addSublayer(nameLayer)
        }

        let opAnim = CAKeyframeAnimation(keyPath: "opacity")
        opAnim.values = [0.0, 1.0, 1.0, 0.0]
        opAnim.keyTimes = [0.0, 0.12, 0.78, 1.0]
        opAnim.duration = duration
        opAnim.beginTime = startTime
        opAnim.isRemovedOnCompletion = false
        opAnim.fillMode = .both
        container.add(opAnim, forKey: "opacity")

        let scaleAnim = CAKeyframeAnimation(keyPath: "transform.scale")
        scaleAnim.values = tier == .maxiHit
            ? [0.30, 1.24, 0.96, 1.04, 1.00, 0.94]
            : [0.45, 1.15, 0.99, 1.02, 0.94]
        scaleAnim.keyTimes = tier == .maxiHit
            ? [0.0, 0.14, 0.24, 0.34, 0.78, 1.0]
            : [0.0, 0.15, 0.28, 0.78, 1.0]
        scaleAnim.duration = duration
        scaleAnim.beginTime = startTime
        scaleAnim.isRemovedOnCompletion = false
        scaleAnim.fillMode = .both
        container.add(scaleAnim, forKey: "scale")

        let moveY = CAKeyframeAnimation(keyPath: "position.y")
        moveY.values = [centerY - 24, centerY, centerY + 36, centerY + 72]
        moveY.keyTimes = [0.0, 0.16, 0.78, 1.0]
        moveY.duration = duration
        moveY.beginTime = startTime
        moveY.isRemovedOnCompletion = false
        moveY.fillMode = .both
        container.add(moveY, forKey: "moveY")

        return container
    }

    private static func addShockwaveAndParticles(
        to overlayLayer: CALayer,
        event: TimedHitEvent,
        slotOffsetY: CGFloat,
        canvasSize: CGSize
    ) {
        let centerX = canvasSize.width / 2
        let centerY = (canvasSize.height / 2) + 70 + slotOffsetY
        let startTime = AVCoreAnimationBeginTimeAtZero + max(0.02, event.timestamp)

        // Shockwave ring(s)
        let ringCount = event.tier == .maxiHit ? 2 : 1
        for r in 0..<ringCount {
            let radius: CGFloat = 170
            let ring = CAShapeLayer()
            ring.bounds = CGRect(x: 0, y: 0, width: radius * 2, height: radius * 2)
            ring.position = CGPoint(x: centerX, y: centerY)
            ring.path = UIBezierPath(ovalIn: ring.bounds).cgPath
            ring.fillColor = UIColor.clear.cgColor
            ring.strokeColor = (event.tier == .maxiHit
                ? UIColor(red: 0.99, green: 0.85, blue: 0.28, alpha: 0.95)
                : UIColor(red: 0.96, green: 0.72, blue: 0.22, alpha: 0.85)).cgColor
            ring.lineWidth = event.tier == .maxiHit ? 8 : 5
            ring.opacity = 0

            let ringStart = startTime + Double(r) * 0.11
            let scale = CABasicAnimation(keyPath: "transform.scale")
            scale.fromValue = 0.55
            scale.toValue = event.tier == .maxiHit ? 2.15 : 1.75
            scale.duration = 0.62
            scale.beginTime = ringStart
            scale.isRemovedOnCompletion = false
            scale.fillMode = .both

            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0.0, 0.9, 0.0]
            fade.keyTimes = [0.0, 0.15, 1.0]
            fade.duration = 0.62
            fade.beginTime = ringStart
            fade.isRemovedOnCompletion = false
            fade.fillMode = .both

            ring.add(scale, forKey: "ringScale")
            ring.add(fade, forKey: "ringFade")
            overlayLayer.addSublayer(ring)
        }

        // 12 Radial Gold/Crimson Burst Particles for Maxi Hit (>= 50 €)
        guard event.tier == .maxiHit else { return }
        let particleColors: [CGColor] = [
            UIColor(red: 0.99, green: 0.88, blue: 0.28, alpha: 1.0).cgColor,
            UIColor.white.cgColor,
            UIColor(red: 0.96, green: 0.25, blue: 0.37, alpha: 1.0).cgColor
        ]

        for i in 0..<12 {
            let angle = (Double(i) / 12.0) * 2.0 * .pi
            let dist: CGFloat = (i % 2 == 0) ? 380 : 300
            let dest = CGPoint(x: centerX + cos(angle) * dist, y: centerY + sin(angle) * dist)

            let p = CALayer()
            p.bounds = CGRect(x: 0, y: 0, width: 16, height: 16)
            p.position = CGPoint(x: centerX, y: centerY)
            p.cornerRadius = 4
            p.backgroundColor = particleColors[i % particleColors.count]
            p.transform = CATransform3DMakeRotation(.pi / 4, 0, 0, 1)
            p.opacity = 0

            let move = CABasicAnimation(keyPath: "position")
            move.fromValue = NSValue(cgPoint: CGPoint(x: centerX, y: centerY))
            move.toValue = NSValue(cgPoint: dest)
            move.duration = 0.68
            move.beginTime = startTime
            move.timingFunction = CAMediaTimingFunction(name: .easeOut)
            move.isRemovedOnCompletion = false
            move.fillMode = .both

            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0.0, 1.0, 0.0]
            fade.keyTimes = [0.0, 0.12, 1.0]
            fade.duration = 0.68
            fade.beginTime = startTime
            fade.isRemovedOnCompletion = false
            fade.fillMode = .both

            p.add(move, forKey: "pMove")
            p.add(fade, forKey: "pFade")
            overlayLayer.addSublayer(p)
        }
    }

    // MARK: - Hook & Outro Overlays

    private static func makeHookBannerLayer(text: String, canvasSize: CGSize, duration: Double) -> CALayer {
        let w: CGFloat = 640
        let h: CGFloat = 96
        let box = CALayer()
        box.frame = caRect(x: 28, topY: 132, width: w, height: h, canvasHeight: canvasSize.height)
        box.backgroundColor = UIColor(red: 0.05, green: 0.07, blue: 0.12, alpha: 0.86).cgColor
        box.cornerRadius = 22
        box.borderWidth = 1.5
        box.borderColor = UIColor.white.withAlphaComponent(0.18).cgColor
        box.opacity = 0

        let txt = CATextLayer()
        txt.string = text
        txt.font = UIFont.systemFont(ofSize: 28, weight: .bold)
        txt.fontSize = 28
        txt.isWrapped = true
        txt.alignmentMode = .left
        txt.contentsScale = 2.0
        txt.foregroundColor = UIColor.white.cgColor
        txt.frame = CGRect(x: 20, y: 12, width: w - 40, height: h - 24)
        box.addSublayer(txt)

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0.0, 1.0, 1.0, 0.0]
        fade.keyTimes = [0.0, 0.10, 0.85, 1.0]
        fade.duration = max(0.5, duration)
        fade.beginTime = AVCoreAnimationBeginTimeAtZero + 0.05
        fade.isRemovedOnCompletion = false
        fade.fillMode = .both
        box.add(fade, forKey: "hookFade")
        return box
    }

    private static func makeOutroLayer(
        text: String,
        isProfitable: Bool,
        startTime: Double,
        duration: Double,
        canvasSize: CGSize
    ) -> CALayer {
        let w: CGFloat = 860
        let h: CGFloat = 92
        let box = CALayer()
        box.frame = caRect(x: (canvasSize.width - w) / 2, topY: 1410, width: w, height: h, canvasHeight: canvasSize.height)
        box.backgroundColor = UIColor(red: 0.05, green: 0.07, blue: 0.12, alpha: 0.90).cgColor
        box.cornerRadius = 46
        box.borderWidth = 2.0
        box.borderColor = (isProfitable
            ? UIColor(red: 0.13, green: 0.85, blue: 0.49, alpha: 0.9)
            : UIColor.white.withAlphaComponent(0.25)).cgColor
        box.opacity = 0

        let txt = CATextLayer()
        txt.string = text
        txt.font = UIFont.systemFont(ofSize: 30, weight: .heavy)
        txt.fontSize = 30
        txt.alignmentMode = .center
        txt.contentsScale = 2.0
        txt.foregroundColor = UIColor.white.cgColor
        txt.frame = CGRect(x: 24, y: 24, width: w - 48, height: 44)
        box.addSublayer(txt)

        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0.0, 1.0, 1.0, 0.0]
        fade.keyTimes = [0.0, 0.15, 0.92, 1.0]
        fade.duration = max(0.5, duration)
        fade.beginTime = AVCoreAnimationBeginTimeAtZero + startTime
        fade.isRemovedOnCompletion = false
        fade.fillMode = .both
        box.add(fade, forKey: "outroFade")
        return box
    }
}
