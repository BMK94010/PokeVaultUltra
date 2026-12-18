import Foundation
import AVFoundation

// MARK: - Live Replay -> Vertical 9:16 MP4 Clips Exporter (v7.1)

enum LiveClipMP4Exporter {
    /// Parses "MM:SS", "HH:MM:SS", or raw seconds string into Double seconds.
    nonisolated static func parseTimecodeSeconds(_ raw: String) -> Double? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        let parts = cleaned.split(separator: ":").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard !parts.isEmpty else { return nil }
        switch parts.count {
        case 1: return max(0, parts[0])
        case 2: return max(0, parts[0] * 60 + parts[1])
        case 3: return max(0, parts[0] * 3600 + parts[1] * 60 + parts[2])
        default: return nil
        }
    }

    /// Exports a real MP4 clip around a timecode (default: -15s to +25s) and saves it to the Cloud Video Library.
    static func exportClip(
        from sourceURL: URL,
        timecodeSeconds: Double,
        title: String,
        preSeconds: Double = 15.0,
        postSeconds: Double = 25.0
    ) async throws -> URL {
        let asset = AVURLAsset(url: sourceURL, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let totalDur = CMTimeGetSeconds(try await asset.load(.duration))
        guard totalDur.isFinite && totalDur > 1.0 else {
            throw InteractiveVideoExportError.invalidDuration
        }

        let startSec = max(0, min(timecodeSeconds - preSeconds, totalDur - 1.0))
        let endSec = min(totalDur, max(startSec + 1.0, timecodeSeconds + postSeconds))
        let range = CMTimeRange(
            start: CMTime(seconds: startSec, preferredTimescale: 600),
            duration: CMTime(seconds: endSec - startSec, preferredTimescale: 600)
        )

        let outURL = SocialVideoCloudStore.videosDirectory
            .appendingPathComponent("pv_liveclip_\(UUID().uuidString.prefix(8)).mp4")
        try? FileManager.default.removeItem(at: outURL)

        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            throw InteractiveVideoExportError.cannotCreateExportSession
        }
        session.outputURL = outURL
        session.outputFileType = .mp4
        session.timeRange = range
        session.shouldOptimizeForNetworkUse = true

        await session.export()

        guard session.status == .completed else {
            try? FileManager.default.removeItem(at: outURL)
            throw InteractiveVideoExportError.exportFailed(session.error?.localizedDescription ?? "Clip export failed")
        }

        await MainActor.run {
            var state = OBSLiveOverlayState()
            state.boosterTitle = title.isEmpty ? "Clip Live OBS" : title
            _ = SocialVideoCloudStore.shared.importVideo(from: outURL, state: state, isEditedWithAI: false)
        }
        return outURL
    }
}
