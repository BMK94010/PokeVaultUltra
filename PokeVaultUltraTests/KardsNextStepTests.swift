import XCTest
@testable import PokeVaultUltra

final class KardsNextStepTests: XCTestCase {
    private let id = UUID()

    func testEachEventProposesItsFollowUp() {
        XCTAssertEqual(KardsNextStep.suggestion(after: .cardScanned(itemID: id))?.action, .takePhoto(itemID: id))
        XCTAssertEqual(KardsNextStep.suggestion(after: .photosLinked(itemID: id))?.action, .prepareListing(itemID: id))
        XCTAssertEqual(KardsNextStep.suggestion(after: .saleRecorded(saleID: id, parcelID: nil))?.action, .createParcel(saleID: id))
        XCTAssertEqual(KardsNextStep.suggestion(after: .parcelCreated(parcelID: id))?.action, .printLabel(parcelID: id))
        XCTAssertEqual(KardsNextStep.suggestion(after: .labelPrinted(parcelID: id))?.action, .markShipped(parcelID: id))
        XCTAssertEqual(KardsNextStep.suggestion(after: .pdfsImported(count: 3))?.action, .printPending(count: 3))
    }

    func testSaleWithParcelSkipsToTheLabel() {
        let parcel = UUID()
        XCTAssertEqual(KardsNextStep.suggestion(after: .saleRecorded(saleID: id, parcelID: parcel))?.action,
                       .printLabel(parcelID: parcel))
    }

    func testNothingIsProposedWithoutATarget() {
        XCTAssertNil(KardsNextStep.suggestion(after: .labelPrinted(parcelID: nil)))
        XCTAssertNil(KardsNextStep.suggestion(after: .pdfsImported(count: 0)))
    }

    func testImportTitleCountsTheLabels() {
        XCTAssertEqual(KardsNextStep.suggestion(after: .pdfsImported(count: 4))?.title, "Imprimer les 4 étiquettes")
        XCTAssertEqual(KardsNextStep.suggestion(after: .pdfsImported(count: 1))?.title, "Imprimer l'étiquette")
    }

    func testStageIsTheFurthestReached() {
        XCTAssertEqual(KardsNextStep.stage(hasPhoto: false, isListed: false, isSold: false, isShipped: false), .scanned)
        XCTAssertEqual(KardsNextStep.stage(hasPhoto: true, isListed: false, isSold: false, isShipped: false), .photographed)
        XCTAssertEqual(KardsNextStep.stage(hasPhoto: false, isListed: true, isSold: false, isShipped: false), .listed)
        XCTAssertEqual(KardsNextStep.stage(hasPhoto: true, isListed: true, isSold: true, isShipped: false), .sold)
        XCTAssertEqual(KardsNextStep.stage(hasPhoto: false, isListed: false, isSold: true, isShipped: true), .shipped)
    }

    func testOnlyTheLastStageHasNoFollowUp() {
        for stage in KardsItemStage.allCases {
            XCTAssertEqual(stage.nextLabel == nil, stage == .shipped)
        }
    }
}
