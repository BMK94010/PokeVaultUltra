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
}
