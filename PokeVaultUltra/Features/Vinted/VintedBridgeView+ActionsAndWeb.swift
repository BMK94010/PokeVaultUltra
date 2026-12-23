import SwiftUI
import SwiftData
import WebKit
import UIKit

extension VintedBridgeView {
    func injectPhotosIntoVinted(for item: StockItem) {
        let filenames = VaultPhotoGalleryStore.shared.photoFilenames(for: item)
        guard !filenames.isEmpty else {
            toastMessage = "Aucune photo associée à cette carte (ajoute-en depuis sa fiche)."
            return
        }

        Task { @MainActor in
            var encodedFiles: [[String: String]] = []
            for (idx, filename) in filenames.prefix(10).enumerated() {
                if let img = await ImageCacheManager.shared.loadLocalImage(filename: filename),
                   let data = img.jpegData(compressionQuality: 0.85) {
                    encodedFiles.append([
                        "name": "kards_\(idx + 1).jpg",
                        "b64": data.base64EncodedString()
                    ])
                }
            }
            guard !encodedFiles.isEmpty,
                  let jsonData = try? JSONSerialization.data(withJSONObject: encodedFiles),
                  let jsonStr = String(data: jsonData, encoding: .utf8) else {
                toastMessage = "Impossible de charger les photos locales."
                return
            }

            let js = """
            (function() {
                try {
                    const items = \(jsonStr);
                    const input = document.querySelector('input[type="file"][accept*="image"], input[type="file"]');
                    if (!input) return 'NO_INPUT';
                    const dt = new DataTransfer();
                    for (const item of items) {
                        const bin = atob(item.b64);
                        const bytes = new Uint8Array(bin.length);
                        for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
                        const file = new File([bytes], item.name, { type: 'image/jpeg' });
                        dt.items.add(file);
                    }
                    input.files = dt.files;
                    input.dispatchEvent(new Event('input', { bubbles: true }));
                    input.dispatchEvent(new Event('change', { bubbles: true }));
                    return 'OK_' + dt.files.length;
                } catch (e) {
                    return 'ERR_' + e.message;
                }
            })();
            """

            coordinator.webView.evaluateJavaScript(js) { res, _ in
                if let str = res as? String, str.hasPrefix("OK_") {
                    let count = str.replacingOccurrences(of: "OK_", with: "")
                    toastMessage = "\(count) photo(s) injectée(s) sur Vinted ! Vérifie et clique Publier."
                    Haptics.success()
                } else {
                    toastMessage = "Ouvre la page « Vendre un article » sur Vinted puis clique Photos."
                }
            }
        }
    }

    func linkCurrentURL(for item: StockItem) {
        guard let url = coordinator.webView.url?.absoluteString else { return }
        if platform == .cardmarket {
            item.cardmarketURL = url
            item.cardmarketStatus = .online
            item.cardmarketListedAt = Date()
        } else {
            item.vintedListingURL = url
            item.vintedStatus = .online
            item.vintedListedAt = item.vintedListedAt ?? Date()
            item.vintedLastRefreshAt = Date()
        }
        item.updatedAt = Date()
        KardsPersistence.save(modelContext) { toastMessage = $0 }
        KardsSuiteStore.shared.recordDailyAction()
        toastMessage = "Annonce \(platform.label) liée au stock."
        Haptics.success()
    }

    func importVisibleSales() {
        coordinator.webView.evaluateJavaScript(VintedScriptProvider.importVisibleSalesScript) { result, _ in
            guard let json = result as? String,
                  let data = json.data(using: .utf8),
                  let parsed = try? JSONDecoder().decode([ImportedVintedSale].self, from: data),
                  !parsed.isEmpty else {
                toastMessage = "Ouvre 'Mes commandes' sur Vinted pour importer."
                return
            }
            let year = Calendar.current.component(.year, from: Date())
            for (idx, row) in parsed.enumerated() {
                modelContext.insert(SaleRecord(
                    receiptNumber: "VNT-\(year)-\(Int.random(in: 1000...9999))-\(idx)",
                    date: Date(),
                    itemName: row.title,
                    grossAmountEUR: row.price,
                    channel: .vinted
                ))
            }
            KardsPersistence.save(modelContext) { toastMessage = $0 }
            toastMessage = "\(parsed.count) vente(s) Vinted importée(s)."
            Haptics.success()
        }
    }
}

struct ImportedVintedSale: Codable {
    let title: String
    let price: Double
}

@MainActor
final class BridgeWebCoordinator: NSObject, WKScriptMessageHandler {
    let webView: WKWebView
    var onBridgeEvent: (([String: Any]) -> Void)?

    override init() {
        let config = WKWebViewConfiguration()
        self.webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        config.userContentController.add(self, name: "kardsBridge")
    }

    func installOverlay(outgoingJSON: String) {
        let ucc = webView.configuration.userContentController
        ucc.removeAllUserScripts()
        let bootstrap = "window.__kardsBridgeData = \(outgoingJSON);"
        ucc.addUserScript(WKUserScript(source: bootstrap, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        if let jsURL = Bundle.main.url(forResource: "kards_overlay", withExtension: "js"),
           let js = try? String(contentsOf: jsURL, encoding: .utf8) {
            ucc.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
            webView.evaluateJavaScript("\(bootstrap) if (window.__kardsRefreshOverlay) window.__kardsRefreshOverlay(\(outgoingJSON));")
        }
    }

    nonisolated func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "kardsBridge", let dict = message.body as? [String: Any] else { return }
        Task { @MainActor in
            self.onBridgeEvent?(dict)
        }
    }
}

struct VintedWebViewRepresentable: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
