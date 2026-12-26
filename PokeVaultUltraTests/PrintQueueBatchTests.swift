import XCTest
import UIKit
import SwiftData
@testable import PokeVaultUltra

@MainActor
final class PrintQueueBatchTests: XCTestCase {
    func testBatchImportKeepsMaximumOfTwentyAndReportsIgnoredFiles() {
        let queue = KardsPrintQueue.shared
        let startingIDs = Set(queue.pending.map(\.id))
        defer { removeAddedJobs(from: queue, startingIDs: startingIDs) }

        let files = (0..<22).map { index in
            (data: labelPDF(text: "Bordereau \(index) \(UUID().uuidString)"),
             filename: "bordereau-\(index).pdf")
        }
        let result = queue.enqueueBordereaux(files: files, fallbackPreset: .mondialRelay,
                                             adjustments: ThermalCropAdjustments(), context: nil)

        XCTAssertEqual(result.queued, 20)
        XCTAssertEqual(result.ignored, 2)
    }

    func testBatchImportCountsRepeatedPDFAsDuplicate() {
        let queue = KardsPrintQueue.shared
        let startingIDs = Set(queue.pending.map(\.id))
        defer { removeAddedJobs(from: queue, startingIDs: startingIDs) }

        let pdf = labelPDF(text: "Même bordereau \(UUID().uuidString)")
        let files = [(data: pdf, filename: "premier.pdf"), (data: pdf, filename: "copie.pdf")]
        let result = queue.enqueueBordereaux(files: files, fallbackPreset: .mondialRelay,
                                             adjustments: ThermalCropAdjustments(), context: nil)

        XCTAssertEqual(result.queued, 1)
        XCTAssertEqual(result.duplicates, 1)
    }

    func testBatchImportReportsUnreadableFileAndQueuesValidPDF() {
        let queue = KardsPrintQueue.shared
        let startingIDs = Set(queue.pending.map(\.id))
        defer { removeAddedJobs(from: queue, startingIDs: startingIDs) }

        let files = [
            (data: Data("not a PDF".utf8), filename: "illisible.pdf"),
            (data: labelPDF(text: "Valide \(UUID().uuidString)"), filename: "valide.pdf")
        ]
        let result = queue.enqueueBordereaux(files: files, fallbackPreset: .mondialRelay,
                                             adjustments: ThermalCropAdjustments(), context: nil)

        XCTAssertEqual(result.queued, 1)
        XCTAssertEqual(result.unreadable, ["illisible.pdf"])
    }

    private func labelPDF(text: String) -> Data {
        let bounds = CGRect(x: 0, y: 0, width: 595, height: 842)
        return UIGraphicsPDFRenderer(bounds: bounds).pdfData { renderer in
            renderer.beginPage()
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 22),
                .foregroundColor: UIColor.black
            ]
            text.draw(at: CGPoint(x: 48, y: 70), withAttributes: attributes)
        }
    }

    private func removeAddedJobs(from queue: KardsPrintQueue, startingIDs: Set<UUID>) {
        for job in queue.pending where !startingIDs.contains(job.id) {
            queue.remove(job)
        }
    }
}
