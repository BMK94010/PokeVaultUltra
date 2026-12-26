import XCTest
@testable import PokeVaultUltra

final class VintedGmailLabelsTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "VintedGmailLabelsTests"
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        return calendar
    }

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    private func date(_ day: Int, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour)) ?? Date()
    }

    func testStartDateIsStoredOnceAndNeverMovesBack() {
        let first = VintedGmailLabels.startDate(defaults: defaults, now: date(26, hour: 16), calendar: calendar)
        XCTAssertEqual(first, calendar.startOfDay(for: date(26)))
        let later = VintedGmailLabels.startDate(defaults: defaults, now: date(30), calendar: calendar)
        XCTAssertEqual(later, first)
    }

    func testSinceNeverGoesBeforeTheFloor() {
        let floor = calendar.startOfDay(for: date(26))
        XCTAssertEqual(VintedGmailLabels.since(lastSync: nil, floor: floor, calendar: calendar), floor)
        XCTAssertEqual(VintedGmailLabels.since(lastSync: date(20), floor: floor, calendar: calendar), floor)
        XCTAssertEqual(VintedGmailLabels.since(lastSync: date(28, hour: 9), floor: floor, calendar: calendar),
                       calendar.startOfDay(for: date(28)))
    }

    func testPromptStartsAtTheGivenDayAndAsksForSlips() {
        let prompt = GmailSalesSyncService.prompt(since: date(26))
        XCTAssertTrue(prompt.contains("after:2026/12/26"))
        XCTAssertTrue(prompt.contains("Ne lis AUCUN mail reçu avant le 2026/12/26"))
        XCTAssertTrue(prompt.contains("filename:pdf"))
        XCTAssertFalse(prompt.contains("2025"))
    }

    func testLabelsAreReadFromDevinMessagesOnly() {
        let id = "A13AAC90-838B-467D-98D0-FC728394FE3B"
        let json: [String: Any] = ["messages": [
            ["type": "user_message", "message": "https://app.devin.ai/attachments/11111111-1111-1111-1111-111111111111/old.pdf"],
            ["type": "devin_message", "message": "ancien https://app.devin.ai/attachments/22222222-2222-2222-2222-222222222222/avant.pdf"],
            ["type": "devin_message", "message": "{\"sales\":[],\"labels\":[{\"fichier\":\"Bordereau-Vinted-25438347633.pdf\",\"url\":\"https://app.devin.ai/attachments/\(id)/Bordereau-Vinted-25438347633.pdf\"}]}"],
            ["type": "devin_message", "message": "doublon https://app.devin.ai/attachments/\(id.lowercased())/Bordereau-Vinted-25438347633.pdf et image https://app.devin.ai/attachments/33333333-3333-3333-3333-333333333333/a.png"]
        ]]
        let labels = VintedGmailLabels.labels(in: json, after: 2)
        XCTAssertEqual(labels, [.init(attachmentID: id.lowercased(), filename: "Bordereau-Vinted-25438347633.pdf")])
        XCTAssertEqual(VintedGmailLabels.downloadURL(for: labels[0])?.absoluteString,
                       "https://api.devin.ai/v1/attachments/\(id.lowercased())/Bordereau-Vinted-25438347633.pdf")
        XCTAssertTrue(VintedGmailLabels.labels(in: json, after: 9).isEmpty)
    }

    func testOnlyRealPDFDataIsAccepted() {
        XCTAssertTrue(VintedGmailLabels.isPDF(Data("%PDF-1.7 ...".utf8)))
        XCTAssertFalse(VintedGmailLabels.isPDF(Data("<html>".utf8)))
    }
}
