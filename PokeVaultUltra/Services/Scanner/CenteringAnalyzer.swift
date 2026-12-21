import Foundation
import UIKit

// MARK: - Local PSA / PCA Centering Ratio Estimator (L/R & T/B border detection)

struct CenteringReport: Equatable, Sendable {
    let leftRatio: Double
    let rightRatio: Double
    let topRatio: Double
    let bottomRatio: Double
    let estimatedGrade: String

    var leftRightLabel: String {
        "\(Int(round(leftRatio * 100)))/\(Int(round(rightRatio * 100)))"
    }

    var topBottomLabel: String {
        "\(Int(round(topRatio * 100)))/\(Int(round(bottomRatio * 100)))"
    }
}

enum CenteringAnalyzer {
    /// Scans grayscale luminance transitions along the card's outer edges to estimate L/R and T/B border ratios.
    static func analyze(image: UIImage) -> CenteringReport {
        guard let cg = image.cgImage else {
            return CenteringReport(leftRatio: 0.5, rightRatio: 0.5, topRatio: 0.5, bottomRatio: 0.5, estimatedGrade: "PSA 10 Potential")
        }

        let size = 128
        var pixels = [UInt8](repeating: 0, count: size * size)
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(
            data: &pixels,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else {
            return CenteringReport(leftRatio: 0.5, rightRatio: 0.5, topRatio: 0.5, bottomRatio: 0.5, estimatedGrade: "PSA 10 Potential")
        }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: size, height: size))

        func lum(_ x: Int, _ y: Int) -> Int {
            Int(pixels[max(0, min(size - 1, y)) * size + max(0, min(size - 1, x))])
        }

        // Measure edge transition distance from outer border inward (up to 18% of dimension)
        let maxScan = size / 5
        let midY = size / 2
        let midX = size / 2

        let leftBorder = findBorderWidth(maxScan: maxScan) { i in abs(lum(i + 1, midY) - lum(i, midY)) }
        let rightBorder = findBorderWidth(maxScan: maxScan) { i in abs(lum(size - 2 - i, midY) - lum(size - 1 - i, midY)) }
        let topBorder = findBorderWidth(maxScan: maxScan) { i in abs(lum(midX, i + 1) - lum(midX, i)) }
        let bottomBorder = findBorderWidth(maxScan: maxScan) { i in abs(lum(midX, size - 2 - i) - lum(midX, size - 1 - i)) }

        let lrSum = max(1.0, Double(leftBorder + rightBorder))
        let tbSum = max(1.0, Double(topBorder + bottomBorder))

        let leftR = Double(leftBorder) / lrSum
        let rightR = 1.0 - leftR
        let topR = Double(topBorder) / tbSum
        let bottomR = 1.0 - topR

        let worstDeviation = max(abs(leftR - 0.5), abs(topR - 0.5))
        let grade: String = {
            if worstDeviation <= 0.05 { return "PSA 10 Potential" }   // <= 55/45
            if worstDeviation <= 0.10 { return "PSA 9" }              // <= 60/40
            if worstDeviation <= 0.15 { return "PSA 8" }              // <= 65/35
            return "PSA 7 ou moins"
        }()

        return CenteringReport(
            leftRatio: leftR,
            rightRatio: rightR,
            topRatio: topR,
            bottomRatio: bottomR,
            estimatedGrade: grade
        )
    }

    private static func findBorderWidth(maxScan: Int, gradientAt: (Int) -> Int) -> Int {
        var bestIdx = max(4, maxScan / 2)
        var bestGrad = 0
        for i in 2..<maxScan {
            let g = gradientAt(i)
            if g > bestGrad {
                bestGrad = g
                bestIdx = i
            }
        }
        return bestIdx
    }
}
