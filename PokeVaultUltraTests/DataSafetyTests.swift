import SwiftData
import XCTest
@testable import PokeVaultUltra

@MainActor
final class DataSafetyTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("kards-safety-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeContext() throws -> ModelContext {
        let schema = Schema([StockItem.self, Binder.self, SaleRecord.self, PurchaseRecord.self, Parcel.self,
                             SupplyItem.self, ClientContact.self, WishlistItem.self, OpeningSession.self, PriceSnapshot.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        return ModelContext(container)
    }

    private func backup(names: [String], withSaleAndParcel: Bool = false) throws -> Data {
        let context = try makeContext()
        names.forEach { context.insert(StockItem(name: $0, setName: "151")) }
        if withSaleAndParcel {
            context.insert(SaleRecord(receiptNumber: "REC-1", itemName: "Vente"))
            context.insert(Parcel(trackingNumber: "MR-1"))
        }
        try context.save()
        return try JSONBackupManager.exportBackupData(context: context)
    }

    private func itemNames(_ context: ModelContext) throws -> [String] {
        try context.fetch(FetchDescriptor<StockItem>()).map(\.name).sorted()
    }

    private func safetyFiles() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix(KardsSafetyBackup.filePrefix) }
    }

    func testMergeImportKeepsExistingItems() throws {
        let context = try makeContext()
        let existing = StockItem(name: "A", setName: "151", quantity: 7)
        context.insert(existing)
        try context.save()
        var data = try JSONBackupManager.exportBackupData(context: context)
        existing.name = "A modifié"
        context.insert(StockItem(name: "C", setName: "151"))
        try context.save()

        let source = try makeContext()
        try JSONBackupManager.importBackupData(data, mode: .merge, context: source, safetyDirectory: directory)
        source.insert(StockItem(name: "B", setName: "151"))
        try source.save()
        data = try JSONBackupManager.exportBackupData(context: source)

        let outcome = try JSONBackupManager.importBackupData(data, mode: .merge, context: context, safetyDirectory: directory)
        XCTAssertEqual(outcome.importedCount, 1)
        XCTAssertNil(outcome.safetyBackupURL)
        XCTAssertEqual(try itemNames(context), ["A modifié", "B", "C"])
        XCTAssertEqual(existing.quantity, 7)
        XCTAssertTrue(try safetyFiles().isEmpty)
    }

    func testMergeImportTwiceDoesNotDuplicateSales() throws {
        let data = try backup(names: ["A"], withSaleAndParcel: true)
        let context = try makeContext()
        try JSONBackupManager.importBackupData(data, mode: .merge, context: context, safetyDirectory: directory)
        let second = try JSONBackupManager.importBackupData(data, mode: .merge, context: context, safetyDirectory: directory)
        XCTAssertEqual(second.importedCount, 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<SaleRecord>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Parcel>()), 1)
        XCTAssertEqual(try itemNames(context), ["A"])
    }

    func testReplaceCreatesSafetyBackupBeforeDeleting() throws {
        let context = try makeContext()
        context.insert(StockItem(name: "A", setName: "151"))
        try context.save()

        let outcome = try JSONBackupManager.importBackupData(try backup(names: ["B"]), mode: .replace,
                                                             context: context, safetyDirectory: directory)
        XCTAssertEqual(try itemNames(context), ["B"])
        let url = try XCTUnwrap(outcome.safetyBackupURL)
        XCTAssertEqual(try safetyFiles().map(\.lastPathComponent), [url.lastPathComponent])
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let saved = try decoder.decode(FullBackupSnapshotDTO.self, from: Data(contentsOf: url))
        XCTAssertEqual(saved.stockItems.map(\.name), ["A"])
    }

    func testReplaceAbortsWhenBackupFails() throws {
        let context = try makeContext()
        context.insert(StockItem(name: "A", setName: "151"))
        try context.save()
        let file = directory.appendingPathComponent("fichier.txt")
        try Data("x".utf8).write(to: file)

        XCTAssertThrowsError(try JSONBackupManager.importBackupData(try backup(names: ["B"]), mode: .replace, context: context,
                                                                    safetyDirectory: file.appendingPathComponent("sub"))) {
            XCTAssertEqual($0 as? KardsSafetyBackupError, .unavailable)
        }
        XCTAssertEqual(try itemNames(context), ["A"])
    }

    func testClearInventoryBacksUpThenDeletesOnlyScope() throws {
        let context = try makeContext()
        let perso = StockItem(name: "Perso", setName: "151")
        perso.isPersonal = true
        context.insert(perso)
        context.insert(StockItem(name: "Pro", setName: "151"))
        try context.save()

        let removed = try KardsInventoryClearing.clear(scope: .pro, context: context, safetyDirectory: directory)

        XCTAssertEqual(removed, 1)
        XCTAssertEqual(try itemNames(context), ["Perso"])
        XCTAssertEqual(try safetyFiles().count, 1)
    }

    func testClearInventoryAbortsWhenBackupFails() throws {
        let context = try makeContext()
        context.insert(StockItem(name: "A", setName: "151"))
        try context.save()
        let file = directory.appendingPathComponent("fichier.txt")
        try Data("x".utf8).write(to: file)

        XCTAssertThrowsError(try KardsInventoryClearing.clear(scope: .all, context: context,
                                                              safetyDirectory: file.appendingPathComponent("sub")))
        XCTAssertEqual(try itemNames(context), ["A"])
    }

    func testMergingDuplicatesKeepsPhotoAndNotes() {
        let kept = StockItem(name: "A", setName: "151")
        kept.notes = "coin abîmé"
        let duplicate = StockItem(name: "A", setName: "151")
        duplicate.localImageFilename = "photo.jpg"
        duplicate.notes = "acheté à Lyon"
        duplicate.storageLocation = "B1"

        StocksViewModel.inheritMissingDetails(from: duplicate, into: kept)

        XCTAssertEqual(kept.localImageFilename, "photo.jpg")
        XCTAssertEqual(kept.storageLocation, "B1")
        XCTAssertEqual(kept.notes, "coin abîmé\nacheté à Lyon")
    }

    func testReplaceWithEmptySourceIsRefused() throws {
        let context = try makeContext()
        context.insert(StockItem(name: "A", setName: "151"))
        try context.save()

        XCTAssertThrowsError(try JSONBackupManager.importBackupData(try backup(names: []), mode: .replace,
                                                                    context: context, safetyDirectory: directory)) {
            XCTAssertEqual($0 as? KardsSafetyBackupError, .emptySource)
        }
        XCTAssertEqual(try itemNames(context), ["A"])
        XCTAssertTrue(try safetyFiles().isEmpty)
    }

    private func pokePokaPayload(_ name: String?) throws -> PokePokaSyncPayloadDTO {
        let items = name.map { #"[{"remoteId":"r1","name":"\#($0)","setName":"151","quantity":1,"purchasePriceUnit":1,"targetSalePriceUnit":2,"marketQuoteUnit":2}]"# } ?? "[]"
        let json = #"{"stockItems":\#(items),"sales":[],"purchases":[],"parcels":[],"supplies":[],"clients":[]}"#
        return try PokePokaSyncService().parsePayload(from: Data(json.utf8))
    }

    func testPokePokaReplaceCreatesSafetyBackup() throws {
        let context = try makeContext()
        context.insert(StockItem(name: "A", setName: "151"))
        try context.save()
        let service = PokePokaSyncService()

        XCTAssertThrowsError(try service.applyPayload(try pokePokaPayload(nil), mode: .replace, context: context, safetyDirectory: directory))
        XCTAssertEqual(try itemNames(context), ["A"])

        let outcome = try service.applyPayload(try pokePokaPayload("B"), mode: .replace, context: context, safetyDirectory: directory)
        XCTAssertEqual(try itemNames(context), ["B"])
        XCTAssertNotNil(outcome.safetyBackupURL)
        XCTAssertEqual(try safetyFiles().count, 1)
    }

    func testPokePokaMergeKeepsExistingItems() throws {
        let context = try makeContext()
        context.insert(StockItem(name: "A", setName: "151"))
        try context.save()
        let service = PokePokaSyncService()
        try service.applyPayload(try pokePokaPayload("B"), mode: .merge, context: context, safetyDirectory: directory)
        try service.applyPayload(try pokePokaPayload("B"), mode: .merge, context: context, safetyDirectory: directory)
        XCTAssertEqual(try itemNames(context), ["A", "B"])
        XCTAssertTrue(try safetyFiles().isEmpty)
    }

    func testSafetyBackupPrunesToTen() throws {
        let context = try makeContext()
        context.insert(StockItem(name: "A", setName: "151"))
        try context.save()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var last: URL?
        for index in 0..<12 {
            last = try KardsSafetyBackup.snapshotBeforeReplace(context: context, reason: index.isMultiple(of: 2) ? "restauration" : "pokepoka",
                                                               directory: directory, now: start.addingTimeInterval(Double(index) * 60))
        }
        let files = try safetyFiles()
        XCTAssertEqual(files.count, KardsSafetyBackup.keepCount)
        XCTAssertTrue(files.contains { $0.lastPathComponent == last?.lastPathComponent })
    }
}

final class KardsRelativeDateTests: XCTestCase {
    func testRelativeDateIsNeverEnglish() {
        let text = Date().addingTimeInterval(-86_400).kardsRelative
        XCTAssertFalse(text.lowercased().contains("yesterday"))
        XCTAssertFalse(text.lowercased().contains("ago"))
    }
}
