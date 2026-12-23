import SwiftUI
import SwiftData
import WebKit
import UIKit

/// Unified in-app browser copilot for Vinted & Cardmarket (runs the exact same `kards_overlay.js` as the Safari iOS & Chrome extensions).
struct VintedBridgeView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Query(sort: \StockItem.updatedAt, order: .reverse) private var allItems: [StockItem]

    let item: StockItem?
    var initialPlatform: KardsResalePlatform = .vinted

    @State private var platform: KardsResalePlatform = .vinted
    @State private var coordinator = BridgeWebCoordinator()
    @State private var templateStyle: VintedTemplateStyle = .proCollector
    @State private var usePsychoPrice: Bool = true
    @State private var addNegotiationBuffer: Bool = true
    @State private var toastMessage: String?

    private func computedPrice(for item: StockItem) -> Double {
        let base = item.effectiveSalePriceUnit > 0 ? item.effectiveSalePriceUnit : item.effectiveValuationUnit
        let vintedP = usePsychoPrice
            ? VintedScriptProvider.psychologicalPrice(from: base, addNegotiationBuffer: addNegotiationBuffer)
            : base
        return platform == .cardmarket ? CrosslistEngine.cardmarketPriceMatchingVintedNet(vintedP) : vintedP
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Plateforme", selection: $platform) {
                    ForEach(KardsResalePlatform.allCases) { p in
                        Text(p.label).tag(p)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .onChange(of: platform) { _, newP in
                    loadStartPage(for: newP)
                }

                if let item {
                    HStack(spacing: 8) {
                        Picker("Template", selection: $templateStyle) {
                            ForEach(VintedTemplateStyle.allCases) { s in
                                Text(s.rawValue).tag(s)
                            }
                        }
                        .pickerStyle(.segmented)

                        Toggle("+10 %", isOn: $addNegotiationBuffer)
                            .toggleStyle(.button)
                            .font(.caption.bold())
                            .tint(KardsTokens.accent())
                    }
                    .padding(.horizontal, 12)
                    .padding(.top, 6)

                    HStack {
                        Text("\(platform.label) : \(computedPrice(for: item).formattedEUR())")
                            .font(.footnote.bold())
                            .foregroundStyle(KardsTokens.gain)
                        Spacer()
                        Text("SKU \(item.resolvedSKU)")
                            .font(KardsFont.micro)
                            .foregroundStyle(KardsTokens.textSecondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 4)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if let item {
                            let photoCount = VaultPhotoGalleryStore.shared.photoFilenames(for: item).count
                            Button {
                                runAutoFill(for: item)
                            } label: {
                                Label(photoCount > 0 ? "Auto-Remplir + \(photoCount) photo\(photoCount > 1 ? "s" : "")" : "Auto-Remplir", systemImage: "bolt.fill")
                            }
                            .buttonStyle(KardsProminentStyle())

                            if photoCount > 0 && platform == .vinted {
                                Button {
                                    injectPhotosIntoVinted(for: item)
                                } label: {
                                    Label("Photos (\(photoCount))", systemImage: "photo.stack.fill")
                                }
                                .buttonStyle(KardsQuietStyle())
                            }

                            Button {
                                linkCurrentURL(for: item)
                            } label: {
                                Label("Lier annonce", systemImage: "link")
                            }
                            .buttonStyle(KardsQuietStyle())
                        }

                        Button {
                            injectOverlayAndSync()
                            toastMessage = "Copilote K synchronisé (\(allItems.count) cartes)"
                            Haptics.selection()
                        } label: {
                            Label("Sync Copilote K", systemImage: "arrow.triangle.2.circlepath")
                        }
                        .buttonStyle(KardsQuietStyle())

                        if platform == .vinted {
                            Button {
                                importVisibleSales()
                            } label: {
                                Label("Importer ventes", systemImage: "square.and.arrow.down")
                            }
                            .buttonStyle(KardsQuietStyle())
                        }
                    }
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                }

                if let toastMessage {
                    Text(toastMessage)
                        .font(KardsFont.caption)
                        .foregroundStyle(KardsTokens.gain)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 6)
                }

                VintedWebViewRepresentable(webView: coordinator.webView)
            }
            .background(KardsTokens.canvas)
            .navigationTitle("Extension \(platform.label)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .onAppear {
                platform = initialPlatform
                coordinator.onBridgeEvent = { payload in
                    handleBridgeMessage(payload)
                }
                injectOverlayAndSync()
                loadStartPage(for: platform)
            }
        }
    }

    private func loadStartPage(for p: KardsResalePlatform) {
        let existing: String? = (p == .vinted) ? item?.vintedListingURL : item?.cardmarketURL
        let url = existing.flatMap(URL.init(string:)) ?? URL(string: p.newListingURL)
        if let url {
            coordinator.webView.load(URLRequest(url: url))
        }
    }

    private func injectOverlayAndSync() {
        _ = KardsBridgeProtocol.syncOutgoing(
            items: allItems,
            workspace: container.activeWorkspace,
            urssafRatePercent: container.urssafRatePercent
        )
        let json = KardsBridgeProtocol.outgoingJSONString()
        coordinator.installOverlay(outgoingJSON: json)
    }

    private func handleBridgeMessage(_ dict: [String: Any]) {
        guard let kindStr = dict["kind"] as? String,
              let kind = KardsBridgeIncomingEvent.Kind(rawValue: kindStr) else { return }
        let idStr = dict["stockItemId"] as? String
        let event = KardsBridgeIncomingEvent(
            kind: kind,
            platform: dict["platform"] as? String ?? platform.rawValue,
            stockItemId: idStr.flatMap(UUID.init(uuidString:)) ?? item?.id,
            url: dict["url"] as? String,
            title: dict["title"] as? String,
            amountEUR: dict["amountEUR"] as? Double,
            buyerName: dict["buyerName"] as? String,
            orderRef: dict["orderRef"] as? String,
            viewsCount: dict["viewsCount"] as? Int,
            favoritesCount: dict["favoritesCount"] as? Int
        )
        if let msg = KardsBridgeProtocol.applyIncomingEvent(event, items: allItems, context: modelContext) {
            toastMessage = msg
            Haptics.success()
        }
    }

    private func runAutoFill(for item: StockItem) {
        let draft = CrosslistEngine.buildDraft(
            for: item,
            platform: platform,
            templates: KardsSuiteStore.shared.state.customTemplates
        )
        let price = computedPrice(for: item)
        let script = VintedScriptProvider.autoFillScript(title: draft.title, description: draft.body, priceEUR: price)
        coordinator.webView.evaluateJavaScript(script) { result, _ in
            if let str = result as? String, str.hasPrefix("OK") {
                toastMessage = "Pré-rempli (\(price.formattedEUR())) ! Injection des photos…"
                Haptics.success()
                if platform == .vinted {
                    injectPhotosIntoVinted(for: item)
                }
            } else {
                UIPasteboard.general.string = "\(draft.title)\n\n\(draft.body)"
                toastMessage = "Texte copié en secours (ouvre le formulaire \(platform.label))."
                Haptics.notification(.warning)
            }
        }
    }

    /// Injects all local photos associated with `item` directly into Vinted's `<input type="file">` via DataTransfer.
    private func injectPhotosIntoVinted(for item: StockItem) {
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

    private func linkCurrentURL(for item: StockItem) {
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

    private func importVisibleSales() {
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

    private struct ImportedVintedSale: Codable {
        let title: String
        let price: Double
    }
}

@MainActor
private final class BridgeWebCoordinator: NSObject, WKScriptMessageHandler {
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

private struct VintedWebViewRepresentable: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
