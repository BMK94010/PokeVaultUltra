import Foundation
import XCTest
@testable import PokeVaultUltra

final class KardsInputValidatorTests: XCTestCase {
    func testNonEmptyTrimsAndRejectsBlank() throws {
        XCTAssertEqual(try KardsInputValidator.validateNonEmpty("  Dracaufeu ex  ", field: "Nom"), "Dracaufeu ex")
        XCTAssertThrowsError(try KardsInputValidator.validateNonEmpty("   ", field: "Nom")) { error in
            XCTAssertEqual(error as? KardsValidationError, .emptyField("Nom"))
        }
    }

    func testPriceRoundsAndRejectsNegativeOrNaN() throws {
        XCTAssertEqual(try KardsInputValidator.validatePriceEUR(19.996), 20.0, accuracy: 0.001)
        XCTAssertThrowsError(try KardsInputValidator.validatePriceEUR(-1))
        XCTAssertThrowsError(try KardsInputValidator.validatePriceEUR(.nan))
        XCTAssertThrowsError(try KardsInputValidator.validatePriceEUR(999_999))
    }

    func testQuantityAndURSSAFBounds() throws {
        XCTAssertEqual(try KardsInputValidator.validateQuantity(5), 5)
        XCTAssertThrowsError(try KardsInputValidator.validateQuantity(-1))
        XCTAssertEqual(try KardsInputValidator.validateURSSAFRate(12.3), 12.3, accuracy: 0.001)
        XCTAssertThrowsError(try KardsInputValidator.validateURSSAFRate(75))
    }

    func testHTTPURLAndTrackingValidation() throws {
        let valid = try KardsInputValidator.validateHTTPURL("https://www.vinted.fr/items/123")
        XCTAssertEqual(valid.host, "www.vinted.fr")
        XCTAssertThrowsError(try KardsInputValidator.validateHTTPURL("javascript:alert(1)"))
        XCTAssertThrowsError(try KardsInputValidator.validateHTTPURL("not a url"))

        XCTAssertEqual(try KardsInputValidator.validateTrackingNumber(" mr-12345678 "), "MR-12345678")
        XCTAssertThrowsError(try KardsInputValidator.validateTrackingNumber("123"))
    }

    func testBackupJSONValidationRejectsEmptyAndGarbage() {
        XCTAssertThrowsError(try KardsInputValidator.validateBackupJSON(Data()))
        XCTAssertThrowsError(try KardsInputValidator.validateBackupJSON(Data("{\"bad\":true}".utf8)))
    }
}
