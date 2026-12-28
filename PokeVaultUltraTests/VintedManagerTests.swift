import XCTest
@testable import PokeVaultUltra

final class VintedManagerTests: XCTestCase {

    func testOfferAdvisorAcceptCounterDecline() {
        let accept = VintedOfferAdvisor.evaluate(offerEUR: 18, listPriceEUR: 20, purchaseEUR: 8, isPersonal: false)
        XCTAssertEqual(accept.decision, .accept)

        let counter = VintedOfferAdvisor.evaluate(offerEUR: 14.5, listPriceEUR: 20, purchaseEUR: 8, isPersonal: false)
        XCTAssertEqual(counter.decision, .counter)
        XCTAssertNotNil(counter.counterEUR)
        XCTAssertGreaterThanOrEqual(counter.counterEUR ?? 0, counter.floorEUR)

        let decline = VintedOfferAdvisor.evaluate(offerEUR: 8, listPriceEUR: 20, purchaseEUR: 8, isPersonal: false)
        XCTAssertEqual(decline.decision, .decline)
    }

    func testOfferAdvisorPersonalHasNoURSSAF() {
        let perso = VintedOfferAdvisor.evaluate(offerEUR: 10, listPriceEUR: 10, purchaseEUR: 5, supplyEUR: 0.4, isPersonal: true)
        let pro = VintedOfferAdvisor.evaluate(offerEUR: 10, listPriceEUR: 10, purchaseEUR: 5, supplyEUR: 0.4, urssafRatePercent: 12.3, isPersonal: false)
        XCTAssertGreaterThan(perso.netProfitEUR, pro.netProfitEUR)
        XCTAssertEqual(perso.netProfitEUR, 4.6, accuracy: 0.01)
    }

    func testBundleProrataSumsToFinalPrice() {
        let a = StockItem(name: "Dracaufeu", targetSalePriceUnit: 30)
        let b = StockItem(name: "Pikachu", targetSalePriceUnit: 10)
        let c = StockItem(name: "Ectoplasma", targetSalePriceUnit: 15)
        let quote = VintedBundleBuilder.quote(items: [a, b, c], discountPercent: 10, isPersonal: true)
        let sum = quote.perItemPriceEUR.values.reduce(0, +)
        XCTAssertEqual(sum, quote.finalPriceEUR, accuracy: 0.01)
        XCTAssertEqual(VintedBundleBuilder.suggestedDiscount(for: 2), 5)
        XCTAssertEqual(VintedBundleBuilder.suggestedDiscount(for: 3), 10)
        XCTAssertEqual(VintedBundleBuilder.suggestedDiscount(for: 5), 15)
    }

    func testBundleDetectsMixedWorkspaces() {
        let a = StockItem(name: "ProCard")
        a.isPersonal = false
        let b = StockItem(name: "PersoCard")
        b.isPersonal = true
        XCTAssertTrue(VintedBundleBuilder.hasMixedWorkspaces([a, b]))
        XCTAssertFalse(VintedBundleBuilder.hasMixedWorkspaces([a]))
    }

    func testTemplatesSealedNeverContainsCarte() {
        let etb = StockItem(itemType: .sealedProduct, name: "ETB 151", setName: "151", sealedCategory: .etb)
        let rendered = VintedListingTemplates.render(item: etb, kind: .auto)
        XCTAssertFalse(rendered.title.lowercased().contains("carte"))
        XCTAssertLessThanOrEqual(rendered.title.count, 100)
    }

    func testTemplatesGradedIncludesCompanyAndGrade() {
        let slab = StockItem(itemType: .gradedCard, name: "Noctali VMAX", setName: "Évolution Céleste", gradingCompany: .psa, gradeValue: "10")
        let rendered = VintedListingTemplates.render(item: slab, kind: .auto)
        XCTAssertTrue(rendered.title.contains("PSA 10"))
    }

    func testRelistLoweredPriceNeverBelowFloor() {
        XCTAssertEqual(VintedRelistPlanner.loweredPrice(currentEUR: 3, percent: 10, floorEUR: 5), 3)
        XCTAssertLessThanOrEqual(VintedRelistPlanner.loweredPrice(currentEUR: 1.25, percent: 10, floorEUR: 0), 1.25)
        let lowered = VintedRelistPlanner.loweredPrice(currentEUR: 10, percent: 10, floorEUR: 9.50)
        XCTAssertGreaterThanOrEqual(lowered, 9.50)
    }

    func testShippingPlannerSkipsWeekend() {
        // Friday 2026-12-18 + 2 business days -> Tuesday 2026-12-22
        var comps = DateComponents(year: 2026, month: 12, day: 18, hour: 12)
        let friday = Calendar.current.date(from: comps)!
        let due = VintedShippingPlanner.addBusinessDays(2, to: friday)
        let dueComps = Calendar.current.dateComponents([.year, .month, .day, .weekday], from: due)
        XCTAssertEqual(dueComps.day, 22)
        XCTAssertEqual(dueComps.weekday, 3) // Tuesday
    }

    func testEmailParserExtractsOrderRef() {
        let mail = """
        Bravo ! Tu as vendu un article sur Vinted.
        Article : Dracaufeu ex 199/165 151 FR
        Montant : 149,90 €
        Acheteur : poke_fan94
        Commande #VNT987654
        """
        let parsed = EmailSaleParserService.parse(emailText: mail)
        XCTAssertNotNil(parsed)
        XCTAssertEqual(parsed?.channel, .vinted)
        XCTAssertEqual(parsed?.amountEUR ?? 0, 149.90, accuracy: 0.01)
        XCTAssertEqual(parsed?.buyerName, "poke_fan94")
        XCTAssertEqual(parsed?.orderRef, "VNT987654")
    }

    @MainActor
    func testReplyRenderSubstitutesAndCleans() {
        let reply = VintedReply(title: "Test", category: "Négociation", body: "Bonjour {prenom}, je propose {contre_offre} pour {nom}.")
        let msg = VintedReplyLibrary.render(reply, context: VintedReplyContext(buyerName: "Lucas", itemName: "Mew ex", counterEUR: 19.90))
        XCTAssertTrue(msg.contains("Lucas"))
        XCTAssertTrue(msg.contains("Mew ex"))
        XCTAssertFalse(msg.contains("{"))
    }
}
