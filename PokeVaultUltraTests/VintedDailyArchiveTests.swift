import XCTest
@testable import PokeVaultUltra

final class VintedDailyArchiveTests: XCTestCase {
    private var root: URL!
    private var calendar: Calendar!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("vinted-\(UUID().uuidString)", isDirectory: true)
        calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Paris"))
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func date(_ day: Int, hour: Int = 9) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour)))
    }

    func testOpeningTheAppCreatesOneFolderPerDay() throws {
        let archive = VintedDailyArchive(root: root, calendar: calendar)
        let first = try XCTUnwrap(archive.openDay(try date(26)))
        let again = try XCTUnwrap(archive.openDay(try date(26, hour: 23)))
        let next = try XCTUnwrap(archive.openDay(try date(27)))

        XCTAssertEqual(first.path, again.path)
        XCTAssertEqual(first.lastPathComponent, "2026-12-26")
        XCTAssertEqual(next.lastPathComponent, "2026-12-27")
        XCTAssertEqual(first.deletingLastPathComponent().lastPathComponent, root.lastPathComponent)
        let days = try FileManager.default.contentsOfDirectory(atPath: root.path).sorted()
        XCTAssertEqual(days, ["2026-12-26", "2026-12-27"])
    }

    func testSlipAndItsCropAreSavedInTheFolderOfTheDay() throws {
        let archive = VintedDailyArchive(root: root, calendar: calendar)
        let saved = archive.store(sourcePDF: Data("source".utf8), thermalPDF: Data("crop".utf8),
                                  title: "Mondial Relay Léa.pdf", date: try date(26))

        XCTAssertEqual(saved.map(\.lastPathComponent), ["Mondial Relay Léa.pdf", "Mondial Relay Léa 100x150.pdf"])
        XCTAssertEqual(archive.files(on: try date(26)).count, 2)
        XCTAssertTrue(archive.files(on: try date(27)).isEmpty)
    }

    func testSameSlipIsNotSavedTwiceAndDifferentSlipKeepsBoth() throws {
        let archive = VintedDailyArchive(root: root, calendar: calendar)
        let day = try date(26)
        archive.store(sourcePDF: Data("a".utf8), thermalPDF: nil, title: "bon", date: day)
        archive.store(sourcePDF: Data("a".utf8), thermalPDF: nil, title: "bon", date: day)
        XCTAssertEqual(archive.files(on: day).map(\.lastPathComponent), ["bon.pdf"])

        archive.store(sourcePDF: Data("b".utf8), thermalPDF: nil, title: "bon", date: day)
        XCTAssertEqual(archive.files(on: day).map(\.lastPathComponent), ["bon (2).pdf", "bon.pdf"])
        XCTAssertEqual(try Data(contentsOf: archive.files(on: day)[1]), Data("a".utf8))
    }

    func testUnsafeTitleBecomesAValidFileName() {
        XCTAssertEqual(VintedDailyArchive.safeName("a/b:c.pdf"), "a-b-c")
        XCTAssertEqual(VintedDailyArchive.safeName("  "), "Bordereau")
    }
}
