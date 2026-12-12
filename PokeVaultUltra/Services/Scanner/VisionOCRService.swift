import Foundation
import Vision
import CoreImage
import UIKit

struct OCRCardExtraction: Sendable, Equatable {
    let candidateName: String?
    let cardNumber: String?
    let rawLines: [String]
    let hp: Int?
    let setCode: String?
    let detectedLanguage: CardLanguage
    let detectedVariant: CardVariant
    let borderEra: String?

    init(
        candidateName: String?,
        cardNumber: String?,
        rawLines: [String],
        hp: Int? = nil,
        setCode: String? = nil,
        detectedLanguage: CardLanguage = .fr,
        detectedVariant: CardVariant = .normal,
        borderEra: String? = nil
    ) {
        self.candidateName = candidateName
        self.cardNumber = cardNumber
        self.rawLines = rawLines
        self.hp = hp
        self.setCode = setCode
        self.detectedLanguage = detectedLanguage
        self.detectedVariant = detectedVariant
        self.borderEra = borderEra
    }
}

struct SmartScanResult: Sendable {
    let aligned: Bool
    let isBlurry: Bool
    let extraction: OCRCardExtraction
    let rectifiedCard: CGImage?
}

struct DetectedBarcodeResult: Sendable, Equatable {
    let payload: String
    let symbology: String
}

enum VisionOCRService {
    /// Extracts card name (top region), repaired card number (bottom region), HP/PV, set code, and language.
    static func parseCardLines(
        _ lines: [String],
        detectedVariant: CardVariant = .normal
    ) -> OCRCardExtraction {
        let cleaned = lines
            .map(\.cleanedOCR)
            .filter { !$0.isEmpty }

        // Regex for Pokémon card numbers (including common OCR digit confusions like O/0, l/I/1)
        let numberPatterns = [
            #"\b(TG[0-9OILSB]{1,2}/TG[0-9OILSB]{1,2}|GG[0-9OILSB]{1,2}/GG[0-9OILSB]{1,2}|RC[0-9OILSB]{1,2}/RC[0-9OILSB]{1,2})\b"#,
            #"\b(MEP|SVP|SMP|XYP|BWP|SWSH|SM|ME|SV|XY|BW)\s?[0-9OILSB]{2,4}\b"#,
            #"\b[0-9OIL]{1,3}\s?/\s?[0-9OIL]{2,3}\b"#
        ]

        var detectedNumber: String? = nil
        for line in cleaned.reversed() {
            for pattern in numberPatterns {
                if let range = line.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
                    let rawNum = String(line[range])
                    let repaired = ScannerIntelligenceEngine.repairCardNumberOCR(rawNum)
                    // Require at least one real digit after repair
                    if repaired.contains(where: \.isNumber) {
                        detectedNumber = repaired
                        break
                    }
                }
            }
            if detectedNumber != nil { break }
        }

        let hp = ScannerIntelligenceEngine.extractHP(from: cleaned)
        let setCode = ScannerIntelligenceEngine.extractSetCode(from: cleaned)
        let language = ScannerIntelligenceEngine.detectLanguage(from: cleaned)

