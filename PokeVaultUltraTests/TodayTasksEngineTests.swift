import XCTest
@testable import PokeVaultUltra

final class TodayTasksEngineTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func daysAgo(_ days: Int) -> Date { now.addingTimeInterval(-Double(days) * 86_400) }

    private func tasks(parcels: [TodayTasksEngine.ParcelFact] = [], labels: Int = 0,
                       sales: [TodayTasksEngine.SaleFact] = [],
                       listings: [TodayTasksEngine.ListingFact] = []) -> [TodayTask] {
        TodayTasksEngine.tasks(parcels: parcels, pendingLabels: labels, sales: sales, listings: listings, now: now)
    }

    func testNothingToDoGivesNoTask() {
        XCTAssertTrue(tasks().isEmpty)
        let upToDate = tasks(
            parcels: [.init(status: .delivered, shippedAt: daysAgo(30)), .init(status: .shipped, shippedAt: daysAgo(2))],
            sales: [.init(date: daysAgo(1), hasParcel: true), .init(date: daysAgo(40), hasParcel: false)],
            listings: [.init(hasPhoto: true, listedAt: daysAgo(3)), .init(hasPhoto: true, listedAt: nil)]
        )
        XCTAssertTrue(upToDate.isEmpty)
    }

    func testParcelsToPackAndLateParcels() {
        let result = tasks(parcels: [
            .init(status: .toPrepare, shippedAt: nil), .init(status: .toPrepare, shippedAt: nil),
            .init(status: .shipped, shippedAt: daysAgo(8)), .init(status: .shipped, shippedAt: daysAgo(6)),
            .init(status: .delivered, shippedAt: daysAgo(20))
        ])
        XCTAssertEqual(result, [TodayTask(kind: .parcelsToPack, count: 2), TodayTask(kind: .lateParcels, count: 1)])
    }

    func testLabelsSalesPhotosAndDormantListings() {
        let result = tasks(
            labels: 3,
            sales: [.init(date: daysAgo(2), hasParcel: false), .init(date: daysAgo(20), hasParcel: false)],
            listings: [.init(hasPhoto: false, listedAt: daysAgo(22)), .init(hasPhoto: false, listedAt: daysAgo(1)),
                       .init(hasPhoto: true, listedAt: daysAgo(21))]
        )
        XCTAssertEqual(result, [
            TodayTask(kind: .labelsToPrint, count: 3), TodayTask(kind: .salesWithoutParcel, count: 1),
            TodayTask(kind: .missingPhotos, count: 2), TodayTask(kind: .dormantListings, count: 1)
        ])
    }

    func testAtMostFiveTasksInPriorityOrder() {
        let result = tasks(
            parcels: [.init(status: .toPrepare, shippedAt: nil), .init(status: .shipped, shippedAt: daysAgo(10))],
            labels: 1,
            sales: [.init(date: now, hasParcel: false)],
            listings: [.init(hasPhoto: false, listedAt: daysAgo(30))]
        )
        XCTAssertEqual(result.map(\.kind), [.parcelsToPack, .labelsToPrint, .lateParcels, .salesWithoutParcel, .missingPhotos])
    }

    func testWordingIsReadableByVoiceOver() {
        let pack = TodayTask(kind: .parcelsToPack, count: 3)
        XCTAssertEqual(pack.title, "3 colis à emballer")
        XCTAssertEqual(pack.actionTitle, "Préparer")
        XCTAssertEqual(TodayTask(kind: .labelsToPrint, count: 1).title, "1 bordereau à imprimer")
        XCTAssertEqual(TodayTask(kind: .labelsToPrint, count: 2).actionTitle, "Imprimer (2)")
    }
}
