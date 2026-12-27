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

    func testScannerBodyStaysShallow() {
        let scanner = depth(ScannerHubView.Body.self)
        print("DEPTH ScannerHubView \(scanner)")
        XCTAssertLessThanOrEqual(scanner, 24, "Cut the Scan body with kardsFlat() before it gets this deep again")
    }
}
