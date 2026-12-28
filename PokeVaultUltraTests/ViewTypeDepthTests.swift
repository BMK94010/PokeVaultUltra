import XCTest
import SwiftUI
@testable import PokeVaultUltra

/// The Swift runtime decodes a nested view type recursively on the main thread (1 MB stack on device).
/// The Scan screen crashed on iOS 27 when one piece of its body reached about 38 levels.
final class ViewTypeDepthTests: XCTestCase {
    private func depth(_ type: Any.Type) -> Int {
        var depth = 0
        var deepest = 0
        for character in _typeName(type, qualified: false) {
            if character == "<" || character == "(" {
                depth += 1
                deepest = max(deepest, depth)
            } else if character == ">" || character == ")" {
                depth -= 1
            }
        }
        return deepest
    }

    func testSellingAndStudioStayShallow() {
        XCTAssertLessThanOrEqual(depth(VintedHubView.Body.self), 24)
        XCTAssertLessThanOrEqual(depth(VintedBridgeView.Body.self), 24)
        XCTAssertLessThanOrEqual(depth(SocialStudioHubView.Body.self), 24)
        XCTAssertLessThanOrEqual(depth(LiveVideoRecorderAndOBSView.Body.self), 24)
        XCTAssertLessThanOrEqual(depth(ItemDetailView.Body.self), 24)
        XCTAssertLessThanOrEqual(depth(InteractiveVideoEditorView.Body.self), 24)
        XCTAssertLessThanOrEqual(depth(NexusBinderStockView.Body.self), 24)
    }

    func testParcelFiltersCoverEachStatus() {
        typealias Step = NexusParcelPipeline.Step
        for status in [ParcelStatus.toPrepare, .packed, .shipped, .delivered, .issue] {
            XCTAssertTrue(Step.all.matches(status))
            XCTAssertEqual(Step.outgoing.matches(status), status == .toPrepare || status == .packed)
            XCTAssertEqual(Step.allCases.filter { $0 != .all && $0 != .outgoing && $0.matches(status) }.count, 1)
        }
    }

    func testScannerBodyStaysShallow() {
        let scanner = depth(ScannerHubView.Body.self)
        print("DEPTH ScannerHubView \(scanner)")
        XCTAssertLessThanOrEqual(scanner, 24, "Cut the Scan body with kardsFlat() before it gets this deep again")
    }
}
