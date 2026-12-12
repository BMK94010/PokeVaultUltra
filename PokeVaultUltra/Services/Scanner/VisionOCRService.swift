import Foundation
import Vision
import CoreImage
import UIKit

struct OCRCardExtraction: Sendable, Equatable {
    let candidateName: String?
    let cardNumber: String?
    let rawLines: [String]
}

struct DetectedBarcodeResult: Sendable, Equatable {
    let payload: String
    let symbology: String
}

enum VisionOCRService {
    /// Extracts card name (top region) and card number (bottom region) from raw OCR lines.
    static func parseCardLines(_ lines: [String]) -> OCRCardExtraction {
        let cleaned = lines
            .map(\.cleanedOCR)
            .filter { !$0.isEmpty }

        // Regex for Pokémon card numbers: 199/165, 025/198, SVP 085, SWSH262, TG12/TG30, GG45/GG70, RC12/RC32
        let numberPatterns = [
            #"\b(TG\d{1,2}/TG\d{1,2}|GG\d{1,2}/GG\d{1,2}|RC\d{1,2}/RC\d{1,2})\b"#,
            #"\b(SVP|SWSH|SM|XY|BW)\s?\d{2,4}\b"#,
            #"\b\d{1,3}\s?/\s?\d{2,3}\b"#
        ]

        var detectedNumber: String? = nil
        for line in cleaned.reversed() {
            for pattern in numberPatterns {
                if let range = line.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
                    detectedNumber = String(line[range])
                        .replacingOccurrences(of: " ", with: "")
                        .uppercased()
                    break
                }
            }
            if detectedNumber != nil { break }
        }

        // Ignore noise words like "BASE", "NIV.", "PV", "HP", "STAGE" (avoid matching "Évoli")
        let noiseWords: Set<String> = ["base", "niv", "stage", "phase", "niveau", "evolution", "evolue", "talent", "attaque"]
        var candidateName: String? = nil
        for line in cleaned.prefix(5) {
            let compactUpper = line.replacingOccurrences(of: " ", with: "").uppercased()
            if let detectedNumber, compactUpper == detectedNumber { continue }
            let trimmed = line
                .replacingOccurrences(of: #"\b\d{2,3}\s?(PV|HP)\b"#, with: "", options: [.regularExpression, .caseInsensitive])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let norm = trimmed.normalizedForSearch
            guard norm.count >= 3, !norm.allSatisfy(\.isNumber) else { continue }
            let firstWord = norm.split(separator: " ").first.map(String.init) ?? norm
            if noiseWords.contains(firstWord) { continue }
            candidateName = trimmed
            break
        }

        return OCRCardExtraction(
            candidateName: candidateName,
            cardNumber: detectedNumber,
            rawLines: cleaned
        )
    }

    static func recognizeCard(in cgImage: CGImage) async -> OCRCardExtraction {
        await withCheckedContinuation { continuation in
            let request = VNRecognizeTextRequest { req, _ in
                let observations = (req.results as? [VNRecognizedTextObservation]) ?? []
                let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                continuation.resume(returning: parseCardLines(lines))
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            request.recognitionLanguages = ["fr-FR", "en-US"]

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(returning: OCRCardExtraction(candidateName: nil, cardNumber: nil, rawLines: []))
            }
        }
    }

    static func detectCardRectangles(in cgImage: CGImage, maxCount: Int = 9) async -> [VNRectangleObservation] {
        await withCheckedContinuation { continuation in
            let request = VNDetectRectanglesRequest { req, _ in
                let rects = (req.results as? [VNRectangleObservation]) ?? []
                continuation.resume(returning: rects)
            }
            request.maximumObservations = maxCount
            request.minimumAspectRatio = 0.55
            request.maximumAspectRatio = 0.85
            request.minimumConfidence = 0.65

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(returning: [])
            }
        }
    }

    static func detectBarcodes(in cgImage: CGImage) async -> [DetectedBarcodeResult] {
        await withCheckedContinuation { continuation in
            let request = VNDetectBarcodesRequest { req, _ in
                let obs = (req.results as? [VNBarcodeObservation]) ?? []
                let mapped = obs.compactMap { item -> DetectedBarcodeResult? in
                    guard let payload = item.payloadStringValue, !payload.isEmpty else { return nil }
                    return DetectedBarcodeResult(payload: payload, symbology: item.symbology.rawValue)
                }
                continuation.resume(returning: mapped)
            }
            request.symbologies = [.ean13, .ean8, .upce, .code128, .qr, .pdf417]

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(returning: [])
            }
        }
    }
}
