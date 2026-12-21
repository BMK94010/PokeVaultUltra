import Foundation
import UIKit
import Vision
import CoreImage
import ImageIO
import UniformTypeIdentifiers

// MARK: - Local Card Pre-Processor (< 60ms on Apple Silicon: Crop + ROI OCR + 64-bit dHash + HEIC < 80KB)

struct PreProcessedCardPayload: Sendable {
    let ocrName: String
    let ocrNumber: String
    let ocrRaw: String
    let pHashHex: String
    let compressedData: Data
    let isHEIC: Bool
    let processingTimeMs: Int
}

enum CardPreProcessor {
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    /// Runs completely off the main thread so 60fps camera preview never drops frames.
    static func process(image: UIImage) async -> PreProcessedCardPayload {
        await Task.detached(priority: .userInitiated) {
            let start = Date()
            let cropped = detectAndPerspectiveCrop(image: image) ?? image
            let resized = resize(image: cropped, maxHeight: 512)
            let pHash = computeArtworkDHash(image: resized)
            let (name, number, raw) = runTargetedROIOCR(image: resized)
            let (data, isHEIC) = encodeCompact(image: resized, quality: 0.65)
            let elapsed = max(1, Int(Date().timeIntervalSince(start) * 1000))
            return PreProcessedCardPayload(
                ocrName: name,
                ocrNumber: number,
                ocrRaw: raw,
                pHashHex: pHash,
                compressedData: data,
                isHEIC: isHEIC,
                processingTimeMs: elapsed
            )
        }.value
    }

    /// Isolates the Pokémon card rectangle and corrects perspective with CIPerspectiveCorrection.
    private static func detectAndPerspectiveCrop(image: UIImage) -> UIImage? {
        guard let cg = image.cgImage else { return nil }
        let request = VNDetectRectanglesRequest()
        request.minimumAspectRatio = 0.55
        request.maximumAspectRatio = 0.85
        request.minimumConfidence = 0.65
        request.maximumObservations = 1

        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        try? handler.perform([request])
        guard let rect = request.results?.first else { return nil }

        let ci = CIImage(cgImage: cg)
        let w = ci.extent.width
        let h = ci.extent.height
        let tl = CIVector(x: rect.topLeft.x * w, y: rect.topLeft.y * h)
        let tr = CIVector(x: rect.topRight.x * w, y: rect.topRight.y * h)
        let bl = CIVector(x: rect.bottomLeft.x * w, y: rect.bottomLeft.y * h)
        let br = CIVector(x: rect.bottomRight.x * w, y: rect.bottomRight.y * h)

        guard let filter = CIFilter(name: "CIPerspectiveCorrection") else { return nil }
        filter.setValue(ci, forKey: kCIInputImageKey)
        filter.setValue(tl, forKey: "inputTopLeft")
        filter.setValue(tr, forKey: "inputTopRight")
        filter.setValue(bl, forKey: "inputBottomLeft")
        filter.setValue(br, forKey: "inputBottomRight")
        guard let out = filter.outputImage,
              let outCG = ciContext.createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: outCG)
    }

    /// Targeted ROI OCR: top 18% (Pokémon name + HP) and bottom 16% (card number / set code).
    private static func runTargetedROIOCR(image: UIImage) -> (name: String, number: String, raw: String) {
        guard let cg = image.cgImage else { return ("", "", "") }
        let topROI = CGRect(x: 0.05, y: 0.80, width: 0.90, height: 0.18) // Vision origin is bottom-left
        let bottomROI = CGRect(x: 0.02, y: 0.02, width: 0.96, height: 0.16)

        let topText = recognizeText(cgImage: cg, roi: topROI, level: .fast)
        let bottomText = recognizeText(cgImage: cg, roi: bottomROI, level: .accurate)

        let cleanedName = topText
            .components(separatedBy: .newlines)
            .first?
            .replacingOccurrences(of: #"\b\d{2,3}\s*(PV|HP)\b"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let numberRegex = try? NSRegularExpression(pattern: #"[A-Za-z]{0,4}\d{1,4}\s*/\s*[A-Za-z]{0,4}\d{1,4}"#)
        var extractedNumber = ""
        if let regex = numberRegex {
            let ns = bottomText as NSString
            if let match = regex.firstMatch(in: bottomText, range: NSRange(location: 0, length: ns.length)) {
                extractedNumber = ns.substring(with: match.range).replacingOccurrences(of: " ", with: "")
            }
        }
        return (cleanedName, extractedNumber, "\(topText) \(bottomText)".trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private static func recognizeText(
        cgImage: CGImage,
        roi: CGRect,
        level: VNRequestTextRecognitionLevel
    ) -> String {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = level
        req.regionOfInterest = roi
        req.usesLanguageCorrection = false
        req.recognitionLanguages = ["fr-FR", "en-US", "ko-KR", "ja-JP"]
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([req])
        let lines = (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        return lines.joined(separator: " ")
    }

    /// 64-bit Difference Hash (dHash) over the central artwork window (9x8 grayscale grid).
    static func computeArtworkDHash(image: UIImage) -> String {
        guard let cg = image.cgImage else { return "" }
        let width = 9
        let height = 8
        let cropRect = CGRect(
            x: Int(Double(cg.width) * 0.12),
            y: Int(Double(cg.height) * 0.14),
            width: max(9, Int(Double(cg.width) * 0.76)),
            height: max(8, Int(Double(cg.height) * 0.42))
        )
        let source = cg.cropping(to: cropRect) ?? cg

        var pixels = [UInt8](repeating: 0, count: width * height)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return "" }
        ctx.interpolationQuality = .low
        ctx.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))

        var hash: UInt64 = 0
        var bitIndex: UInt64 = 0
        for row in 0..<height {
            for col in 0..<(width - 1) {
                let left = pixels[row * width + col]
                let right = pixels[row * width + col + 1]
                if left > right {
                    hash |= (1 << bitIndex)
                }
                bitIndex += 1
            }
        }
        return String(format: "%016llx", hash)
    }

    private static func resize(image: UIImage, maxHeight: CGFloat) -> UIImage {
        let size = image.size
        guard size.height > maxHeight, size.height > 0 else { return image }
        let scale = maxHeight / size.height
        let target = CGSize(width: round(size.width * scale), height: maxHeight)
        let renderer = UIGraphicsImageRenderer(size: target)
        return renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: target)) }
    }

    /// Prefers HEIC (quality 0.65 -> ~45-75 KB) with JPEG fallback.
    private static func encodeCompact(image: UIImage, quality: CGFloat) -> (Data, Bool) {
        if let cg = image.cgImage {
            let data = NSMutableData()
            if let dest = CGImageDestinationCreateWithData(data, UTType.heic.identifier as CFString, 1, nil) {
                let opts = [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
                CGImageDestinationAddImage(dest, cg, opts)
                if CGImageDestinationFinalize(dest), data.length > 0 {
                    return (data as Data, true)
                }
            }
        }
        return (image.jpegData(compressionQuality: quality) ?? Data(), false)
    }
}
