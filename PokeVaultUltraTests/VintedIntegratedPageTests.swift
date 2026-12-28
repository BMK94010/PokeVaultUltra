import XCTest
import SwiftData
import WebKit
@testable import PokeVaultUltra

@MainActor
final class VintedIntegratedPageTests: XCTestCase {
    func testRoutesAndTrustedListings() async throws {
        for (path, page) in [
            ("items/new", VintedWebPage.create), ("items/104-carte/edit", .edit), ("items/104-carte", .listing),
            ("inbox/7", .messages), ("my_orders", .orders), ("member/8", .dressing), ("catalog", .search),
            ("auth/login", .other), ("items/new/edit", .other)
        ] {
            XCTAssertEqual(VintedWebPage.identify(URL(string: "https://www.vinted.fr/\(path)?x=1")), page)
        }
        for origin in ["http://www.vinted.fr", "https://vinted.fr.example.org", "https://x@vinted.fr",
                       "https://www.cardmarket.com", "https://vinted.fr:444"] {
            XCTAssertEqual(VintedWebPage.identify(URL(string: origin + "/items/new")), .other)
            XCTAssertNil(VintedWebPage.canonicalListing(URL(string: origin + "/items/123")))
        }
        XCTAssertEqual(VintedWebPage.canonicalListing(URL(string: "https://vinted.fr/items/123-pika?a=1"))?.absoluteString,
                       "https://www.vinted.fr/items/123")
        XCTAssertNil(VintedWebPage.canonicalListing(URL(string: "https://vinted.fr/items/123/edit")))
        XCTAssertFalse(VintedWebPage.messages.allows("photos"))
        XCTAssertFalse(VintedWebPage.create.allows("link"))
        XCTAssertFalse(VintedWebPage.other.allows("pick"))
        let card = StockItem(name: "Carte")
        card.vintedListingURL = "https://vinted.fr/items/123-pika?a=1"
        let same = try XCTUnwrap(URL(string: "https://www.vinted.fr/items/123"))
        XCTAssertTrue(VintedWebPage.alreadyLinked(same, excluding: UUID(), items: [card]))
        XCTAssertFalse(VintedWebPage.alreadyLinked(same, excluding: card.id, items: [card]))
    }

    func testQueueSurvivesRelaunchExcludesListedAndRespectsWorkspace() async throws {
        let key = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        let items = (0..<36).map { StockItem(name: "Carte \($0)", setName: "151") }
        items[0].quantity = 0
        items[1].vintedExcludedFromQueue = true
        items[2].vintedStatus = .online
        items[3].vintedStatus = .reserved
        items[4].isPersonal = true
        items[5].vintedStatus = .sold
        let queue = VintedPublicationQueue(defaults: defaults)
        XCTAssertTrue(queue.start(items + items, scope: .pro))
        XCTAssertEqual(queue.remaining(.pro, items: items), items.dropFirst(6).map(\.id))
        XCTAssertEqual(queue.remaining(.perso, items: items), [])
        queue.postpone(items[6].id, scope: .pro)
        queue.finish(items[7].id)
        items[8].vintedStatus = .online
        let restored = VintedPublicationQueue(defaults: defaults)
        XCTAssertEqual(restored.remaining(.pro, items: items), items.dropFirst(9).map(\.id) + [items[6].id])
    }

