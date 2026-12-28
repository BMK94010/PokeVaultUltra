import XCTest
@testable import PokeVaultUltra

final class NexusStockSavedViewsTests: XCTestCase {
    private func view(_ name: String, filter: String = "all") -> NexusStockSavedView {
        NexusStockSavedView(name: name, filterRaw: filter, sortRaw: "value", layoutRaw: "grid", query: "")
    }

    func testRoundTrip() {
        let views = [view("À photographier", filter: "noPhoto"), view("Prêtes", filter: "withPhoto")]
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

    func testPhotoFiltersCountOnlyOwnPhotos() throws {
        let catalogueOnly = StockItem(name: "A", setName: "S", quantity: 1, purchasePriceUnit: 1, marketQuoteUnit: 1)
        catalogueOnly.imageURLString = "https://example.com/a.png"
        let mainPhoto = StockItem(name: "B", setName: "S", quantity: 1, purchasePriceUnit: 1, marketQuoteUnit: 1)
        mainPhoto.localImageFilename = "b.jpg"
        let galleryPhoto = StockItem(name: "C", setName: "S", quantity: 1, purchasePriceUnit: 1, marketQuoteUnit: 1)
        catalogueOnly.localImageFilename = ""
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let entry = VaultGalleryPhoto(id: UUID(), filename: "back.jpg", capturedAt: Date(),
                                      linkedStockItemId: galleryPhoto.id, note: "Dos")
        try JSONEncoder().encode([entry]).write(to: url)
        let gallery = VaultPhotoGalleryStore(indexURL: url)
        let items = [catalogueOnly, mainPhoto, galleryPhoto]

        XCTAssertEqual(items.filter { NexusBinderFilter.withPhoto.includes($0, gallery: gallery) }.map(\.name), ["B", "C"])
        XCTAssertEqual(items.filter { NexusBinderFilter.noPhoto.includes($0, gallery: gallery) }.map(\.name), ["A"])
        XCTAssertTrue(NexusBinderFilter.toList.usesPhotos)
        XCTAssertFalse(NexusBinderFilter.toList.isQuickFilter)
        XCTAssertEqual(items.filter { NexusBinderFilter.toList.includes($0, gallery: gallery) }.map(\.name), ["B", "C"])
        mainPhoto.vintedStatus = .online
        XCTAssertEqual(items.filter { NexusBinderFilter.toList.includes($0, gallery: gallery) }.map(\.name), ["C"])
        XCTAssertTrue(gallery.delete(photoId: entry.id))
        XCTAssertFalse(NexusBinderFilter.toList.includes(galleryPhoto, gallery: gallery))
        XCTAssertTrue(NexusBinderFilter.noPhoto.includes(galleryPhoto, gallery: gallery))
        XCTAssertEqual(NexusBinderFilter(rawValue: "withPhoto")?.label, "Avec photos")
        XCTAssertEqual(NexusBinderFilter(rawValue: "noPhoto"), .noPhoto)
    }
}
