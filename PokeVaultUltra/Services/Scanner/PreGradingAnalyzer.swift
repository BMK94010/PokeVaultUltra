import Foundation
import CoreImage
import UIKit

struct PreGradingMetrics: Sendable {
    let leftRightRatio: (Int, Int)
    let topBottomRatio: (Int, Int)
    let isPSA10CenteringEligible: Bool
    let summaryText: String
}

enum PreGradingAnalyzer {
    /// Evaluates centering ratios given border measurements in mm or normalized units.
    static func evaluateCentering(left: Double, right: Double, top: Double, bottom: Double) -> PreGradingMetrics {
        let lrTotal = max(0.001, left + right)
        let tbTotal = max(0.001, top + bottom)

        let leftPct = Int(((left / lrTotal) * 100.0).rounded())
        let rightPct = 100 - leftPct
        let topPct = Int(((top / tbTotal) * 100.0).rounded())
        let bottomPct = 100 - topPct

        // PSA 10 front centering tolerance: up to 55/45 (max 60/40)
        let lrMax = max(leftPct, rightPct)
        let tbMax = max(topPct, bottomPct)
        let psa10OK = lrMax <= 55 && tbMax <= 55

        let summary: String
        if psa10OK {
            summary = "Centrage PSA 10 OK (\(leftPct)/\(rightPct) • \(topPct)/\(bottomPct))"
        } else if lrMax <= 60 && tbMax <= 60 {
            summary = "Centrage PSA 9 / 10 limite (\(leftPct)/\(rightPct) • \(topPct)/\(bottomPct))"
        } else {
            summary = "Centrage décalé (\(leftPct)/\(rightPct) • \(topPct)/\(bottomPct))"
        }

        return PreGradingMetrics(
            leftRightRatio: (leftPct, rightPct),
            topBottomRatio: (topPct, bottomPct),
            isPSA10CenteringEligible: psa10OK,
            summaryText: summary
        )
    }

    /// High-contrast CoreImage filter to highlight whitening and micro-scratches on card backs.
    static func applyBackContrastFilter(to image: UIImage) -> UIImage {
        guard let ciImage = CIImage(image: image) else { return image }
        let context = CIContext()
        let filter = CIFilter(name: "CIColorControls")
        filter?.setValue(ciImage, forKey: kCIInputImageKey)
        filter?.setValue(1.85, forKey: kCIInputContrastKey)
        filter?.setValue(0.0, forKey: kCIInputSaturationKey)
        filter?.setValue(-0.05, forKey: kCIInputBrightnessKey)

        guard let output = filter?.outputImage,
              let cg = context.createCGImage(output, from: output.extent) else {
            return image
        }
        return UIImage(cgImage: cg)
    }
}
