import XCTest
import WebKit
import SwiftData
import SwiftUI
@testable import PokeVaultUltra

extension VintedIntegratedPageTests {
    func testNewListingPickerCombinesOwnPhotosWithAvailabilityAndSearch() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let names = ["Évoli", "Mew", "Catalogue", "Sans photo", "Vinted", "Réservée", "Vendue", "Cardmarket",
                     "Boutique", "Leboncoin", "Épuisée", "Perso", "Scellé", "Retirée"]
        let cards = names.map { StockItem(name: $0, setName: "151", quantity: 1, marketQuoteUnit: 3) }
        for card in cards { card.localImageFilename = "photo.jpg" }
        cards[1].localImageFilename = nil
        cards[1].itemType = .gradedCard
        let photo = VaultGalleryPhoto(id: UUID(), filename: "recto.jpg", capturedAt: Date(),
                                      linkedStockItemId: cards[1].id, note: "Recto")
        try JSONEncoder().encode([photo]).write(to: file)
        defer { XCTAssertNoThrow(try FileManager.default.removeItem(at: file)) }
        let gallery = VaultPhotoGalleryStore(indexURL: file)
        cards[2].localImageFilename = nil
        cards[2].imageURLString = "https://example.org/catalogue.jpg"
        cards[3].localImageFilename = ""
        cards[4].isListedOnVinted = true
        cards[5].vintedStatus = .reserved
        cards[6].vintedStatus = .sold
        cards[7].isListedOnCardmarket = true
        cards[8].isListedInShop = true
        cards[9].isListedOnLeboncoin = true
        cards[10].quantity = 0
        cards[11].isPersonal = true
        cards[12].itemType = .sealedProduct
        cards[13].vintedStatus = .removed

