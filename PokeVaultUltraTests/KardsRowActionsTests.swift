import XCTest
@testable import PokeVaultUltra

final class KardsRowActionsTests: XCTestCase {
    func testDestructiveActionsAlwaysComeLast() {
        let delete = KardsRowAction("Supprimer", icon: "trash", isDestructive: true) {}
        let ordered = KardsRowActions.ordered(
            primary: delete,
            secondary: KardsRowAction("Photo", icon: "camera") {},
            menu: [KardsRowAction("Ouvrir", icon: "doc") {}]
        )
        XCTAssertEqual(ordered.map(\.title), ["Photo", "Ouvrir", "Supprimer"])
    }

    func testSwipeActionsAreAlsoInTheMenu() {
        let ordered = KardsRowActions.ordered(
            primary: KardsRowAction("Vendre", icon: "eurosign") {},
            secondary: KardsRowAction("Photo", icon: "camera") {},
            menu: []
        )
        XCTAssertEqual(ordered.map(\.title), ["Vendre", "Photo"])
    }

    func testMissingActionsAreSkipped() {
        XCTAssertTrue(KardsRowActions.ordered(primary: nil, secondary: nil, menu: []).isEmpty)
    }
}
