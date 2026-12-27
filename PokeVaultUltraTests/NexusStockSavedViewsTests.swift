import XCTest
@testable import PokeVaultUltra

final class NexusStockSavedViewsTests: XCTestCase {
    private func view(_ name: String, filter: String = "all") -> NexusStockSavedView {
        NexusStockSavedView(name: name, filterRaw: filter, sortRaw: "value", layoutRaw: "grid", query: "")
    }

    func testRoundTrip() {
        let views = [view("À photographier", filter: "noPhoto")]
        XCTAssertEqual(NexusStockSavedViews.decode(NexusStockSavedViews.encode(views)), views)
        XCTAssertTrue(NexusStockSavedViews.decode("pas du json").isEmpty)
    }

    func testSameNameReplacesAndBlankIsIgnored() {
        var views = NexusStockSavedViews.adding(view("Dormant"), to: [])
        views = NexusStockSavedViews.adding(view(" dormant ", filter: "noPhoto"), to: views)
        XCTAssertEqual(views.count, 1)
        XCTAssertEqual(views[0].filterRaw, "noPhoto")
        XCTAssertEqual(views[0].name, "dormant")
        XCTAssertEqual(NexusStockSavedViews.adding(view("   "), to: views), views)
    }

    func testLimitDropsOldest() {
        var views: [NexusStockSavedView] = []
        for i in 0...NexusStockSavedViews.limit { views = NexusStockSavedViews.adding(view("Vue \(i)"), to: views) }
        XCTAssertEqual(views.count, NexusStockSavedViews.limit)
        XCTAssertEqual(views.first?.name, "Vue 1")
    }
}
