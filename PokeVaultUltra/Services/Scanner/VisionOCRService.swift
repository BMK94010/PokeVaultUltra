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

        // Regex for Pokémon card numbers (ME / SV / SM / XY prioritized, plus TG/GG/RC)
        let numberPatterns = [
            #"\b(TG\d{1,2}/TG\d{1,2}|GG\d{1,2}/GG\d{1,2}|RC\d{1,2}/RC\d{1,2})\b"#,
            #"\b(MEP|SVP|SMP|XYP|BWP|SWSH|SM|ME|SV|XY|BW)\s?\d{2,4}\b"#,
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

    /// Single-pass Vision execution: runs rectangle alignment + OCR together (~2.5x faster on live camera).
    static func recognizeAndDetectCard(
        in cgImage: CGImage,
        fastMode: Bool = true
    ) async -> (aligned: Bool, extraction: OCRCardExtraction) {
        await withCheckedContinuation { continuation in
            let rectRequest = VNDetectRectanglesRequest()
            rectRequest.maximumObservations = 1
            rectRequest.minimumAspectRatio = 0.55
            rectRequest.maximumAspectRatio = 0.85
            rectRequest.minimumConfidence = 0.60

            let textRequest = VNRecognizeTextRequest()
            textRequest.recognitionLevel = fastMode ? .fast : .accurate
            textRequest.usesLanguageCorrection = false
            textRequest.recognitionLanguages = ["fr-FR", "en-US"]

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([rectRequest, textRequest])
                let rects = (rectRequest.results as? [VNRectangleObservation]) ?? []
                let obs = (textRequest.results as? [VNRecognizedTextObservation]) ?? []
                let lines = obs.compactMap { $0.topCandidates(1).first?.string }
                continuation.resume(returning: (!rects.isEmpty, parseCardLines(lines)))
            } catch {
                continuation.resume(returning: (false, OCRCardExtraction(candidateName: nil, cardNumber: nil, rawLines: [])))
            }
        }
    }

    static func recognizeCard(in cgImage: CGImage) async -> OCRCardExtraction {
        await recognizeAndDetectCard(in: cgImage, fastMode: false).extraction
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
