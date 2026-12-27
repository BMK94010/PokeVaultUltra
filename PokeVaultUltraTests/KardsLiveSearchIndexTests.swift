import SwiftData
import XCTest
@testable import PokeVaultUltra

@MainActor
final class KardsLiveSearchIndexTests: XCTestCase {
    func testEditingAnIndexedFieldWithoutChangingTheCountInvalidatesTheIndex() async throws {
        let container = try ModelContainer(for: StockItem.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        let item = StockItem(name: "Dracaufeu", setName: "151")
        item.storageLocation = "C1-P01-01"
        context.insert(item)

        let changed = expectation(description: "Un champ indexé modifié invalide l'index")
        let fields: (StockItem) -> [String?] = { [$0.name, $0.setName, $0.cardNumber, $0.storageLocation] }
        let index = KardsLiveSearchIndex([item], fields: fields) { changed.fulfill() }
        XCTAssertEqual(index.hits("c1-p01-01", limit: 8).map(\.id), [item.id])

        item.storageLocation = "C1-P04-02"
        await fulfillment(of: [changed], timeout: 1)

        let rebuilt = KardsLiveSearchIndex([item], fields: fields) {}
        XCTAssertEqual(rebuilt.hits("c1-p04-02", limit: 8).map(\.id), [item.id])
        XCTAssertTrue(rebuilt.hits("c1-p01-01", limit: 8).isEmpty)
    }
}
