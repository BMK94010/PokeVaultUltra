import Foundation
import Vision
import CoreImage
import UIKit

/// On-device Neural Engine & CoreImage intelligence engine for the Pokémon card scanner:
/// 1. Perspective 4-corner dewarping (CIPerspectiveCorrection) + adaptive sleeve anti-glare contrast
/// 2. Laplacian-style frame sharpness gate (rejects blurry live frames)
/// 3. Visual finish heuristic (Holo / Full Art vs Normal) & Language detection (FR/EN/JP/KR)
/// 4. Neural Engine artwork FeaturePrint re-ranker (VNGenerateImageFeaturePrintRequest) with persistent cache
/// 5. Pokémon OCR digit/letter confusion repair & fast Levenshtein fuzzy similarity
/// 6. Multi-frame temporal consensus voter (eliminates jitter & false positives)
/// 7. Persistent local correction memory (learns from manual user overrides)
enum ScannerIntelligenceEngine {
    private static let sharedCIContext = CIContext(options: [.useSoftwareRenderer: false])

    // MARK: - 1. Frame Sharpness Gate (Anti-Blur)

    /// Computes a normalized sharpness score [0...1] on a fast downsampled luminance image.
    /// Live camera frames below ~0.12 are typically motion-blurred and skipped.
    static func estimateSharpness(of cgImage: CGImage) -> Double {
        let ciImage = CIImage(cgImage: cgImage)
        let extent = ciImage.extent
        guard extent.width > 64, extent.height > 64 else { return 1.0 }

        // Downsample to ~160px wide for < 1.5 ms evaluation
        let scale = 160.0 / extent.width
        let resized = ciImage.transformed(by: CGAffineTransform(scaleX: scale, y: scale))

        guard let edges = CIFilter(name: "CIEdges", parameters: [
            kCIInputImageKey: resized,
            kCIInputIntensityKey: 2.0
        ])?.outputImage else {
            return 0.5
        }

        guard let avgFilter = CIFilter(name: "CIAreaAverage", parameters: [
            kCIInputImageKey: edges,
            kCIInputExtentKey: CIVector(cgRect: edges.extent)
        ])?.outputImage else {
            return 0.5
        }

        var pixel = [UInt8](repeating: 0, count: 4)
        sharedCIContext.render(
            avgFilter,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        let luma = (0.299 * Double(pixel[0]) + 0.587 * Double(pixel[1]) + 0.114 * Double(pixel[2])) / 255.0
        return min(1.0, luma * 3.2)
    }

    // MARK: - 2. 4-Corner Perspective Dewarping + Anti-Glare Sleeve Enhancement

    /// Warps a detected card rectangle flat into an upright 630×880 CGImage and applies adaptive
    /// local contrast + subtle unsharp masking to cut through sleeve glare and dark Full Art text.
    static func rectifyAndEnhanceCard(
        from cgImage: CGImage,
        observation rect: VNRectangleObservation
    ) -> CGImage? {
        let ciImage = CIImage(cgImage: cgImage)
        let w = ciImage.extent.width
        let h = ciImage.extent.height
        guard w > 0, h > 0 else { return nil }

        func toCI(_ p: CGPoint) -> CIVector {
            CIVector(x: p.x * w, y: p.y * h)
        }

        guard let perspective = CIFilter(name: "CIPerspectiveCorrection", parameters: [
            kCIInputImageKey: ciImage,
            "inputTopLeft": toCI(rect.topLeft),
            "inputTopRight": toCI(rect.topRight),
            "inputBottomLeft": toCI(rect.bottomLeft),
            "inputBottomRight": toCI(rect.bottomRight)
        ])?.outputImage else {
            return nil
        }

        // Normalize orientation to portrait (63:88 card aspect ratio)
        var oriented = perspective
        if oriented.extent.width > oriented.extent.height {
            oriented = oriented.oriented(.right)
        }

        // Adaptive anti-glare contrast + mild sharpen for crisp small card numbers
        let contrasted = CIFilter(name: "CIColorControls", parameters: [
            kCIInputImageKey: oriented,
            kCIInputContrastKey: 1.18,
            kCIInputSaturationKey: 1.05,
            kCIInputBrightnessKey: 0.02
        ])?.outputImage ?? oriented

        let sharpened = CIFilter(name: "CIUnsharpMask", parameters: [
            kCIInputImageKey: contrasted,
            kCIInputRadiusKey: 1.6,
            kCIInputIntensityKey: 0.55
        ])?.outputImage ?? contrasted

        return sharedCIContext.createCGImage(sharpened, from: sharpened.extent)
    }

    // MARK: - 3. Visual Finish Heuristic (Holo / Full Art vs Normal)

    /// Estimates whether the rectified card has strong holographic / Full Art visual energy
    /// by checking saturation & bright highlight density in the artwork area.
    static func detectLikelyVariant(from rectifiedCard: CGImage) -> CardVariant {
        let ci = CIImage(cgImage: rectifiedCard)
        let ext = ci.extent
        guard ext.width > 40, ext.height > 40 else { return .normal }

        // Crop central artwork band (12%..56% from top in CoreImage bottom-left coords -> y: 44%..88%)
        let artRect = CGRect(
            x: ext.minX + ext.width * 0.10,
            y: ext.minY + ext.height * 0.44,
            width: ext.width * 0.80,
            height: ext.height * 0.44
        )
        let cropped = ci.cropped(to: artRect)
        guard let avg = CIFilter(name: "CIAreaAverage", parameters: [
            kCIInputImageKey: cropped,
            kCIInputExtentKey: CIVector(cgRect: cropped.extent)
        ])?.outputImage else {
            return .normal
        }

        var px = [UInt8](repeating: 0, count: 4)
        sharedCIContext.render(
            avg,
            toBitmap: &px,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        let r = Double(px[0]) / 255.0
        let g = Double(px[1]) / 255.0
        let b = Double(px[2]) / 255.0
        let maxC = max(r, max(g, b))
        let minC = min(r, min(g, b))
        let sat = maxC > 0 ? (maxC - minC) / maxC : 0
        let brightness = (r + g + b) / 3.0

        if sat > 0.42 && brightness > 0.58 {
            return .fullArt
        } else if sat > 0.30 && brightness > 0.48 {
            return .holo
        }
        return .normal
    }

    // MARK: - 4. OCR Digit Confusion Repair & Set Code / HP / Language Extraction

    /// Repairs common Vision OCR confusions inside Pokémon card numbers (e.g. "l99/I65" -> "199/165", "O25/165" -> "025/165")
    /// while preserving alpha prefixes like TG/GG/RC/SVP on both sides of "/".
    static func repairCardNumberOCR(_ raw: String) -> String {
        let trimmed = raw
            .replacingOccurrences(of: " ", with: "")
            .uppercased()

        if trimmed.contains("/") {
            let parts = trimmed.split(separator: "/", maxSplits: 1).map(String.init)
            if parts.count == 2 {
                return "\(repairSingleNumberToken(parts[0]))/\(repairSingleNumberToken(parts[1]))"
            }
        }
        return repairSingleNumberToken(trimmed)
    }

    private static func repairSingleNumberToken(_ token: String) -> String {
        let knownPrefixes = ["SWSH", "SVP", "MEP", "SMP", "XYP", "BWP", "TG", "GG", "RC", "SM", "ME", "SV", "XY", "BW"]
        for prefix in knownPrefixes where token.hasPrefix(prefix) {
            let rest = String(token.dropFirst(prefix.count))
            return prefix + repairDigitsOnly(rest)
        }
        return repairDigitsOnly(token)
    }

    private static func repairDigitsOnly(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        for ch in s {
            switch ch {
            case "O", "Q", "D": out.append("0")
            case "I", "L", "|", "!": out.append("1")
            case "Z": out.append("2")
            case "S": out.append("5")
            case "G": out.append("6")
            case "B": out.append("8")
            default: out.append(ch)
            }
        }
        return out
    }

    /// Extracts HP / PV integer from OCR lines (e.g. "Dracaufeu ex 330 PV" -> 330).
    static func extractHP(from lines: [String]) -> Int? {
        let pattern = #"\b([1-9]\d{1,2})\s?(PV|HP)\b|\b(PV|HP)\s?([1-9]\d{1,2})\b"#
        for line in lines.prefix(6) {
            if let range = line.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
                let digits = String(line[range]).filter(\.isNumber)
                if let val = Int(digits), val >= 30, val <= 400, val % 10 == 0 {
                    return val
                }
            }
        }
        return nil
    }

    /// Extracts 3-letter official Pokémon TCG set code from bottom OCR lines (e.g. MEW, SVI, PAL, OBF, PRE, ME06).
    static func extractSetCode(from lines: [String]) -> String? {
        let knownSetCodes: [String: String] = [
            "MEW": "sv03.5", "SVI": "sv01", "PAL": "sv02", "OBF": "sv03", "PAR": "sv04",
            "PAF": "sv04.5", "TEF": "sv05", "TWM": "sv06", "SFA": "sv06.5", "SCR": "sv07",
            "SSP": "sv08", "PRE": "sv08.5", "JTG": "sv09", "DRI": "sv10",
            "30TH": "30th", "30E": "30th", "30ANS": "30th", "30C": "30th-c",
            "ME1": "me01", "ME2": "me02", "ME3": "me03", "ME4": "me04", "ME5": "me05", "ME6": "me06",
            "ME01": "me01", "ME02": "me02", "ME03": "me03", "ME04": "me04", "ME05": "me05", "ME06": "me06",
            "SUM": "sm1", "GRI": "sm2", "BUS": "sm3", "SLG": "sm3.5", "CIN": "sm4", "UPR": "sm5",
            "FLI": "sm6", "CES": "sm7", "DRM": "sm7.5", "LOT": "sm8", "TEU": "sm9", "UNB": "sm10",
            "UNM": "sm11", "HIF": "sm115", "CEC": "sm12",
            "EVO": "xy12", "STS": "xy11", "FCO": "xy10", "GEN": "g1", "BKP": "xy9", "BKT": "xy8",
            "AOR": "xy7", "ROS": "xy6", "PRC": "xy5", "PHF": "xy4", "FFI": "xy3", "FLF": "xy2"
        ]
        for line in lines.reversed().prefix(6) {
            let tokens = line.uppercased()
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { $0.count >= 3 && $0.count <= 4 }
            for token in tokens {
                if let mapped = knownSetCodes[token] {
                    return mapped
                }
            }
        }
        return nil
    }

    /// Detects card language from OCR text cues (Kana/Kanji -> JP, Hangul -> KR, HP -> EN, PV/accents -> FR).
    static func detectLanguage(from lines: [String]) -> CardLanguage {
        let joined = lines.joined(separator: " ")
        for scalar in joined.unicodeScalars {
            // Hiragana / Katakana
            if (0x3040...0x30FF).contains(scalar.value) {
                return .jp
            }
            // Hangul
            if (0xAC00...0xD7AF).contains(scalar.value) {
                return .kr
            }
        }
        let upper = joined.uppercased()
        if upper.contains(" PV") || upper.contains("PV ") || upper.contains("FAIBLESSE") || upper.contains("RETRAITE") {
            return .fr
        }
        if upper.contains(" HP") || upper.contains("HP ") || upper.contains("WEAKNESS") || upper.contains("RETREAT") {
            return .en
        }
        return .fr
    }

    // MARK: - 5. Fast Levenshtein Fuzzy Similarity

    static func levenshteinSimilarity(_ a: String, _ b: String) -> Double {
        if a == b { return 1.0 }
        let s1 = Array(a)
        let s2 = Array(b)
        let m = s1.count
        let n = s2.count
        guard m > 0 && n > 0 else { return 0.0 }

        var prev = Array(0...n)
        var curr = Array(repeating: 0, count: n + 1)

        for i in 1...m {
            curr[0] = i
            for j in 1...n {
                let cost = s1[i - 1] == s2[j - 1] ? 0 : 1
                curr[j] = min(
                    prev[j] + 1,
                    min(curr[j - 1] + 1, prev[j - 1] + cost)
                )
            }
            swap(&prev, &curr)
        }
        let dist = prev[n]
        return max(0.0, 1.0 - Double(dist) / Double(max(m, n)))
    }

    // MARK: - 6. Neural Engine FeaturePrint Visual Re-Ranking

    /// Detects whether a rectified card has a classic Yellow border (SM / XY / BW) or Silver/Grey border (SV / ME).
    static func detectBorderEra(from rectifiedCard: CGImage) -> String? {
        let ci = CIImage(cgImage: rectifiedCard)
        let ext = ci.extent
        guard ext.width > 60, ext.height > 60 else { return nil }

        // Sample left border strip (first 4% width, middle 50% height)
        let borderRect = CGRect(
            x: ext.minX + ext.width * 0.01,
            y: ext.minY + ext.height * 0.25,
            width: max(4, ext.width * 0.035),
            height: ext.height * 0.50
        )
        let cropped = ci.cropped(to: borderRect)
        guard let avg = CIFilter(name: "CIAreaAverage", parameters: [
            kCIInputImageKey: cropped,
            kCIInputExtentKey: CIVector(cgRect: cropped.extent)
        ])?.outputImage else {
            return nil
        }

        var px = [UInt8](repeating: 0, count: 4)
        sharedCIContext.render(
            avg,
            toBitmap: &px,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        let r = Double(px[0]) / 255.0
        let g = Double(px[1]) / 255.0
        let b = Double(px[2]) / 255.0
        // Classic Pokémon yellow border has high R & G and significantly lower B
        if r > 0.65 && g > 0.55 && (r - b) > 0.28 {
            return "yellow"
        }
        // Modern SV/ME silver-grey border is neutral (R ≈ G ≈ B)
        if abs(r - g) < 0.10 && abs(g - b) < 0.10 && r > 0.45 {
            return "silver"
        }
        return nil
    }

    /// Detects graded slab labels (PSA / PCA / BGS / CGC) + grade + certification number from OCR lines.
    static func extractGradedSlabInfo(from lines: [String]) -> (company: GradingCompany, grade: String, certNumber: String?)? {
        let joined = lines.joined(separator: " ").uppercased()
        let company: GradingCompany?
        if joined.contains("PSA") || joined.contains("GEM MT") { company = .psa }
        else if joined.contains("PCA") { company = .pca }
        else if joined.contains("BGS") || joined.contains("BECKETT") { company = .bgs }
        else if joined.contains("CGC") { company = .cgc }
        else { company = nil }

        guard let company else { return nil }

        let gradePattern = #"\b(10|9\.5|9|8\.5|8|7\.5|7)\b"#
        let certPattern = #"\b\d{7,10}\b"#
        let grade = joined.range(of: gradePattern, options: .regularExpression).map { String(joined[$0]) } ?? "10"
        let cert = joined.range(of: certPattern, options: .regularExpression).map { String(joined[$0]) }
        return (company, grade, cert)
    }

    /// Generates an Apple Vision Neural Engine FeaturePrint for a card image.
    static func featurePrint(for cgImage: CGImage) -> VNFeaturePrintObservation? {
        let request = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
            return request.results?.first as? VNFeaturePrintObservation
        } catch {
            return nil
        }
    }
}

// MARK: - Persistent FeaturePrint Visual Re-Ranker Actor

actor NeuralArtworkReranker {
    static let shared = NeuralArtworkReranker()
    private var printCache: [String: VNFeaturePrintObservation] = [:]

    /// Visually re-ranks up to 3 close candidates against the rectified camera frame using Apple's Neural Engine.
    func rerank(
        candidates: [MatchedCardCandidate],
        againstRectifiedCard rectifiedCG: CGImage
    ) async -> MatchedCardCandidate? {
        guard candidates.count > 1,
              let queryPrint = ScannerIntelligenceEngine.featurePrint(for: rectifiedCG) else {
            return candidates.first
        }

        var bestCandidate = candidates[0]
        var bestCombinedScore = -Double.infinity

        for candidate in candidates.prefix(3) {
            var visualBonus = 0.0
            if let refPrint = await loadFeaturePrint(for: candidate) {
                var distance: Float = 999
                if (try? queryPrint.computeDistance(&distance, to: refPrint)) != nil {
                    // VNFeaturePrint distance typically ranges 0.0 (identical) to ~1.5 (different)
                    let similarity = max(0.0, 1.0 - Double(distance) / 1.4)
                    visualBonus = similarity * 0.35
                }
            }
            let combined = candidate.confidenceScore * 0.65 + visualBonus
            if combined > bestCombinedScore {
                bestCombinedScore = combined
                bestCandidate = MatchedCardCandidate(
                    id: candidate.id,
                    name: candidate.name,
                    setName: candidate.setName,
                    setId: candidate.setId,
                    cardNumber: candidate.cardNumber,
                    rarity: candidate.rarity,
                    imageURL: candidate.imageURL,
                    estimatedEUR: candidate.estimatedEUR,
                    confidenceScore: min(0.99, max(candidate.confidenceScore, combined))
                )
            }
        }
        return bestCandidate
    }

    private func loadFeaturePrint(for candidate: MatchedCardCandidate) async -> VNFeaturePrintObservation? {
        if let cached = printCache[candidate.id] {
            return cached
        }
        guard let urlStr = candidate.imageURL, let url = URL(string: urlStr) else {
            return nil
        }
        guard let (data, _) = try? await URLSession.shared.data(from: url),
              let uiImage = UIImage(data: data),
              let cg = uiImage.cgImage,
              let fp = ScannerIntelligenceEngine.featurePrint(for: cg) else {
            return nil
        }
        if printCache.count > 180 {
            printCache.removeAll()
        }
        printCache[candidate.id] = fp
        return fp
    }
}

// MARK: - Multi-Frame Temporal Consensus Voter

struct MultiFrameConsensusVoter: Sendable {
    private struct Vote: Sendable {
        let candidate: MatchedCardCandidate
        let timestamp: Date
    }

