import Foundation
import AVFoundation
import QuartzCore
import UIKit

// MARK: - Weekly Best-Of 9:16 Compiler (Top 5 Hits -> Single Vertical MP4 · v7.3)

enum WeeklyBestOfCompilerService {
    static func compileTopHits(from videos: [SavedSocialVideo], maxClips: Int = 5) async throws -> URL {
        let candidates = videos
            .filter { FileManager.default.fileExists(atPath: $0.localURL.path) }
            .sorted { $0.totalQuotesEUR > $1.totalQuotesEUR }
            .prefix(maxClips)

        guard !candidates.isEmpty else {
            throw InteractiveVideoExportError.missingVideoTrack
        }

        let composition = AVMutableComposition()
        guard let compVideo = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw InteractiveVideoExportError.missingVideoTrack
        }
        let compAudio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)

        let renderSize = CGSize(width: 1080, height: 1920)
        var cursor = CMTime.zero
        var totalQuotes: Double = 0
        var instructions: [AVMutableVideoCompositionInstruction] = []

        for vid in candidates {
            let asset = AVURLAsset(url: vid.localURL)
            let durSec = CMTimeGetSeconds(try await asset.load(.duration))
            guard durSec.isFinite && durSec > 0.5 else { continue }
            guard let vTrack = try await asset.loadTracks(withMediaType: .video).first else { continue }

            let clipLen = min(durSec, 6.0)
            let startSec = max(0, durSec - clipLen)
            let range = CMTimeRange(
                start: CMTime(seconds: startSec, preferredTimescale: 600),
                duration: CMTime(seconds: clipLen, preferredTimescale: 600)
            )
            try compVideo.insertTimeRange(range, of: vTrack, at: cursor)
            if let aTrack = try? await asset.loadTracks(withMediaType: .audio).first {
                try? compAudio?.insertTimeRange(range, of: aTrack, at: cursor)
            }

            let natSize = try await vTrack.load(.naturalSize)
            let pref = try await vTrack.load(.preferredTransform)
            let orientedRect = CGRect(origin: .zero, size: natSize).applying(pref)
            let w = max(abs(orientedRect.width), 1)
            let h = max(abs(orientedRect.height), 1)
            let scale = max(renderSize.width / w, renderSize.height / h)
            let tx = (renderSize.width - w * scale) / 2.0
            let ty = (renderSize.height - h * scale) / 2.0
            let finalTransform = pref
                .concatenating(CGAffineTransform(translationX: -orientedRect.origin.x, y: -orientedRect.origin.y))
                .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                .concatenating(CGAffineTransform(translationX: tx, y: ty))

            let inst = AVMutableVideoCompositionInstruction()
            inst.timeRange = CMTimeRange(start: cursor, duration: range.duration)
            let layerInst = AVMutableVideoCompositionLayerInstruction(assetTrack: compVideo)
            layerInst.setTransform(finalTransform, at: cursor)
            inst.layerInstructions = [layerInst]
            instructions.append(inst)

            cursor = CMTimeAdd(cursor, range.duration)
            totalQuotes += vid.totalQuotesEUR
        }

        let totalSec = CMTimeGetSeconds(cursor)
        guard totalSec > 0.5 else { throw InteractiveVideoExportError.invalidDuration }

        let videoComp = AVMutableVideoComposition()
        videoComp.renderSize = renderSize
        videoComp.frameDuration = CMTime(value: 1, timescale: 30)
        videoComp.instructions = instructions

        // Overlay Banner: BEST-OF SEMAINE + Total EUR + Outro pokepoka.com
        let parentLayer = CALayer()
        parentLayer.frame = CGRect(origin: .zero, size: renderSize)
        parentLayer.isGeometryFlipped = false
        let videoLayer = CALayer()
        videoLayer.frame = CGRect(origin: .zero, size: renderSize)
        let overlay = CALayer()
        overlay.frame = CGRect(origin: .zero, size: renderSize)

        let badge = CALayer()
        badge.frame = CGRect(x: 56, y: renderSize.height - 230, width: renderSize.width - 112, height: 108)
        badge.cornerRadius = 24
        badge.backgroundColor = UIColor(red: 0.05, green: 0.07, blue: 0.12, alpha: 0.88).cgColor
        badge.borderWidth = 2.5
        badge.borderColor = UIColor(red: 0.96, green: 0.72, blue: 0.23, alpha: 0.9).cgColor

        let title = CATextLayer()
        let totalStr = String(format: "+%.2f €", totalQuotes).replacingOccurrences(of: ".", with: ",")
        title.string = "BEST-OF SEMAINE · \(totalStr)"
        title.font = UIFont.systemFont(ofSize: 38, weight: .black)
        title.fontSize = 38
        title.alignmentMode = .center
        title.contentsScale = 2.0
        title.foregroundColor = UIColor(red: 0.98, green: 0.82, blue: 0.30, alpha: 1.0).cgColor
        title.frame = CGRect(x: 16, y: 26, width: badge.bounds.width - 32, height: 52)
        badge.addSublayer(title)
        overlay.addSublayer(badge)

        let footer = CATextLayer()
        footer.string = "pokepoka.com · Top \(candidates.count) Hits"
        footer.font = UIFont.systemFont(ofSize: 28, weight: .bold)
        footer.fontSize = 28
        footer.alignmentMode = .center
        footer.contentsScale = 2.0
        footer.foregroundColor = UIColor.white.cgColor
        footer.frame = CGRect(x: 60, y: 120, width: renderSize.width - 120, height: 42)
        overlay.addSublayer(footer)

        parentLayer.addSublayer(videoLayer)
        parentLayer.addSublayer(overlay)
        videoComp.animationTool = AVVideoCompositionCoreAnimationTool(postProcessingAsVideoLayer: videoLayer, in: parentLayer)

        let outURL = SocialVideoCloudStore.videosDirectory
            .appendingPathComponent("pv_bestof_\(UUID().uuidString.prefix(8)).mp4")
        try? FileManager.default.removeItem(at: outURL)

        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPreset1920x1080)
                ?? AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw InteractiveVideoExportError.cannotCreateExportSession
        }
        session.outputURL = outURL
        session.outputFileType = .mp4
        session.videoComposition = videoComp
        session.shouldOptimizeForNetworkUse = true

        await session.export()
        guard session.status == .completed else {
            try? FileManager.default.removeItem(at: outURL)
            throw InteractiveVideoExportError.exportFailed(session.error?.localizedDescription ?? "Best-Of failed")
        }

        let finalTotalQuotes = totalQuotes
        let clipsCount = candidates.count
        await MainActor.run {
            var state = OBSLiveOverlayState()
            state.boosterTitle = "Best-Of Semaine (\(clipsCount) Hits)"
            state.boosterStartPriceEUR = 0
            state.hits = [OBSLiveHit(id: UUID(), cardName: "Top \(clipsCount) Hits", setName: "Best-Of", quoteEUR: finalTotalQuotes, timestamp: Date())]
            _ = SocialVideoCloudStore.shared.importVideo(from: outURL, state: state, isEditedWithAI: true)
        }
        return outURL
    }
}
