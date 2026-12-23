import XCTest
@testable import PokeVaultUltra

final class V21EnginesTests: XCTestCase {

    func testPsychologicalRounding() {
        XCTAssertEqual(SmartRepricingEngine.psychologicalRound(4.20), 4.50, accuracy: 0.001)
        XCTAssertEqual(SmartRepricingEngine.psychologicalRound(4.70), 4.90, accuracy: 0.001)
        XCTAssertEqual(SmartRepricingEngine.psychologicalRound(23.40), 23.90, accuracy: 0.001)
    }

    func testFloorPriceIncludesPackagingAndMargin() {
        let rule = RepricingRule(minNetMarginPercent: 10, packagingCostEUR: 1)
        XCTAssertEqual(SmartRepricingEngine.floorPrice(purchaseEUR: 9, rule: rule), 11, accuracy: 0.001)
    }

    func testRepricingRuleRoundTrip() {
        var rule = RepricingRule()
        rule.firstDropAfterDays = 21
        XCTAssertEqual(RepricingRule.decode(rule.encoded()), rule)
        XCTAssertEqual(RepricingRule.decode(Data()), RepricingRule())
    }

    func testDAC7Thresholds() {
        let below = FiscalSummary(year: 2026, salesCount: 29, grossEUR: 1_999, purchaseCostEUR: 0, feesEUR: 0,
                                  netBeforeContributionsEUR: 0, contributionsEUR: 0)
        XCTAssertFalse(below.reachesDAC7)
        let above = FiscalSummary(year: 2026, salesCount: 30, grossEUR: 100, purchaseCostEUR: 0, feesEUR: 0,
                                  netBeforeContributionsEUR: 0, contributionsEUR: 0)
        XCTAssertTrue(above.reachesDAC7)
    }

    func testLegacyMatchRuleDecodesToJapanese() throws {
        let decoded = try JSONDecoder().decode([VintedUserTemplate.MatchRule].self, from: Data(#"["Coréenne KR","Scellé"]"#.utf8))
        XCTAssertEqual(decoded, [.japanese, .sealed])
    }
}
