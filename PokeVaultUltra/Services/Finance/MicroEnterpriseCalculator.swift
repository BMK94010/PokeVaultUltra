import Foundation

struct MicroEnterpriseSummary: Sendable {
    let monthlyRevenueEUR: Double
    let annualRevenueEUR: Double
    let urssafRatePercent: Double
    let monthlyURSSAFEUR: Double
    let annualURSSAFEUR: Double
    let monthlyNetAfterTaxEUR: Double
    let annualCeilingEUR: Double
    let ceilingUsageRatio: Double
}

enum MicroEnterpriseCalculator {
    /// Standard French micro-entreprise commercial sales ceiling (achat-revente).
    static let standardSalesCeilingEUR: Double = 188_700.0
    static let defaultURSSAFRatePercent: Double = 12.3

    static func summarize(
        sales: [SaleRecord],
        urssafRatePercent: Double = defaultURSSAFRatePercent,
        referenceDate: Date = Date()
    ) -> MicroEnterpriseSummary {
        let calendar = Calendar.current
        let currentYear = calendar.component(.year, from: referenceDate)
        let currentMonth = calendar.component(.month, from: referenceDate)

        let yearSales = sales.filter { calendar.component(.year, from: $0.date) == currentYear }
        let monthSales = yearSales.filter { calendar.component(.month, from: $0.date) == currentMonth }

        let monthlyRev = monthSales.reduce(0.0) { $0 + $1.grossAmountEUR }
        let annualRev = yearSales.reduce(0.0) { $0 + $1.grossAmountEUR }

        let monthlyURSSAF = monthlyRev * (urssafRatePercent / 100.0)
        let annualURSSAF = annualRev * (urssafRatePercent / 100.0)

        let monthlyNet = monthSales.reduce(0.0) {
            $0 + $1.netProfitAfterURSSAF(ratePercent: urssafRatePercent)
        }

        return MicroEnterpriseSummary(
            monthlyRevenueEUR: monthlyRev,
            annualRevenueEUR: annualRev,
            urssafRatePercent: urssafRatePercent,
            monthlyURSSAFEUR: monthlyURSSAF,
            annualURSSAFEUR: annualURSSAF,
            monthlyNetAfterTaxEUR: monthlyNet,
            annualCeilingEUR: standardSalesCeilingEUR,
            ceilingUsageRatio: min(1.0, annualRev / standardSalesCeilingEUR)
        )
    }

    /// Pro sales of the period containing `now`: the amount to declare is the sum of their gross amounts.
    static func proSales(_ sales: [SaleRecord], inSame component: Calendar.Component,
                         as now: Date = Date(), calendar: Calendar = .current) -> [SaleRecord] {
        sales.filter { !$0.isPersonal && calendar.isDate($0.date, equalTo: now, toGranularity: component) }
    }
}
