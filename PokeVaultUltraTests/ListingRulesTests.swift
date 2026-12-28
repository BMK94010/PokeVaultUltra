import XCTest
@testable import PokeVaultUltra

final class ListingRulesTests: XCTestCase {
    private func item(value: Double = 20, quantity: Int = 1, personal: Bool = false,
                      configure: (StockItem) -> Void = { _ in }) -> StockItem {
        let item = StockItem(name: "Carte", setName: "151", quantity: quantity, purchasePriceUnit: 1, marketQuoteUnit: value)
        item.isPersonal = personal
        configure(item)
        return item
    }

    @MainActor
    func testDiscountCannotIncreaseSmallPrices() {
        for price in [0.9, 1, 1.1, 2.2, 3, 12.49] {
            let result = RepricingEngineView.discountedPrice(price, percent: 5, endingIn90: true)
            XCTAssertLessThanOrEqual(result, price)
        }
        XCTAssertEqual(RepricingEngineView.discountedPrice(10, percent: 10, endingIn90: false), 9)
    }

    @MainActor
    func testRepricingIncludesOverlappingSuggestionsOnceEach() {
        let cutoff = Date()
        let both = item { $0.updatedAt = cutoff.addingTimeInterval(-1); $0.targetSalePriceUnit = 10 }
        let neither = item { $0.updatedAt = cutoff; $0.targetSalePriceUnit = 17 }
        let (stale, low) = RepricingEngineView.suggestions([both, neither], before: cutoff)
        XCTAssertEqual(stale.map(\.id), [both.id])
        XCTAssertEqual(low.map(\.id), [both.id])
    }

    func testEveryPlatformCountsAsListed() {
        XCTAssertFalse(item().isListedForSale)
        XCTAssertTrue(item { $0.isListedOnVinted = true }.isListedForSale)
        XCTAssertTrue(item { $0.isListedOnCardmarket = true }.isListedForSale)
        XCTAssertTrue(item { $0.isListedOnLeboncoin = true }.isListedForSale)
        XCTAssertTrue(item { $0.isListedInShop = true }.isListedForSale)
    }

    func testNeedsListingRule() {
        XCTAssertFalse(item().needsListing)
        XCTAssertTrue(item(value: 3) { $0.localImageFilename = "recto.jpg" }.needsListing)
        XCTAssertTrue(item(value: 0) { $0.localImageFilename = "recto.jpg" }.needsListing)
        XCTAssertFalse(item(quantity: 0) { $0.localImageFilename = "recto.jpg" }.needsListing)
        XCTAssertFalse(item(personal: true) { $0.localImageFilename = "recto.jpg" }.needsListing)
        XCTAssertFalse(item { $0.localImageFilename = "recto.jpg"; $0.isListedOnLeboncoin = true }.needsListing)
        XCTAssertFalse(item { $0.localImageFilename = "recto.jpg"; $0.isListedInShop = true }.needsListing)
    }

    func testBinderFilterAndFeedShareTheRule() {
        let ready = item(value: 3) { $0.localImageFilename = "recto.jpg" }
        let items = [item(), ready, item { $0.isListedOnLeboncoin = true }, item(personal: true)]
        XCTAssertEqual(items.filter(NexusBinderFilter.toList.includes).map(\.id), [ready.id])
        XCTAssertEqual(items.filter(NexusBinderFilter.listed.includes).count, 1)
        let tasks = NexusFeedEngine.tasks(items: items, parcels: [], sales: [], failedPhotos: 0,
                                          lastGmailSync: nil, workspace: .all)
        XCTAssertEqual(tasks.first { $0.kind == .list }?.count, 1)
    }

    func testSalesOfMonthUseCalendarMonthAndWorkspace() {
        let calendar = Calendar(identifier: .gregorian)
        let reference = calendar.date(from: DateComponents(year: 2026, month: 12, day: 15))!
        let inMonth = SaleRecord(date: calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 1))!)
        let previous = SaleRecord(date: calendar.date(from: DateComponents(year: 2026, month: 11, day: 30, hour: 23))!)
        let next = SaleRecord(date: calendar.date(from: DateComponents(year: 2027, month: 1, day: 2))!)
        let personal = SaleRecord(date: reference)
        personal.isPersonal = true
        let sales = [inMonth, previous, next, personal]
        XCTAssertEqual(sales.inMonth(of: reference, workspace: .pro, calendar: calendar).map(\.id), [inMonth.id])
        XCTAssertEqual(sales.inMonth(of: reference, workspace: .all, calendar: calendar).count, 2)
        XCTAssertTrue(inMonth.isInSameMonth(as: reference, calendar: calendar))
    }
}
