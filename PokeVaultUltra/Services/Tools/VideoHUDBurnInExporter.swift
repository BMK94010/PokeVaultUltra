import Foundation
import AVFoundation
import CoreImage
import UIKit
import Photos
import QuartzCore

// MARK: - Native Video Burn-In Exporter (Small Top-Right Quotes & Booster Profitability Filter)

enum VideoHUDBurnInExporter {
    static func exportVideoWithTopRightHUD(
        sourceURL: URL,
        state: OBSLiveOverlayState
    ) async throws -> URL {
        let asset = AVURLAsset(url: sourceURL)
        let composition = AVMutableComposition()

        guard let sourceVideoTrack = try await asset.loadTracks(withMediaType: .video).first else {
            throw NSError(domain: "PokeVaultVideoHUD", code: 1, userInfo: [NSLocalizedDescriptionKey: "Piste vidéo introuvable"])
        }
        let duration = try await asset.load(.duration)
        let naturalSize = try await sourceVideoTrack.load(.naturalSize)
        let preferredTransform = try await sourceVideoTrack.load(.preferredTransform)

        guard let compVideoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw NSError(domain: "PokeVaultVideoHUD", code: 2, userInfo: [NSLocalizedDescriptionKey: "Impossible de créer la piste vidéo"])
        }
        try compVideoTrack.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: sourceVideoTrack, at: .zero)

        if let sourceAudioTrack = try? await asset.loadTracks(withMediaType: .audio).first,
           let compAudioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try? compAudioTrack.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: sourceAudioTrack, at: .zero)
        }

        let transformedRect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
        let renderSize = CGSize(width: abs(transformedRect.width), height: abs(transformedRect.height))

        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)

        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: duration)

        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: compVideoTrack)
        var fixedTransform = preferredTransform
        fixedTransform.tx -= transformedRect.origin.x
        fixedTransform.ty -= transformedRect.origin.y
        layerInstruction.setTransform(fixedTransform, at: .zero)
        instruction.layerInstructions = [layerInstruction]
        videoComposition.instructions = [instruction]

        let parentLayer = CALayer()
        let videoLayer = CALayer()
        parentLayer.frame = CGRect(origin: .zero, size: renderSize)
        videoLayer.frame = CGRect(origin: .zero, size: renderSize)
        parentLayer.addSublayer(videoLayer)

        let hudLayer = makeTopRightHUDLayer(renderSize: renderSize, state: state)
        parentLayer.addSublayer(hudLayer)

        videoComposition.animationTool = AVVideoCompositionCoreAnimationTool(
            postProcessingAsVideoLayer: videoLayer,
            in: parentLayer
        )

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("PokeVault_LiveHUD_\(Int(Date().timeIntervalSince1970)).mp4")
        try? FileManager.default.removeItem(at: outputURL)

        guard let exportSession = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw NSError(domain: "PokeVaultVideoHUD", code: 3, userInfo: [NSLocalizedDescriptionKey: "Exporteur vidéo indisponible"])
        }
        exportSession.outputURL = outputURL
        exportSession.outputFileType = .mp4
        exportSession.videoComposition = videoComposition
        exportSession.shouldOptimizeForNetworkUse = true

        await exportSession.export()
        if exportSession.status == .completed {
            return outputURL
        }
        throw exportSession.error ?? NSError(domain: "PokeVaultVideoHUD", code: 4, userInfo: [NSLocalizedDescriptionKey: "Échec de l'incrustation vidéo"])
    }

    private static func makeTopRightHUDLayer(renderSize: CGSize, state: OBSLiveOverlayState) -> CALayer {
        let scale = max(renderSize.width / 1080.0, 0.5)
        let hudW: CGFloat = 310 * scale
        let hudH: CGFloat = 148 * scale
        let marginRight: CGFloat = 28 * scale
        let marginTop: CGFloat = 56 * scale

        let box = CALayer()
        box.frame = CGRect(
            x: renderSize.width - hudW - marginRight,
            y: renderSize.height - hudH - marginTop,
            width: hudW,
            height: hudH
        )
        box.backgroundColor = UIColor(red: 0.05, green: 0.06, blue: 0.10, alpha: 0.80).cgColor
        box.cornerRadius = 16 * scale
        box.borderWidth = 1.5 * scale
        box.borderColor = (state.isProfitable
            ? UIColor(red: 0.20, green: 0.83, blue: 0.60, alpha: 0.85)
            : UIColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.25)).cgColor

        let statusText = state.isProfitable ? "RENTABLE" : "EN COURS"
        let sign = state.netProfitEUR >= 0 ? "+" : ""
        let header = "\(state.boosterTitle.prefix(18)) • \(statusText)"
        let line1 = String(format: "Départ : %.2f €  |  Cotes : %.2f €", state.totalCostEUR, state.totalQuotesEUR)
        let line2 = String(format: "Bilan : %@%.2f € (%.0f%%)", sign, state.netProfitEUR, state.roiPercent)
        let line3 = state.hits.first.map { String(format: "Top hit : %@ (%.2f €)", String($0.cardName.prefix(18)), $0.quoteEUR) } ?? "Hits : \(state.hits.count)"

        func addText(_ str: String, yFromTop: CGFloat, fontSize: CGFloat, bold: Bool, color: UIColor) {
            let tl = CATextLayer()
            tl.string = str
            tl.font = bold ? UIFont.boldSystemFont(ofSize: fontSize * scale) : UIFont.systemFont(ofSize: fontSize * scale, weight: .medium)
            tl.fontSize = fontSize * scale
            tl.foregroundColor = color.cgColor
            tl.contentsScale = 2.0
            tl.alignmentMode = .left
            tl.truncationMode = .end
            let h = (fontSize + 8) * scale
            tl.frame = CGRect(
                x: 14 * scale,
                y: hudH - yFromTop * scale - h,
                width: hudW - 28 * scale,
                height: h
            )
            box.addSublayer(tl)
        }

        addText(header, yFromTop: 12, fontSize: 15, bold: true, color: UIColor(white: 0.72, alpha: 1))
        addText(line1, yFromTop: 36, fontSize: 16, bold: false, color: .white)

        let gaugeTrack = CALayer()
        let trackW = hudW - 28 * scale
        let trackH: CGFloat = 8 * scale
        gaugeTrack.frame = CGRect(x: 14 * scale, y: hudH - 64 * scale - trackH, width: trackW, height: trackH)
        gaugeTrack.backgroundColor = UIColor(white: 1.0, alpha: 0.16).cgColor
        gaugeTrack.cornerRadius = trackH / 2
        box.addSublayer(gaugeTrack)

        let gaugeFill = CALayer()
        let fillW = max(trackH, trackW * CGFloat(state.progressToBreakEven))
        gaugeFill.frame = CGRect(x: 0, y: 0, width: fillW, height: trackH)
        gaugeFill.backgroundColor = (state.isProfitable
            ? UIColor(red: 0.20, green: 0.83, blue: 0.60, alpha: 1)
            : UIColor(red: 0.96, green: 0.62, blue: 0.04, alpha: 1)).cgColor
        gaugeFill.cornerRadius = trackH / 2
        gaugeTrack.addSublayer(gaugeFill)

        addText(
            line2,
            yFromTop: 76,
            fontSize: 20,
            bold: true,
            color: state.isProfitable
                ? UIColor(red: 0.20, green: 0.83, blue: 0.60, alpha: 1)
                : UIColor(red: 0.97, green: 0.44, blue: 0.44, alpha: 1)
        )
        addText(line3, yFromTop: 112, fontSize: 13.5, bold: false, color: UIColor(white: 0.80, alpha: 1))

        return box
    }

    static func saveVideoToPhotosLibrary(url: URL) async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return false }
        return await withCheckedContinuation { continuation in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }) { success, _ in
                continuation.resume(returning: success)
            }
        }
    }
}
