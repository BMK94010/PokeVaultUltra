import XCTest
@testable import PokeVaultUltra

final class KardsFeatureCatalogTests: XCTestCase {
    func testIdentifiersAreUniqueAcrossTheCatalog() {
        let ids = KardsFeatureCatalog.tools.map(\.id)
            + KardsQuickAction.allCases.map(\.id)
            + KardsSettingsSection.allCases.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count)
    }

    func testEveryEntryHasAtLeastThreeKeywords() {
        for tool in KardsFeatureCatalog.tools {
            XCTAssertGreaterThanOrEqual(tool.keywords.count, 3, tool.title)
        }
        for action in KardsQuickAction.allCases {
            XCTAssertGreaterThanOrEqual(action.keywords.count, 3, action.title)
        }
        for section in KardsSettingsSection.allCases {
            XCTAssertGreaterThanOrEqual(section.keywords.count, 3, section.title)
        }
    }

    func testBordFindsShippingLabelsFirst() {
        XCTAssertEqual(KardsFeatureCatalog.search("bord").first?.destination, .thermalCropper)
    }

    func testRetiredAndMergedToolsAreNotListed() {
        let listed = Set(KardsFeatureCatalog.tools.map(\.destination))
        XCTAssertTrue(listed.isDisjoint(with: KardsFeatureCatalog.retired))
        XCTAssertTrue(listed.isDisjoint(with: KardsToolGroup.absorbed))
        for group in KardsToolGroup.all { XCTAssertTrue(listed.contains(group.lead), group.lead.rawValue) }
    }

    func testMergedToolOpensItsGroup() {
        XCTAssertEqual(KardsToolGroup.lead(for: .bluetoothPrinter), .thermalCropper)
        XCTAssertEqual(KardsToolGroup.lead(for: .wishlistRadar), .wishlist)
        XCTAssertEqual(KardsToolGroup.lead(for: .parcels), .parcels)
    }

    func testSearchIgnoresAccentsAndCase() {
        XCTAssertEqual(KardsFeatureCatalog.search("REVISION").first?.destination, .repricing)
        XCTAssertEqual(KardsFeatureCatalog.search("fiscalite").first?.destination, .fiscal)
        XCTAssertEqual(KardsFeatureCatalog.searchSettings("securite").first, .security)
    }

    func testOneTypoIsAccepted() {
        XCTAssertTrue(KardsFeatureCatalog.search("imprimente").contains { $0.destination == .thermalCropper })
        XCTAssertTrue(KardsFeatureCatalog.search("bordreau").contains { $0.destination == .thermalCropper })
        XCTAssertTrue(KardsFeatureCatalog.search("zzzzzz").isEmpty)
    }

    func testSingleEditMatchesCandidatePrefixesOnly() {
        for word in ["bord", "brde", "borxde", "borde", "borda", "bordereauxx"] {
            XCTAssertTrue(KardsSearchText.isOneTypoAway(word, from: "bordereaux"), word)
        }
        for word in ["bxxd", "ordx", "bordereauxxx"] {
            XCTAssertFalse(KardsSearchText.isOneTypoAway(word, from: "bordereaux"), word)
        }
        XCTAssertTrue(KardsSearchText.isOneTypoAway("bord", from: "bor"))
        XCTAssertFalse(KardsSearchText.isOneTypoAway("bord", from: "bo"))
    }

    func testCardIndexPreservesReferencesAndSearchOrder() {
        let fields = ["  Écarlate…\n\t& Violet", "15/165", " B1-T12 ", "カード", "Cafe\u{301} ! "]
        let cards = (0..<3).map { _ in KardsDataSearch.entry(UUID(), fields) }
        XCTAssertEqual(cards[0].haystack, "ecarlate violet 15/165 b1-t12 cafe")
        XCTAssertEqual(KardsDataSearch.ids(in: cards, query: "café 15/165 B1-t12", limit: 2), cards.prefix(2).map(\.id))
        XCTAssertTrue(KardsDataSearch.ids(in: cards, query: "violet", limit: 0).isEmpty)
        XCTAssertTrue(KardsDataSearch.ids(in: cards, query: "...", limit: 2).isEmpty)
    }

    func testSynonymsReachTheRightTool() {
        XCTAssertTrue(KardsFeatureCatalog.search("compta").contains { $0.destination == .fiscal })
        XCTAssertTrue(KardsFeatureCatalog.search("y41bt").contains { $0.destination == .thermalCropper })
        XCTAssertTrue(KardsFeatureCatalog.searchSettings("theme").contains(.appearance))
        XCTAssertTrue(KardsFeatureCatalog.searchActions("sauvegarde").contains(.backupNow))
    }

    func testTitleMatchRanksBeforeKeywordMatch() {
        let results = KardsFeatureCatalog.search("colis").map(\.destination)
        guard let parcels = results.firstIndex(of: .parcels), let labels = results.firstIndex(of: .thermalCropper) else {
            return XCTFail("Colis et Bordereaux doivent sortir pour « colis »")
        }
        XCTAssertLessThan(parcels, labels)
    }

    func testEveryWordOfTheQueryMustMatch() {
        XCTAssertTrue(KardsFeatureCatalog.search("imprimante zzzz").isEmpty)
        XCTAssertEqual(KardsFeatureCatalog.search("imprimante bluetooth").first?.destination, .thermalCropper)
    }

    func testDataSearchOnAThousandCardsStaysUnderHundredMilliseconds() {
        let setup = ContinuousClock.now
        let index = (0..<1000).map { number in
            KardsDataSearch.entry(UUID(), ["Dracaufeu \(number)", "Écarlate et Violet 151", "\(number)/165", "B1-T\(number % 20)"])
        }
        let start = ContinuousClock.now
        let hits = KardsDataSearch.ids(in: index, query: "dracaufeu b1-t12", limit: 8)
        let tools = KardsFeatureCatalog.search("bord")
        let elapsed = start.duration(to: .now)
        print("Index 1000: \(setup.duration(to: start)), search: \(elapsed)")
        XCTAssertLessThan(elapsed, .milliseconds(100))
        XCTAssertEqual(tools.first?.destination, .thermalCropper)
        XCTAssertEqual(hits.count, 8)
    }
}

final class KardsToolShortcutsTests: XCTestCase {
    func testDefaultFavoritesAreKnownTools() {
        let tools = KardsToolShortcuts.tools(for: KardsToolShortcuts.defaultFavorites)
        XCTAssertEqual(tools.map(\.destination), [.thermalCropper, .photoStudio, .repricing, .lotBuyout])
    }

    func testUnknownAndDuplicateIdentifiersAreSkipped() {
        let tools = KardsToolShortcuts.tools(for: ["outil_supprime", "fiscal", "fiscal"])
        XCTAssertEqual(tools.map(\.destination), [.fiscal])
    }

    func testToggleAddsAtTheEndRemovesAndCapsAtEight() {
        XCTAssertEqual(KardsToolShortcuts.toggledFavorite("b", in: ["a"]), ["a", "b"])
        XCTAssertEqual(KardsToolShortcuts.toggledFavorite("a", in: ["a", "b"]), ["b"])
        let full = (1...8).map(String.init)
        XCTAssertEqual(KardsToolShortcuts.toggledFavorite("9", in: full), (2...9).map(String.init))
    }

    func testRecentsKeepTheFourLatestWithoutDuplicates() {
        var recents: [String] = []
        for id in ["a", "b", "c", "a", "d", "e"] { recents = KardsToolShortcuts.recorded(id, in: recents) }
        XCTAssertEqual(recents, ["e", "d", "a", "c"])
    }
}
