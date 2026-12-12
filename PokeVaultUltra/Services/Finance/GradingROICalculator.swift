import Foundation

struct GradingROIResult: Sendable {
    let rawValueEUR: Double
    let gradingFeeEUR: Double
    let shippingAndInsuranceEUR: Double
    let estimatedGradedValueEUR: Double
    let netGainEUR: Double
    let roiPercent: Double
    let isWorthGrading: Bool
}

enum GradingROICalculator {
    /// Net Gain = G - (R + F)
    static func evaluate(
        rawValueEUR: Double,
        estimatedGradedValueEUR: Double,
        company: GradingCompany,
        customFeeEUR: Double? = nil,
        shippingAndInsuranceEUR: Double = 12.0
    ) -> GradingROIResult {
        let fee = customFeeEUR ?? company.typicalFeeEUR
        let totalCost = rawValueEUR + fee + shippingAndInsuranceEUR
        let netGain = estimatedGradedValueEUR - totalCost
        let roi = totalCost > 0 ? (netGain / totalCost) * 100.0 : 0.0
        return GradingROIResult(
            rawValueEUR: rawValueEUR,
            gradingFeeEUR: fee,
            shippingAndInsuranceEUR: shippingAndInsuranceEUR,
            estimatedGradedValueEUR: estimatedGradedValueEUR,
            netGainEUR: netGain,
            roiPercent: roi,
            isWorthGrading: netGain > 15.0
        )
    }
}
