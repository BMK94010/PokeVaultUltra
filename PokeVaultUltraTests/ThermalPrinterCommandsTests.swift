import PDFKit
import XCTest
import UIKit
@testable import PokeVaultUltra

final class ThermalPrinterCommandsTests: XCTestCase {
    private func blackImage(_ size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.black.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }
    }

    func testBitmapFillsLabelAndPacksBlackDots() throws {
        let bitmap = try XCTUnwrap(ThermalPrinterCommands.bitmap(from: blackImage(CGSize(width: 400, height: 600))))
        XCTAssertEqual(bitmap.widthDots, 800)
        XCTAssertEqual(bitmap.heightDots, 1200)
        XCTAssertEqual(bitmap.packed.count, 100 * 1200)
        XCTAssertEqual(bitmap.packed[bitmap.packed.count / 2], 0xFF)
    }

    func testLandscapeImageIsRotatedToFillPortraitLabel() throws {
        let bitmap = try XCTUnwrap(ThermalPrinterCommands.bitmap(from: blackImage(CGSize(width: 600, height: 400))))
        XCTAssertEqual(bitmap.packed.first, 0xFF)
        XCTAssertEqual(bitmap.packed.last, 0xFF)
    }

    func testTSPLJobInvertsRasterAndEndsWithPrint() throws {
        let bitmap = ThermalBitmap(widthDots: 16, heightDots: 2, packed: [0xFF, 0x00, 0x0F, 0xF0])
        let data = ThermalPrinterCommands.tspl(bitmap)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.hasPrefix("SIZE 2 mm,0 mm\r\n"))
        XCTAssertTrue(text.contains("BITMAP 0,0,2,2,0,"))
        XCTAssertTrue(text.hasSuffix("\r\nPRINT 1,1\r\n"))
        let header = try XCTUnwrap(data.range(of: Data("BITMAP 0,0,2,2,0,".utf8)))
        XCTAssertEqual(Array(data[header.upperBound..<(header.upperBound + 4)]), [0x00, 0xFF, 0xF0, 0x0F])
    }

    func testESCPOSJobSplitsRasterIntoBands() {
        let bitmap = ThermalBitmap(widthDots: 8, heightDots: 3, packed: [1, 2, 3])
        let data = Array(ThermalPrinterCommands.escpos(bitmap, bandRows: 2))
        XCTAssertEqual(Array(data.prefix(2)), [0x1B, 0x40])
        XCTAssertEqual(Array(data[2..<12]), [0x1D, 0x76, 0x30, 0x00, 1, 0, 2, 0, 1, 2])
        XCTAssertEqual(Array(data[12..<21]), [0x1D, 0x76, 0x30, 0x00, 1, 0, 1, 0, 3])
        XCTAssertEqual(Array(data.suffix(3)), [0x1B, 0x64, 0x04])
    }

    func testPrinterNameHeuristic() {
        XCTAssertTrue(KardsBluetoothPrinter.looksLikePrinter("Y41BT-D86F_LE"))
        XCTAssertFalse(KardsBluetoothPrinter.looksLikePrinter("AirPods"))
    }

    func testOptionsSetDensityAndRepeatCopies() throws {
        let image = blackImage(CGSize(width: 100, height: 150))
        let options = ThermalPrintOptions(density: 12, copies: 3)
        let data = try XCTUnwrap(ThermalPrinterCommands.job(for: [image], language: .tspl, options: options))
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.hasPrefix("SIZE 100 mm,150 mm\r\n"))
        XCTAssertEqual(text.components(separatedBy: "DENSITY 12").count - 1, 3)
        XCTAssertEqual(text.components(separatedBy: "PRINT 1,1").count - 1, 3)
    }

    func testQuietHoursWrapAroundMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Paris"))
        func at(_ hour: Int) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: hour)))
        }
        XCTAssertTrue(KardsPrintQueue.isQuietHour(try at(23), calendar: calendar))
        XCTAssertTrue(KardsPrintQueue.isQuietHour(try at(3), calendar: calendar))
        XCTAssertFalse(KardsPrintQueue.isQuietHour(try at(8), calendar: calendar))
        XCTAssertFalse(KardsPrintQueue.isQuietHour(try at(18), calendar: calendar))
    }

    func testQueueDeduplicatesAndPersists() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "kards.tests.\(UUID().uuidString)"))
        let printer = KardsBluetoothPrinter(defaults: defaults)
        let queue = KardsPrintQueue(directory: directory, defaults: defaults, printer: printer)
        let pdf = Data("%PDF-1.4 label".utf8)
        let first = try XCTUnwrap(queue.enqueue(pdf: pdf, title: "Bordereau A"))
        let again = try XCTUnwrap(queue.enqueue(pdf: pdf, title: "Bordereau A bis"))
        XCTAssertEqual(first.id, again.id)
        XCTAssertEqual(queue.pending.count, 1)
        let reloaded = KardsPrintQueue(directory: directory, defaults: defaults, printer: printer)
        XCTAssertEqual(reloaded.pending.map(\.id), [first.id])
        reloaded.remove(first)
        XCTAssertTrue(reloaded.pending.isEmpty)
        try? FileManager.default.removeItem(at: directory)
    }

    func testParcelTrackingMatchIgnoresSpacesAndCase() {
        let pdfText = "Mondial Relay — Colis n° 1234 5678 · Destinataire : Léa Martin"
        XCTAssertTrue(ParcelLabelLinker.text(pdfText, mentions: "12345678", minimumLength: 6))
        XCTAssertTrue(ParcelLabelLinker.text(pdfText, mentions: "lea martin", minimumLength: 6))
        XCTAssertFalse(ParcelLabelLinker.text(pdfText, mentions: "123", minimumLength: 6))
        XCTAssertFalse(ParcelLabelLinker.text(pdfText, mentions: "87654321", minimumLength: 6))
    }

    func testParcelMatchPrefersTrackingAndSkipsClosedParcels() {
        let pdfText = "Mondial Relay — Colis n° 1234 5678 · Destinataire : Léa Martin"
        let shipped = Parcel(trackingNumber: "12345678", status: .shipped, recipientName: "Léa Martin")
        let byName = Parcel(trackingNumber: "99999999", status: .toPrepare, recipientName: "lea martin")
        let byTracking = Parcel(trackingNumber: "1234-5678", status: .packed, recipientName: "Autre")
        XCTAssertTrue(ParcelLabelLinker.match(text: pdfText, parcels: [shipped, byName, byTracking]) === byTracking)
        XCTAssertTrue(ParcelLabelLinker.match(text: pdfText, parcels: [shipped, byName]) === byName)
        XCTAssertNil(ParcelLabelLinker.match(text: pdfText, parcels: [shipped]))
    }

    func testTemplatesArePortrait100x150() {
        let slip = ThermalLabelTemplates.packingSlip(recipient: "Léa", summary: "Dracaufeu ex", carrier: "Mondial Relay",
                                                     tracking: "12345678", message: "Merci !")
        XCTAssertEqual(slip.size, CGSize(width: 800, height: 1200))
        XCTAssertEqual(ThermalLabelTemplates.thankYou(message: "Merci", shopName: "KARDS").size, CGSize(width: 800, height: 1200))
    }


    // MARK: - Devin label cropping

    func testDevinLabelAnswerIsParsedAndInvalidBoxesRejected() throws {
        let text = "Voici : {\"labels\":[{\"x\":0.05,\"y\":0.04,\"w\":0.45,\"h\":\"0,46\",\"rotate\":90},null,{\"x\":0.9,\"y\":0.9,\"w\":0.5,\"h\":0.5}]}"
        let boxes = try XCTUnwrap(DevinLabelCropPlan.parse(text, expected: 3))
        XCTAssertEqual(boxes[0]?.rotation, 90)
        XCTAssertEqual(try XCTUnwrap(boxes[0]).rect.height, 0.46, accuracy: 0.001)
        XCTAssertNil(boxes[1])
        XCTAssertNil(boxes[2], "a box mostly outside the page is refused")
        XCTAssertNil(DevinLabelCropPlan.parse(text, expected: 2), "one entry per page is required")
        XCTAssertNil(DevinLabelCropPlan.parse("OK", expected: 1))
    }

    private func a4PDF(pages: Int = 1) -> Data {
        let bounds = CGRect(x: 0, y: 0, width: 595, height: 842)
        return UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            for _ in 0..<pages {
                context.beginPage()
                UIColor.black.setFill()
                context.fill(CGRect(x: 30, y: 30, width: 400, height: 250))
            }
        }
    }

    func testDevinBoxGivesPortrait100x150Page() throws {
        let box = try XCTUnwrap(DevinLabelBox(x: 0.05, y: 0.03, w: 0.68, h: 0.30))
        let thermal = try XCTUnwrap(ThermalLabelCropperService.cropPDFToThermal(
            sourceData: a4PDF(), boxes: [box], fallbackPreset: .mondialRelay, adjustments: ThermalCropAdjustments()))
        let page = try XCTUnwrap(PDFDocument(data: thermal)?.page(at: 0)).bounds(for: .mediaBox)
        XCTAssertLessThan(page.width, page.height)
        let label = try XCTUnwrap(ThermalLabelCropperService.crop(
            page: try XCTUnwrap(PDFDocument(data: a4PDF())?.page(at: 0)), box: box))
        XCTAssertLessThan(label.size.width, label.size.height, "a landscape label is turned to portrait")
    }

    @MainActor
    func testDevinFailureFallsBackToLocalCropWithoutDuplicates() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "kards.tests.\(UUID().uuidString)"))
        let queue = KardsPrintQueue(directory: directory, defaults: defaults, printer: KardsBluetoothPrinter(defaults: defaults))
        let files = [(data: a4PDF(pages: 2), filename: "a.pdf")]
        struct Offline: Error {}

        var sentPages = 0
        let failed = await queue.enqueueBordereauxWithDevin(files: files, fallbackPreset: .mondialRelay,
                                                            adjustments: ThermalCropAdjustments(), context: nil) { pages in
            sentPages = pages.count
            throw Offline()
        }
        XCTAssertEqual(sentPages, 2)
        XCTAssertEqual(failed.queued, 1)
        XCTAssertTrue(queue.lastMessage?.contains("Devin indisponible") ?? false)

        let again = await queue.enqueueBordereauxWithDevin(files: files, fallbackPreset: .mondialRelay,
                                                           adjustments: ThermalCropAdjustments(), context: nil) { pages in
            pages.map { _ in DevinLabelBox(x: 0.05, y: 0.03, w: 0.68, h: 0.30) }
        }
        XCTAssertEqual(again.queued, 0)
        XCTAssertEqual(again.duplicates, 1)
        XCTAssertEqual(queue.pending.count, 1)
    }
}