        func results(_ page: VintedWebPage = .create, scope: WorkspaceScope = .pro,
                     filter: Bool = true, query: String = "") -> [String] {
            VintedBridgeView.stockOptions(cards, scope: scope, page: page, unlistedWithPhotos: filter,
                                          gallery: gallery, query: query).map(\.name)
        }
        XCTAssertEqual(results(), ["Évoli", "Mew", "Retirée"])
        XCTAssertEqual(results(query: "evoli"), ["Évoli"])
        XCTAssertEqual(results(query: "Catalogue"), [])
        XCTAssertEqual(results(scope: .perso), ["Perso"])
        XCTAssertEqual(results(scope: .all), ["Évoli", "Mew", "Perso", "Retirée"])
        let allPro = names.filter { !["Perso", "Épuisée"].contains($0) }
        XCTAssertEqual(results(filter: false), allPro)
        for page in VintedWebPage.allCases where page != .create {
            XCTAssertEqual(results(page), allPro)
        }
        cards[0].isListedOnVinted = true
        XCTAssertEqual(results(), ["Mew", "Retirée"])
    }

    #if DEBUG
    func testBatchLoadsFreshFormsAndSavesTwoPrivateDraftsWithImages() async throws {
        let store = try ModelContainer(for: StockItem.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let app = AppContainer()
        let key = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        let queue = VintedPublicationQueue(defaults: defaults)
        let cards = ["Dracaufeu", "Mew", "Sans photo"].map { StockItem(name: $0, setName: "151", marketQuoteUnit: 12.50) }
        let image = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 20)).image { _ in
            UIColor.blue.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: 12, height: 20))
        }
        let file = try await ImageCacheManager.shared.saveLocalImage(image)
        let files = await ImageCacheManager.shared.shareablePhotos([file])
        defer { for path in files { try? FileManager.default.removeItem(at: path) } }
        for (index, card) in cards.enumerated() {
            card.isPersonal = app.activeWorkspace == .perso
            if index < 2 { card.localImageFilename = file }
            store.mainContext.insert(card)
        }
        try store.mainContext.save()
        XCTAssertTrue(queue.start(cards, scope: app.activeWorkspace))
        let html = """
        <meta charset="utf-8"><main><form onsubmit="event.preventDefault();document.title='public'">
        <input name="title"><textarea name="description"></textarea><input name="price">
        <div data-testid="photos"><input accept="image/*" type="file" onchange="
          const img=document.createElement('img'); img.src=window.URL.createObjectURL(this.files[0]); this.parentNode.append(img)">
        </div><button type="submit">Mettre en ligne</button>
        <button type="button" onclick="if(document.querySelector('img')?.naturalWidth && !document.title) {
        document.title=document.querySelector('input').value; document.querySelector('aside').innerText='Brouillon enregistré';}">Sauvegarder le brouillon</button>
        </form><aside role="status"></aside></main>
        """
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let url = try XCTUnwrap(URL(string: KardsResalePlatform.vinted.newListingURL))
        var view: VintedBridgeView?
        let content = VintedBridgeView(item: nil, fixture: (html, url), fixtureQueue: queue, fixtureReady: { view = $0 })
        window.rootViewController = UIHostingController(rootView: content.environment(app).modelContainer(store).defaultAppStorage(defaults))
        window.makeKeyAndVisible()
        defer { window.isHidden = true; view = nil }
        for _ in 0..<100 {
            if let view, !view.browser.loading, view.browser.url == url { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        let host = try XCTUnwrap(view)
        let steps = cards.map(host.draftStep).filter { $0.issue == nil }
        XCTAssertEqual(steps.map(\.id), Array(cards.prefix(2)).map(\.id))
        host.startBatch(steps, workspace: app.activeWorkspace)
        let task = try XCTUnwrap(host.batchTask)
        await task.value
        XCTAssertEqual(cards.map(\.isListedOnVinted), [true, true, false], host.message ?? "")
        XCTAssertEqual(queue.remaining(app.activeWorkspace, items: cards), [cards[2].id])
        XCTAssertTrue(queue.unconfirmed.isEmpty)
        let title = try await host.browser.webView.evaluateJavaScript("document.title")
        XCTAssertEqual(title as? String, steps.last?.draft.title)
    }
    #endif

    func testOrderToParcelDecrementsOnlyOnceAndRejectsOtherWorkspace() async throws {
        let store = try ModelContainer(for: StockItem.self, Parcel.self, SaleRecord.self, ClientContact.self,
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let card = StockItem(name: "Mew", quantity: 2)
        let context = store.mainContext
        context.insert(card)
        try context.save()
        let row = VintedWebRow(id: "75", title: "Mew", price: 19)
        func record(_ scope: WorkspaceScope) throws -> VintedSaleUndoSnapshot {
            try VintedOrderLinkView.record(row, card: card, price: 18, carrier: "La Poste", buyer: "", scope: scope, context: context)
        }
        XCTAssertThrowsError(try record(.perso))
        let saved = try record(.pro)
        defer { VintedShippingPlanner.cancelShipReminder(for: saved.parcel.id) }
        XCTAssertEqual(saved.sale.parcelId, saved.parcel.id)
        XCTAssertNotNil(saved.parcel.shipByDate)
        XCTAssertEqual(saved.parcel.carrier, "La Poste")
        XCTAssertEqual(saved.sale.grossAmountEUR, 18)
        XCTAssertEqual(saved.sale.vintedOrderRef, "75")
        XCTAssertThrowsError(try record(.pro))
        XCTAssertEqual(card.quantity, 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Parcel>()), 1)
        XCTAssertEqual(try VintedWebSalesView.store([row], personal: false, context: context), 0)
    }

    func testMarketSelectionAndVisibleOfferOnly() async throws {
        let card = StockItem(name: "Mew")
        card.cardNumber = "25"
        let row = VintedWebRow(id: "9", title: "Carte Mew 25/150", price: 12.55)
        XCTAssertEqual(row.suggestion(in: [card])?.id, card.id)
        XCTAssertNil(row.suggestion(in: [card, card]))
        XCTAssertNil(VintedWebRow(id: "../7", title: "Mew", price: 3).listing)
        XCTAssertEqual(VintedWebRow.median([row, .init(id: "2", title: "Carte", price: 14.45)]), 13.50)
        XCTAssertNil(VintedWebRow.median([]))
        let browser = try await loaded("inbox/12", html: """
        <p>Prix 18 €</p><div data-testid="offer-price" hidden>50 €</div>
        <span data-testid="offer-amount">13,50 €</span><textarea name="message"></textarea>
        """)
        let offer = try await browser.perform("offer", revision: browser.revision)
        XCTAssertEqual(offer as? String, "13,50")
        _ = try await browser.webView.evaluateJavaScript("document.querySelector('div[hidden]').hidden=false")
        let ambiguous = try await browser.perform("offer", revision: browser.revision)
        XCTAssertEqual(ambiguous as? String, "")
        XCTAssertFalse(VintedWebPage.home.allows("offer"))
    }

    func testFrenchUploadFormAndProfileChoices() async throws {
        let browser = try await loaded("items/new", html: """
        <input placeholder="Rechercher des articles"><h1>Vends ton article</h1>
        <input type="file" accept=".jpg,.png" multiple>
        <input placeholder="Dis aux membres ce que tu vends">
        <textarea placeholder="Donne plus de détails aux membres"></textarea>
        <input placeholder="0,00 €">
        <select name="category_id"><option value="">Sélectionne une catégorie</option><option value="1">Cartes</option></select>
        <select name="condition"><option value="2">Bon état</option></select>
        <label><input type="radio" name="package_size" value="small">Petit</label>
        <button type="button" onclick="document.title='public'">Mettre en ligne</button>
        <button type="button" onclick="document.title='privé';document.querySelector('aside').innerText='Brouillon enregistré'">
        Sauvegarder le brouillon</button><aside role="status"></aside>
        """)
        browser.update(VintedWebContext(itemID: nil, photos: 0, remaining: 0))
        let tools = try await browser.webView.evaluateJavaScript("document.querySelector('h1').previousElementSibling.innerText")
        XCTAssertTrue((tools as? String)?.contains("Choisir une fiche") == true)
        browser.update(VintedWebContext(itemID: UUID(), photos: 1, remaining: 2, inSeries: true, autoDraft: true))
        let rev = browser.revision
        let blank = try await browser.perform("blank", revision: rev)
        XCTAssertEqual(blank as? String, "ready")
        var data = ["series":"1","title":"Mew","description":"Carte","price":"9.95","category":"Cartes",
                    "status":"Neuf","package_size":"Petit"]
        _ = try await browser.perform("category", data: data, revision: rev)
        let isolated = try await browser.webView.evaluateJavaScript("""
        document.querySelector('[data-kards-tools="category"]') !== null &&
        document.querySelector('select').value === "1" && !document.querySelector('textarea').value
        """)
        XCTAssertEqual(isolated as? Bool, true)
        _ = try await browser.perform("all", data: data, revision: rev)
        let next = try await browser.perform("blank", revision: rev)
        XCTAssertEqual(next as? String, "occupied")
        let copy = try await browser.perform("readDefaults", revision: rev) as? String
        let defaults = try JSONDecoder().decode([String:String].self, from: Data(try XCTUnwrap(copy).utf8))
        XCTAssertEqual(defaults, ["category":"Cartes","status":"Bon état","package_size":"Petit"])
        let mismatch = try await browser.perform("draft", data: data, revision: rev)
        XCTAssertEqual(mismatch as? String, "incomplete")
        data["status"] = "Bon état"
        data["price"] = "7.00"
        let changed = try await browser.perform("draft", data: data, revision: rev)
        XCTAssertEqual(changed as? String, "incomplete")
        data["price"] = "9.95"
        let result = try await browser.perform("draft", data: data, revision: rev)
        XCTAssertEqual(result as? String, "saved")
        let title = try await browser.webView.evaluateJavaScript("document.title")
        XCTAssertEqual(title as? String, "privé")
    }

    func testBatchBlocksBrokenDraftsAndKeepsUnconfirmedAcrossLaunch() throws {
        let key = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        let card = StockItem(name: "Mew")
        let queue = VintedPublicationQueue(defaults: defaults)
        queue.start([card], scope: .pro)
        func issue(price: Double = 1, files: Int = 1, linked: Bool = false) -> String? {
            VintedDraftStep(id: card.id, name: card.name, draft: VintedWebDraft(title: "Mew", description: "Carte", price: price),
                            files: Array(repeating: "image.jpg", count: files),
                            needsCheck: VintedPublicationQueue(defaults: defaults).unconfirmed.contains(card.id), hasLink: linked).issue
        }
        XCTAssertNil(issue())
        XCTAssertNotNil(issue(price: .nan))
        XCTAssertNotNil(issue(price: 0))
        XCTAssertNotNil(issue(files: 0))
        XCTAssertNotNil(issue(files: 11))
        XCTAssertNotNil(issue(linked: true))
        queue.flagUnconfirmed(card.id, true)
        XCTAssertNotNil(issue())
        XCTAssertEqual(queue.remaining(.pro, items: [card]), [card.id])
        queue.flagUnconfirmed(card.id, false)
        XCTAssertNil(issue())
        XCTAssertEqual(VintedDraftStep.amount(" 12,75 "), 12.75)
        for invalid in ["0", "nan", "-1", "1,123", "1e3", "1,2.3"] {
            XCTAssertNil(VintedDraftStep.amount(invalid))
        }
    }
}
