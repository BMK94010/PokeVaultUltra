import Foundation
import AVFoundation
import Vision

// MARK: - On-Device Vision Auto-Detector for Video Timeline Hit Markers (v7.3)

enum VideoTimelineAutoDetector {
    /// Samples frames across the video and uses Apple Vision OCR to suggest card-reveal hit markers.
    static func detectSuggestedHits(in videoURL: URL, maxSamples: Int = 28) async -> [TimedHitEvent] {
        let asset = AVURLAsset(url: videoURL)
        guard let durTime = try? await asset.load(.duration) else { return [] }
        let dur = CMTimeGetSeconds(durTime)
        guard dur.isFinite && dur > 1.5 else { return [] }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 540, height: 960)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.25, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.25, preferredTimescale: 600)

        let step = max(1.2, dur / Double(maxSamples))
        var suggested: [TimedHitEvent] = []
        var lastTimestamp: Double = -10.0

        var t: Double = 1.0
        while t < dur - 0.5 {
            let cm = CMTime(seconds: t, preferredTimescale: 600)
            if let cgImage = try? generator.copyCGImage(at: cm, actualTime: nil),
               let detected = recognizeCardSignal(in: cgImage) {
                if (t - lastTimestamp) >= 2.6 {
                    suggested.append(TimedHitEvent(
                        timestamp: t,
                        amountEUR: detected.suggestedPriceEUR,
                        cardName: detected.label
                    ))
                    lastTimestamp = t
                }
            }
            t += step
        }
        return suggested
    }

    private static func recognizeCardSignal(in image: CGImage) -> (label: String, suggestedPriceEUR: Double)? {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .fast
        request.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([request])

        let strings = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        guard !strings.isEmpty else { return nil }
        let joined = strings.joined(separator: " ").uppercased()

        let hasCardNumber = joined.range(of: #"\b\d{2,3}\s*/\s*\d{2,3}\b"#, options: .regularExpression) != nil
        let hasHP = joined.contains("PV") || joined.contains("HP")
        let isUltra = joined.contains("EX") || joined.contains("GX") || joined.contains("VSTAR") || joined.contains("VMAX") || joined.contains("SAR") || joined.contains("SIR")

        guard hasCardNumber || (hasHP && isUltra) else { return nil }

        if isUltra {
            let cleanName = strings.first(where: { $0.count >= 4 && $0.count <= 22 }) ?? "Hit Ultra"
            return (label: cleanName, suggestedPriceEUR: 10.0)
        }
        return (label: "Carte détectée", suggestedPriceEUR: 1.0)
    }
}
