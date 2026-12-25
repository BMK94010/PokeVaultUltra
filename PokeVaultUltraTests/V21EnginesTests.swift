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

    func testFiscalRateRespectsSwitchesAndPersoThreshold() {
        let defaults = UserDefaults(suiteName: "V21EnginesTests.fiscal")!
        defaults.removePersistentDomain(forName: "V21EnginesTests.fiscal")
        XCTAssertEqual(KardsFiscalSettings.rate(isPersonal: false, proRate: 12.3, defaults: defaults), 12.3, accuracy: 0.001)
        XCTAssertEqual(KardsFiscalSettings.rate(isPersonal: true, proRate: 12.3, grossAmount: 9_000, defaults: defaults), 0)
        defaults.set(true, forKey: KardsFiscalSettings.persoEnabledKey)
        XCTAssertEqual(KardsFiscalSettings.rate(isPersonal: true, proRate: 12.3, grossAmount: 80, defaults: defaults), 0)
        XCTAssertEqual(KardsFiscalSettings.rate(isPersonal: true, proRate: 12.3, grossAmount: 9_000, defaults: defaults), 6.5, accuracy: 0.001)
        defaults.set(false, forKey: KardsFiscalSettings.proEnabledKey)
        XCTAssertEqual(KardsFiscalSettings.rate(isPersonal: false, proRate: 12.3, defaults: defaults), 0)
    }
}