    private var window: [Vote] = []
    private let windowDuration: TimeInterval = 1.8
    private let maxVotes: Int = 4

    /// Records a new frame's candidate and returns a locked consensus winner when:
    /// - Confidence is already >= 0.90 (exact number + name match), OR
    /// - At least 2 recent frames agree on the exact same card ID.
    mutating func vote(for candidate: MatchedCardCandidate, now: Date = Date()) -> MatchedCardCandidate? {
        window.removeAll { now.timeIntervalSince($0.timestamp) > windowDuration }
        window.append(Vote(candidate: candidate, timestamp: now))
        if window.count > maxVotes {
            window.removeFirst(window.count - maxVotes)
        }

        if candidate.confidenceScore >= 0.90 {
            return candidate
        }

        let grouped = Dictionary(grouping: window) { $0.candidate.id }
        if let top = grouped.max(by: { $0.value.count < $1.value.count }), top.value.count >= 2 {
            let bestInGroup = top.value.max(by: { $0.candidate.confidenceScore < $1.candidate.confidenceScore })!.candidate
            let boosted = min(0.99, bestInGroup.confidenceScore + 0.08)
            return MatchedCardCandidate(
                id: bestInGroup.id,
                name: bestInGroup.name,
                setName: bestInGroup.setName,
                setId: bestInGroup.setId,
                cardNumber: bestInGroup.cardNumber,
                rarity: bestInGroup.rarity,
                imageURL: bestInGroup.imageURL,
                estimatedEUR: bestInGroup.estimatedEUR,
                confidenceScore: boosted
            )
        }
        return nil
    }

    mutating func reset() {
        window.removeAll()
    }
}

// MARK: - Local Correction Memory (Learns from User Manual Fixes)

enum ScannerCorrectionMemory {
    private static let storageKey = "pv.scanner.learnedCorrections"

    static func signature(for extraction: OCRCardExtraction) -> String? {
        let name = (extraction.candidateName ?? "").normalizedForSearch
        let num = (extraction.cardNumber ?? "").uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let key = "\(name)|\(num)"
        return key == "|" ? nil : key
    }

    static func remember(signature: String, cardId: String) {
        guard !signature.isEmpty, !cardId.isEmpty else { return }
        var dict = UserDefaults.standard.dictionary(forKey: storageKey) as? [String: String] ?? [:]
        dict[signature] = cardId
        UserDefaults.standard.set(dict, forKey: storageKey)
    }

    static func lookupCardId(for signature: String) -> String? {
        let dict = UserDefaults.standard.dictionary(forKey: storageKey) as? [String: String]
        return dict?[signature]
    }

    static func clearAll() {
        UserDefaults.standard.removeObject(forKey: storageKey)
    }
}
