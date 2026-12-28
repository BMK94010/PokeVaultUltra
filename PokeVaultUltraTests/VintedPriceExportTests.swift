import XCTest
import WebKit
@testable import PokeVaultUltra

extension VintedIntegratedPageTests {
    func testExportReplacesZeroAndChecksFormattedPriceBeforeDraft() async throws {
        let browser = try await loaded("items/new", html: """
        <input name="price" value="99">
        <form><input name="title"><textarea name="description"></textarea>
        <input type="file" accept="image/*">
        <label>Prix<input inputmode="decimal" value="NaN"
          onblur="const n = Number(this.value.replace(/\\s*€$/, ''));
            this.value = isNaN(n) ? 'NaN' : n.toFixed(2).replace('.', ',') + ' €'"></label>
        <button type="button" onclick="document.querySelector('aside').innerText='Brouillon enregistré'">
          Sauvegarder le brouillon</button><aside role="status"></aside></form>
        """)
        browser.update(VintedWebContext(itemID: UUID(), photos: 1, remaining: 2, inSeries: true, autoDraft: true))
        let revision = browser.revision
        let data = ["series": "1", "title": "Mew", "description": "Carte", "price": "5,50"]
        let blank = try await browser.perform("blank", revision: revision)
        XCTAssertEqual(blank as? String, "ready")
        let result = try await browser.perform("all", data: data, revision: revision)
        XCTAssertTrue((result as? String)?.contains("Rempli : titre, description, prix") == true)
        let amounts = try await browser.webView.evaluateJavaScript("""
        [document.querySelector('input').value, document.querySelector('[inputmode]').value]
        """)
        XCTAssertEqual(amounts as? [String], ["99", "5,50 €"])
        let saved = try await browser.perform("draft", data: data, revision: revision)
        XCTAssertEqual(saved as? String, "saved")
    }

    func testExportKeepsExistingPriceAndRetriesRejectedSeparatorOnExplicitEdit() async throws {
        let browser = try await loaded("items/42/edit", html: """
        <form><input name="title"><input name="price" value="12,30 €"
          oninput="if(this.value.includes('.')) this.value = 'NaN'"></form>
        """)
        let data = ["price": "5,50"]
        let rev = browser.revision
        _ = try await browser.perform("all", data: data, revision: rev)
        let read = "document.querySelector('[name=price]').value"
        let original = try await browser.webView.evaluateJavaScript(read)
        XCTAssertEqual(original as? String, "12,30 €")
        _ = try await browser.perform("price", data: data, revision: rev)
        let updated = try await browser.webView.evaluateJavaScript(read)
        XCTAssertEqual(updated as? String, "5,50")
    }

    func testPriceResetByRerenderAndWrongAmountBlocksSingleDraft() async throws {
        let browser = try await loaded("items/new", html: """
        <form><input name="title"><textarea name="description"></textarea>
        <input aria-label="Prix" type="tel" value="0" oninput="
          const replacement = this.cloneNode();
          replacement.removeAttribute('oninput');
          replacement.value = '0,00 €';
          setTimeout(() => this.replaceWith(replacement), 20)">
        <button type="button" onclick="document.title='clicked'">Sauvegarder le brouillon</button></form>
        """)
        browser.update(VintedWebContext(itemID: UUID(), photos: 1, remaining: 0, autoDraft: true))
        let rev = browser.revision
        let data = ["title": "Évoli", "description": "Carte", "price": "3,95"]
        _ = try await browser.perform("all", data: data, revision: rev)
        let amount = try await browser.webView.evaluateJavaScript("document.querySelector('[type=tel]').value")
        XCTAssertEqual(amount as? String, "3.95")
        _ = try await browser.webView.evaluateJavaScript("document.querySelector('[type=tel]').value = '395 €'")
        let result = try await browser.perform("draft", data: data, revision: rev)
        XCTAssertEqual(result as? String, "incomplete")
        let title = try await browser.webView.evaluateJavaScript("document.title")
        XCTAssertEqual(title as? String, "")
    }
}
