import SwiftData
import XCTest
@testable import PokeVaultUltra

@MainActor
final class KardsLiveSearchIndexTests: XCTestCase {
    private let fields: (StockItem) -> [String?] = { [$0.name, $0.setName, $0.cardNumber, $0.storageLocation] }

    private func makeItem() throws -> (ModelContext, StockItem) {
        let container = try ModelContainer(for: StockItem.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        let item = StockItem(name: "Dracaufeu", setName: "151")
        item.storageLocation = "C1-P01-01"
        context.insert(item)
        return (context, item)
    }

    func testEditingAnIndexedFieldWithoutChangingTheCountInvalidatesTheIndex() async throws {
        let (context, item) = try makeItem()
        let revision = KardsSearchRevision()
        let index = KardsLiveSearchIndex([item], fields: fields, revision: revision)
        XCTAssertEqual(index.hits("c1-p01-01", limit: 8).map(\.id), [item.id])

        item.storageLocation = "C1-P04-02"
        for _ in 0..<100 where revision.value == 0 {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(revision.value, 1, "Un champ indexé modifié doit invalider l'index")

        let rebuilt = KardsLiveSearchIndex([item], fields: fields, revision: revision)
        XCTAssertEqual(rebuilt.hits("c1-p04-02", limit: 8).map(\.id), [item.id])
        XCTAssertTrue(rebuilt.hits("c1-p01-01", limit: 8).isEmpty)
        _ = context
    }

    func testClosedSearchDoesNotKeepItsRevisionAlive() throws {
        let (context, item) = try makeItem()
        weak var released: KardsSearchRevision?
        do {
            let revision = KardsSearchRevision()
            released = revision
            _ = KardsLiveSearchIndex([item], fields: fields, revision: revision)
        }
        XCTAssertNil(released, "L'observation des modèles ne doit pas retenir la recherche fermée")
        _ = context
    }
}