    func testSaleConfirmationDeduplicatesAcrossImports() async throws {
        let store = try ModelContainer(for: SaleRecord.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let row = VintedWebRow(id: "456", title: "Carte", price: 20)
        let invalid = VintedWebRow(id: "123", title: "Carte", price: -20)
        XCTAssertEqual(try VintedWebSalesView.store([row, row, invalid], personal: true, context: store.mainContext), 1)
        XCTAssertEqual(try VintedWebSalesView.store([row], personal: false, context: store.mainContext), 0)
        let records = try store.mainContext.fetch(FetchDescriptor<SaleRecord>())
        XCTAssertEqual(records.count, 1)
        XCTAssertTrue(records.first?.isPersonal == true)
    }

    func loaded(_ path: String, html: String) async throws -> VintedWebCoordinator {
        let browser = VintedWebCoordinator()
        browser.webView.frame = CGRect(x: 0, y: 0, width: 375, height: 667)
        browser.update(VintedWebContext(itemID: UUID(), photos: 2, remaining: 7))
        let url = try XCTUnwrap(URL(string: "https://www.vinted.fr/\(path)"))
        browser.webView.loadHTMLString("<meta charset='utf-8'><main>\(html)</main>", baseURL: url)
        try await waitForTools(browser)
        return browser
    }

    func waitForTools(_ browser: VintedWebCoordinator) async throws {
        for _ in 0..<100 {
            if !browser.loading, browser.url != nil {
                let count = try await browser.webView.evaluateJavaScript("document.querySelectorAll('[data-kards-tools=main]').length")
                if count as? Int == 1 { return }
            }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("Aucune barre de page pour \(browser.url?.path ?? "navigation")")
    }

    func testCompactToolbarGroupsFieldsAndNeverSubmits() async throws {
        let browser = try await loaded("items/new", html: """
        <form style="width:300px" onsubmit="event.preventDefault();document.title='submitted'">
        <h2>Vends ton article</h2><input name="title"><textarea name="description"></textarea>
        <input name="price"><input type="file" accept="image/*"><button>Mettre en ligne</button></form>
        """)
        let checks = try await browser.webView.evaluateJavaScript("""
        (() => {
          const bar = document.querySelector('[data-kards-tools=main]');
          const toggle = bar.querySelector('button[aria-expanded]');
          const visible = () => [...bar.querySelectorAll('button')].filter(el => el.getClientRects().length);
          const compact = visible().length === 2 && toggle.ariaExpanded === 'false' &&
            !document.querySelector('form > [data-kards-tools]:not([data-kards-tools=main])');
          toggle.click();
          const expanded = toggle.ariaExpanded === 'true' &&
            ['Titre','Description','Prix','Photos (2)','Profils'].every(label => visible().some(el => el.textContent === label));
          const accessible = visible().every(el => el.offsetHeight >= 44 && el.offsetWidth >= 44 &&
            el.ariaLabel && el.type === 'button' && el.getBoundingClientRect().right <= bar.getBoundingClientRect().right);
          toggle.dispatchEvent(new KeyboardEvent('keydown', {key:'Escape',bubbles:true}));
          return [compact, expanded, accessible, visible().length === 2, document.title !== 'submitted', !window.__kardsTools];
        })()
        """)
        XCTAssertEqual(checks as? [Bool], Array(repeating: true, count: 6))
    }

    func testWebKitFillsRealInputsAndImagesWithoutSubmitting() async throws {
        let browser = try await loaded("items/new", html: """
        <form onsubmit="event.preventDefault();document.title='submitted'">
        <input name="title"><textarea name="description">Modifié</textarea><input name="price" type="number">
        <select name="brand"><option value=""></option><option value="1">Pokémon</option></select>
        <input type="file" accept="image/*" multiple><button>Publier</button></form>
        """)
        let rev = browser.revision
        let draft = ["title":"Mew 'ex' <rare>", "description":"Corps", "price":"5,50", "brand":"Pokémon"]
        let result = try await browser.perform("all", data: draft, revision: rev) as? String
        XCTAssertTrue(result?.contains("Conservé : description") == true)
        let valid = try await browser.perform("photoCheck", data: draft, revision: rev)
        XCTAssertEqual(valid as? Bool, true)
        let files = #"[{"b64":"YQ==","name":"one.jpg"},{"b64":"Yg==","name":"two.jpg"}]"#
        let upload = try await browser.sendPhotos(files, revision: rev)
        XCTAssertEqual(upload, "OK_2")
        let duplicate = try await browser.sendPhotos(files, revision: rev)
        XCTAssertEqual(duplicate, "NO_INPUT")
        let values = try await browser.webView.evaluateJavaScript("""
        ["title","description","price","brand"].map(name => document.forms[0].elements.namedItem(name).value)
        """)
        XCTAssertEqual(values as? [String], ["Mew 'ex' <rare>","Modifié","5.50","1"])
        let safe = try await browser.webView.evaluateJavaScript("""
        !window.__kardsPage && !window.__kardsBridgeData && !window.webkit?.messageHandlers?.kardsPage &&
        document.title !== 'submitted' && document.querySelectorAll('[data-kards-tools] button').length >= 5 &&
        [...document.querySelectorAll('[data-kards-tools] button')].every(el => el.type === "button")
        """)
        XCTAssertEqual(safe as? Bool, true)
    }

    func testDynamicFormAndConversationNavigationRejectOldActions() async throws {
        let browser = try await loaded("items/15/edit", html: "<form></form>")
        let old = browser.revision
        _ = try await browser.webView.evaluateJavaScript("document.querySelector('form').innerHTML='<input name=title>'")
        try await Task.sleep(for: .milliseconds(350))
        let count = try await browser.webView.evaluateJavaScript("document.querySelectorAll('[data-kards-tools=title]').length")
        XCTAssertEqual(count as? Int, 1)
        _ = try await browser.webView.evaluateJavaScript("""
        history.pushState({}, '', '/inbox/44'); document.querySelector('main').innerHTML='<textarea name=message></textarea>';
        """)
        try await waitForTools(browser)
        XCTAssertEqual(VintedWebPage.identify(browser.url), .messages)
        do {
            _ = try await browser.perform("title", data: ["title":"Carte"], revision: old)
            XCTFail("Action périmée exécutée")
        } catch is CancellationError {}
        let inserted = try await browser.perform("reply", data: ["text":"Bonjour"], revision: browser.revision)
        XCTAssertEqual(inserted as? Bool, true)
        let overwrite = try await browser.perform("reply", data: ["text":"Autre"], revision: browser.revision)
        XCTAssertEqual(overwrite as? Bool, false)
        let text = try await browser.webView.evaluateJavaScript("document.querySelector('textarea').value")
        XCTAssertEqual(text as? String, "Bonjour")
    }

    func testWebKitReadsVisibleOrdersOnlyOnce() async throws {
        let browser = try await loaded("my_orders", html: """
        <a href="/transaction/45">Carte<br>12,50 €</a>
        <a href="/transaction/45">Doublon<br>12,50 €</a>
        <a href="https://example.org/order/234">Hors site<br>9 €</a>
        <a hidden href="/transaction/21">Masqué<br>3 €</a>
        """)
        let data = try await browser.perform("sales", revision: browser.revision) as? String
        let rows = try JSONDecoder().decode([VintedWebRow].self, from: Data(try XCTUnwrap(data).utf8))
        XCTAssertEqual(rows, [VintedWebRow(id: "45", title: "Carte", price: 12.5)])
    }

    func testListingCountersAndSearchPrices() async throws {
        let listing = try await loaded("items/123-carte", html: "1 234 vues · 5 favoris")
        let text = try await listing.perform("metrics", revision: listing.revision) as? String
        let stats = try JSONDecoder().decode([String:Int].self, from: Data(try XCTUnwrap(text).utf8))
        XCTAssertEqual(stats, ["views":1234, "favorites":5])
        let search = try await loaded("catalog", html: "<article><h3>Carte</h3><a href='/items/45-pika'>1 250,50 €</a></article>")
        let prices = try await search.perform("compare", revision: search.revision) as? String
        let rows = try JSONDecoder().decode([VintedWebRow].self, from: Data(try XCTUnwrap(prices).utf8))
        XCTAssertEqual(rows, [VintedWebRow(id: "45", title: "Carte", price: 1250.5)])
    }

    func testQueueControlsAndInterruptedPage() async throws {
        let browser = try await loaded("items/new", html: "<form><input name='title'></form>")
        browser.update(VintedWebContext(itemID: UUID(), photos: 0, remaining: 12, inSeries: true))
        let controls = try await browser.webView.evaluateJavaScript("""
        [...document.querySelectorAll('[data-kards-tools=main] button')].map(button=>button.textContent)
        """)
        XCTAssertTrue((controls as? [String])?.contains("Passer") == true)
        let old = browser.revision
        browser.webViewWebContentProcessDidTerminate(browser.webView)
        XCTAssertNotNil(browser.failure)
        XCTAssertFalse(browser.valid(old))
        browser.open("https://example.org/items/new")
        XCTAssertEqual(browser.webView.url?.host, "www.vinted.fr")
    }

    private let draftData = ["title":"Carte","description":"Description","price":"19.95","photos":"0"]
    private var draftWindow: UIWindow?

    private func draftBrowser(_ buttons: String) async throws -> VintedWebCoordinator {
        let browser = try await loaded("items/new", html: """
        <form onsubmit="event.preventDefault();document.title='published'">
          <input name="title"><textarea name="description"></textarea><input type="number" name="price">
          \(buttons)
          <button type="submit">Publier</button>
        </form>
        <div role="status" id="notice"></div>
        """)
        // WebKit throttles the form's upload and confirmation timers in offscreen views.
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIViewController()
        window.rootViewController?.view.addSubview(browser.webView)
        window.isHidden = false
        draftWindow = window
        addTeardownBlock { @MainActor [weak self] in
            self?.draftWindow?.isHidden = true
            self?.draftWindow = nil
        }
        browser.update(VintedWebContext(itemID: UUID(), photos: 0, remaining: 2, inSeries: true, autoDraft: true))
        _ = try await browser.perform("all", data: draftData, revision: browser.revision)
        return browser
    }

    func testDraftOnlyClickWaitsForConfirmationAndAdvancesLocalQueue() async throws {
        let browser = try await draftBrowser("""
        <button type="button" onclick="document.title+='d';setTimeout(()=>document.getElementById('notice').innerText='Brouillon enregistré !',250)">
        Enregistrer en brouillon</button>
        """)
        let store = try ModelContainer(for: StockItem.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let key = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: key))
        defer { defaults.removePersistentDomain(forName: key) }
        let queue = VintedPublicationQueue(defaults: defaults)
        let first = StockItem(name: "Carte"), second = StockItem(name: "Carte suivante")
        let items = [first, second]
        for item in items { store.mainContext.insert(item) }
        try store.mainContext.save()
        XCTAssertTrue(queue.start(items, scope: .pro))
        let result = try await browser.perform("draft", data: draftData, revision: browser.revision)
        XCTAssertEqual(result as? String, "saved")
        XCTAssertTrue(queue.markOnline(first, link: nil, scope: .pro, context: store.mainContext))
        let retry = try await browser.perform("draft", data: draftData, revision: browser.revision)
        XCTAssertEqual(retry as? String, "unavailable")
        let clicks = try await browser.webView.evaluateJavaScript("document.title")
        XCTAssertEqual(clicks as? String, "d")
        XCTAssertEqual(first.vintedStatus, .online)
        XCTAssertTrue(first.isListedOnVinted)
        XCTAssertNil(first.vintedListingURL)
        XCTAssertFalse(second.isListedOnVinted)
        let restored = VintedPublicationQueue(defaults: defaults)
        XCTAssertEqual(restored.remaining(.pro, items: items), [second.id])
        let persisted = try ModelContext(store).fetch(FetchDescriptor<StockItem>())
        XCTAssertEqual(persisted.filter(\.isListedOnVinted).map(\.id), [first.id])
    }

    func testDraftRejectsSubmitButtonsAmbiguityAndStaleConfirmation() async throws {
        let browser = try await draftBrowser("""
        <button>Enregistrer en brouillon</button><button type="submit">Save draft</button>
        <button type="button" aria-label="Publier">Enregistrer en brouillon</button>
        <button type="button">Publier ou enregistrer en brouillon</button>
        """)
        _ = try await browser.webView.evaluateJavaScript("""
        document.querySelector('form').addEventListener('click',()=>document.title='clicked')
        """)
        let rev = browser.revision
        let blocked = try await browser.perform("draft", data: draftData, revision: rev)
        XCTAssertEqual(blocked as? String, "unavailable")
        _ = try await browser.webView.evaluateJavaScript("""
        document.querySelector('form').insertAdjacentHTML('beforeend','<button type="button">Save draft</button>'.repeat(2))
        """)
        let ambiguous = try await browser.perform("draft", data: draftData, revision: rev)
        XCTAssertEqual(ambiguous as? String, "unavailable")
        _ = try await browser.webView.evaluateJavaScript("""
        document.querySelector('form button:last-child').remove();document.getElementById('notice').innerText='Brouillon enregistré'
        """)
        let stale = try await browser.perform("draft", data: draftData, revision: rev)
        XCTAssertEqual(stale as? String, "incomplete")
        let title = try await browser.webView.evaluateJavaScript("document.title")
        XCTAssertEqual(title as? String, "")
        XCTAssertFalse(VintedWebPage.edit.allows("draft"))
    }

    func testDraftSurvivesVintedRouteChangeOnlyWithExplicitSuccess() async throws {
        let browser = try await draftBrowser("""
        <button type="button" onclick="history.pushState({}, '', '/member/42');
          setTimeout(()=>document.getElementById('notice').innerText='Ton article a bien été enregistré en tant que brouillon !',350)">
          Sauvegarder le brouillon</button>
        """)
        let original = browser.revision
        let result = try await browser.perform("draft", data: draftData, revision: original)
        XCTAssertEqual(result as? String, "saved")
        XCTAssertEqual(VintedWebPage.identify(browser.url), .dressing)
        XCTAssertFalse(browser.valid(original))
        XCTAssertFalse(VintedDraftMonitor.accepts(try XCTUnwrap(URL(string: "https://example.org/member/42"))))
    }

    func testDraftCanBeConfirmedInNextDocument() async throws {
        let browser = try await draftBrowser("""
        <button type="button" onclick="document.title='clicked'">Sauvegarder le brouillon</button>
        """)
        let revision = browser.revision
        let task = Task { try await browser.perform("draft", data: draftData, revision: revision) as? String }
        for _ in 0..<50 {
            if try await browser.webView.evaluateJavaScript("document.title") as? String == "clicked" { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        browser.webView.loadHTMLString("""
        <meta charset="utf-8"><aside data-testid="snackbar">Brouillon sauvegardé avec succès.</aside>
        """, baseURL: URL(string: "https://www.vinted.fr/items/drafts"))
        let result = try await task.value
        XCTAssertEqual(result, "saved")
    }

    func testLateDraftNoticeCannotMarkAnotherSelection() async throws {
        let browser = try await draftBrowser("""
        <button type="button" onclick="document.title='clicked'">Sauvegarder le brouillon</button>
        """)
        let revision = browser.revision
        let task = Task { try await browser.perform("draft", data: draftData, revision: revision) as? String }
        for _ in 0..<50 {
            if try await browser.webView.evaluateJavaScript("document.title") as? String == "clicked" { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        browser.update(VintedWebContext(itemID: UUID(), photos: 1, remaining: 0))
        _ = try await browser.webView.evaluateJavaScript("document.getElementById('notice').innerText='Brouillon enregistré'")
        let result = try await task.value
        XCTAssertEqual(result, "unconfirmed")
    }

    func testDraftNeverAssumesSuccessOnErrorOrIncompleteForm() async throws {
        let browser = try await draftBrowser("""
        <button type="button" onclick="history.pushState({}, '', '/member/42');
          document.getElementById('notice').innerText='Brouillon non enregistré'">Enregistrer comme brouillon</button>
        """)
        var different = draftData
        different["title"] = "Autre carte"
        let incomplete = try await browser.perform("draft", data: different, revision: browser.revision)
        XCTAssertEqual(incomplete as? String, "incomplete")
        let error = try await browser.perform("draft", data: draftData, revision: browser.revision)
        XCTAssertEqual(error as? String, "unconfirmed")
    }
}