        // Ignore noise words like "BASE", "NIV.", "PV", "HP", "STAGE" (avoid matching "Évoli")
        let noiseWords: Set<String> = [
            "base", "niv", "stage", "phase", "niveau", "evolution", "evolue",
            "talent", "attaque", "dresseur", "objet", "supporter", "stade", "trainer", "item"
        ]
        var candidateName: String? = nil
        for line in cleaned.prefix(6) {
            let compactUpper = line.replacingOccurrences(of: " ", with: "").uppercased()
            if let detectedNumber, compactUpper == detectedNumber { continue }
            let trimmed = line
                .replacingOccurrences(of: #"\b\d{2,3}\s?(PV|HP)\b"#, with: "", options: [.regularExpression, .caseInsensitive])
                .replacingOccurrences(of: #"\b(PV|HP)\s?\d{2,3}\b"#, with: "", options: [.regularExpression, .caseInsensitive])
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
            rawLines: cleaned,
            hp: hp,
            setCode: setCode,
            detectedLanguage: language,
            detectedVariant: detectedVariant
        )
    }

    /// Intelligent Vision pipeline:
    /// 1. Sharpness gate (skips motion-blurred frames in live fastMode)
    /// 2. 4-corner card detection + CIPerspectiveCorrection dewarping + anti-glare contrast enhancement
    /// 3. Zone-weighted OCR (top header for Name/HP + bottom strip for Number/SetCode)
    /// 4. Visual finish heuristic (Normal / Holo / Full Art) + rectified CGImage for Neural Engine FeaturePrint
    static func recognizeCardSmart(
        in cgImage: CGImage,
        fastMode: Bool = true
    ) async -> SmartScanResult {
        if fastMode {
            let sharpness = ScannerIntelligenceEngine.estimateSharpness(of: cgImage)
            if sharpness < 0.08 {
                return SmartScanResult(
                    aligned: false,
                    isBlurry: true,
                    extraction: OCRCardExtraction(candidateName: nil, cardNumber: nil, rawLines: []),
                    rectifiedCard: nil
                )
            }
        }

        return await withCheckedContinuation { continuation in
            let rectRequest = VNDetectRectanglesRequest()
            rectRequest.maximumObservations = 1
            rectRequest.minimumAspectRatio = 0.52
            rectRequest.maximumAspectRatio = 0.88
            rectRequest.minimumConfidence = 0.58

            let initialHandler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            try? initialHandler.perform([rectRequest])
            let detectedRect = (rectRequest.results as? [VNRectangleObservation])?.first

            // Dewarp & enhance the card if 4 corners were found
            let rectified: CGImage? = detectedRect.flatMap {
                ScannerIntelligenceEngine.rectifyAndEnhanceCard(from: cgImage, observation: $0)
            }
            let targetImage = rectified ?? cgImage
            let variant = rectified.map { ScannerIntelligenceEngine.detectLikelyVariant(from: $0) } ?? .normal
            let borderEra = rectified.flatMap { ScannerIntelligenceEngine.detectBorderEra(from: $0) }

            // Run Vision OCR with top-to-bottom spatial sorting (Vision origin is bottom-left)
            let textRequest = VNRecognizeTextRequest()
            textRequest.recognitionLevel = fastMode ? .fast : .accurate
            textRequest.usesLanguageCorrection = false
            textRequest.recognitionLanguages = ["fr-FR", "en-US", "ja-JP", "ko-KR"]

            let ocrHandler = VNImageRequestHandler(cgImage: targetImage, options: [:])
            do {
                try ocrHandler.perform([textRequest])
                let obs = (textRequest.results as? [VNRecognizedTextObservation]) ?? []

                // Sort observations strictly top-to-bottom (highest boundingBox.maxY first)
                let sortedObs = obs.sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }

                // Separate header zone (top 26%) and footer zone (bottom 24%) when rectified
                var prioritizedLines: [String] = []
                if rectified != nil {
                    let topLines = sortedObs
                        .filter { $0.boundingBox.minY >= 0.72 }
                        .compactMap { $0.topCandidates(1).first?.string }
                    let bottomLines = sortedObs
                        .filter { $0.boundingBox.maxY <= 0.28 }
                        .compactMap { $0.topCandidates(1).first?.string }
                    prioritizedLines = topLines + bottomLines
                }

                let allLines = sortedObs.compactMap { $0.topCandidates(1).first?.string }
                let mergedLines = prioritizedLines.isEmpty ? allLines : (prioritizedLines + allLines)
                let parsed = parseCardLines(mergedLines, detectedVariant: variant)
                let extraction = OCRCardExtraction(
                    candidateName: parsed.candidateName,
                    cardNumber: parsed.cardNumber,
                    rawLines: parsed.rawLines,
                    hp: parsed.hp,
                    setCode: parsed.setCode,
                    detectedLanguage: parsed.detectedLanguage,
                    detectedVariant: parsed.detectedVariant,
                    borderEra: borderEra
                )

                continuation.resume(returning: SmartScanResult(
                    aligned: detectedRect != nil,
                    isBlurry: false,
                    extraction: extraction,
                    rectifiedCard: rectified
                ))
            } catch {
                continuation.resume(returning: SmartScanResult(
                    aligned: detectedRect != nil,
                    isBlurry: false,
                    extraction: OCRCardExtraction(candidateName: nil, cardNumber: nil, rawLines: []),
                    rectifiedCard: rectified
                ))
            }
        }
    }

    /// Backwards-compatible wrapper for existing callers.
    static func recognizeAndDetectCard(
        in cgImage: CGImage,
        fastMode: Bool = true
    ) async -> (aligned: Bool, extraction: OCRCardExtraction) {
        let smart = await recognizeCardSmart(in: cgImage, fastMode: fastMode)
        return (smart.aligned, smart.extraction)
    }

    static func recognizeCard(in cgImage: CGImage) async -> OCRCardExtraction {
        await recognizeCardSmart(in: cgImage, fastMode: false).extraction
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
