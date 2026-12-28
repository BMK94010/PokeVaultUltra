import SwiftUI
import WebKit
import Combine

struct VintedWebContext: Equatable {
    let itemID: UUID?
    let photos: Int
    let remaining: Int
    var inSeries = false
    var autoDraft = false
}

@MainActor
final class VintedWebCoordinator: NSObject, ObservableObject, WKNavigationDelegate {
    @Published private(set) var url: URL?
    @Published private(set) var loading = false
    @Published private(set) var failure: String?
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var darkPage = false
    private(set) var revision = UUID().uuidString
    let actions = PassthroughSubject<String, Never>()
    let drafts = VintedDraftMonitor()
    let marketEvents = PassthroughSubject<[String: Any], Never>()
    let webView: WKWebView
    private let world = WKContentWorld.world(name: "KARDS")
    private var observation: NSKeyValueObservation?
    private var backgroundObservation: NSKeyValueObservation?
    private var context: VintedWebContext?
    private var marketJSON = "{}"
    private var requestedURL: URL?
    private var lastFinished: WKNavigation?
    #if DEBUG
    var draftFixture: String?
    #endif
    private var page: VintedWebPage { VintedWebPage.identify(url) }

    override init() {
        let config = WKWebViewConfiguration()
        let controller = config.userContentController
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        let relay = Relay()
        relay.owner = self
        controller.add(relay, contentWorld: world, name: "kardsPage")
        controller.add(relay, contentWorld: world, name: "kardsBridge")
        do {
            let file = try ["kards_vinted_tools", "kards_vinted_price", "kards_vinted_page"]
                .map(Self.resource).joined(separator: "\n")
            controller.addUserScript(WKUserScript(source: file, injectionTime: .atDocumentEnd,
                                                  forMainFrameOnly: true, in: world))
        } catch {
            failure = "Outils Vinted introuvables."
        }
        webView.navigationDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        observation = webView.observe(\.url, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.locationChanged() }
        }
        backgroundObservation = webView.observe(\.underPageBackgroundColor, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.updateAppearance() }
        }
    }

    static func resource(_ name: String) throws -> String {
        guard let file = Bundle.main.url(forResource: name, withExtension: "js") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try String(contentsOf: file, encoding: .utf8)
    }

    @discardableResult func open(_ address: String) -> WKNavigation? {
        guard let target = URL(string: address), VintedWebPage.platform(target) != nil else { return nil }
        drafts.reset()
        requestedURL = target
        loading = true
        revision = UUID().uuidString
        #if DEBUG
        if let draftFixture, address == KardsResalePlatform.vinted.newListingURL {
            return webView.loadHTMLString(draftFixture, baseURL: target)
        }
        #endif
        return webView.load(URLRequest(url: target))
    }

    func newDraftForm() async throws -> String? {
        let address = KardsResalePlatform.vinted.newListingURL
        guard let navigation = open(address) else { return nil }
        for _ in 0..<100 {
            try await Task.sleep(for: .milliseconds(200))
            if failure != nil { return nil }
            if loading { continue }
            guard lastFinished === navigation, url?.absoluteString == address else { return nil }
            let expected = revision
            let state = try await perform("blank", revision: expected) as? String
            if state == "ready" { return expected }
            if state == "occupied" { return nil }
        }
        return nil
    }

    func retry() {
        if let target = requestedURL { open(target.absoluteString) }
        else { webView.reload() }
    }

    func update(_ context: VintedWebContext) {
        guard self.context != context else { return }
        if self.context?.itemID != context.itemID { drafts.reset() }
        self.context = context
        configurePage()
    }

    func updateMarket(_ json: String) {
        marketJSON = json
        if VintedWebPage.platform(webView.url) == .cardmarket { installMarket() }
    }

    private func installMarket() {
        do {
            let script = try Self.resource("kards_overlay")
            let guarded = """
            if (['https://www.cardmarket.com','https://cardmarket.com'].includes(location.origin)) {
              window.__kardsBridgeData = JSON.parse(payload);
              \(script)
            }
            """
            webView.callAsyncJavaScript(guarded, arguments: ["payload": marketJSON], in: nil, in: world)
        } catch { failure = "Assistant Cardmarket indisponible." }
    }

    private func locationChanged() {
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        if webView.url != url {
            url = webView.url
            configurePage()
        }
    }

    private func configurePage() {
        revision = UUID().uuidString
        if let url, !VintedDraftMonitor.accepts(url) { drafts.reset() }
        guard let context, let url, VintedWebPage.platform(url) == .vinted else { return }
        if page == .create, !loading { drafts.configure(revision: revision, itemID: context.itemID) }
        let data: [String: Any] = [
            "page": page.rawValue, "path": url.path(percentEncoded: true),
            "revision": revision, "hasItem": context.itemID != nil,
            "count": context.photos, "remaining": context.remaining, "inSeries": context.inSeries,
            "autoDraft": context.autoDraft, "theme": pageTheme
        ]
        webView.callAsyncJavaScript("window.__kardsPage?.update(info)", arguments: ["info": data], in: nil, in: world)
    }

    var pagePalette: KardsPalette { (darkPage ? KardsSurfaceTheme.onyx : .givre).palette }
    var pageSurface: Color { darkPage ? pagePalette.surface : pagePalette.surfaceFloating }

    private var pageTheme: [String: String] {
        let accent = css(KardsTokens.vintedInk(onDarkPage: darkPage))
        let base = css(pageSurface)
        return ["base": base, "ink": css(pagePalette.textMuted), "accent": accent,
                "line": "color-mix(in srgb, \(accent) 16%, \(base))",
                "tint": "color-mix(in srgb, \(css(KardsTokens.vinted)) 11%, \(base))"]
    }

    private func updateAppearance() {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
        guard webView.underPageBackgroundColor.getRed(&r, green: &g, blue: &b, alpha: &alpha) else { return }
        let dark = alpha > 0.5 && (r * 0.2126 + g * 0.7152 + b * 0.0722) < 0.5
        guard darkPage != dark else { return }
        darkPage = dark
        guard VintedWebPage.platform(url) == .vinted else { return }
        webView.callAsyncJavaScript("window.__kardsPage?.tint(theme)", arguments: ["theme": pageTheme], in: nil, in: world)
    }

    private func css(_ color: Color) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
        guard UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &alpha) else { return "" }
        return "rgb(\(Int(r * 255)),\(Int(g * 255)),\(Int(b * 255)))"
    }

    func restoreControls() { configurePage() }

    func cancelPendingActions() {
        drafts.reset()
        revision = UUID().uuidString
        webView.callAsyncJavaScript("window.__kardsPage?.update({path:location.pathname,page:'other'})", in: nil, in: world)
    }

    func perform(_ action: String, data: [String: String] = [:], revision expected: String) async throws -> Any? {
        guard valid(expected), page.allows(action) else { throw CancellationError() }
        func invoke() async throws -> Any? {
            try await webView.callAsyncJavaScript(
                "return window.__kardsPage?.run(revision, action, data)",
                arguments: ["revision": expected, "action": action, "data": data], contentWorld: world)
        }
        if action == "draft" {
            return try await drafts.save(revision: expected, browser: self, click: invoke)
        }
        let result = try await invoke()
        guard valid(expected) else { throw CancellationError() }
        return result
    }

    func sendPhotos(_ json: String, revision expected: String) async throws -> String? {
        guard valid(expected), page.allows("photos") else { throw CancellationError() }
        let script = "return " + VintedPhotoInjection.script(filesJSON: "JSON.parse(files)",
            input: "window.__kardsPage?.run(revision, 'photoInput', {})")
        let result = try await webView.callAsyncJavaScript(script, arguments: ["files": json, "revision": expected],
                                                           contentWorld: world)
        guard valid(expected) else { throw CancellationError() }
        return result as? String
    }

    func fillMarket(_ draft: VintedWebDraft) async throws -> Bool {
        guard VintedWebPage.platform(webView.url) == .cardmarket else { return false }
        let script = """
        if (!['https://www.cardmarket.com','https://cardmarket.com'].includes(location.origin)) return false;
        const comment = document.querySelector('textarea[name="comments"],input[name="comments"]');
        const amount = document.querySelector('input[name="price"]');
        for (const [el,value] of [[comment,text],[amount,price]]) {
          if (!el) continue;
          el.value = value;
          el.dispatchEvent(new Event('input',{bubbles:true}));
          el.dispatchEvent(new Event('change',{bubbles:true}));
        }
        return !!(comment && amount);
        """
        return try await webView.callAsyncJavaScript(script, arguments: [
            "text": draft.description, "price": String(format: "%.2f", draft.price)
        ], contentWorld: world) as? Bool == true
    }

    func valid(_ expected: String) -> Bool {
        !loading && failure == nil && webView.url == url && revision == expected && !Task.isCancelled
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        drafts.navigationStarted()
        failure = nil
        loading = true
        revision = UUID().uuidString
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        lastFinished = navigation
        loading = false
        failure = nil
        requestedURL = nil
        updateAppearance()
        locationChanged()
        configurePage()
        if VintedWebPage.platform(url) == .cardmarket { installMarket() }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        navigationFailed(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        navigationFailed(error)
    }

    private func navigationFailed(_ error: Error) {
        if (error as NSError).code == NSURLErrorCancelled { return }
        loading = false
        failure = "Page indisponible. Vérifie ta connexion."
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loading = false
        failure = "La page a été interrompue."
    }

    @MainActor private final class Relay: NSObject, WKScriptMessageHandler {
        weak var owner: VintedWebCoordinator?

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let owner, message.frameInfo.isMainFrame, message.webView === owner.webView,
                  let body = message.body as? [String: Any],
                  let url = owner.webView.url, message.frameInfo.securityOrigin.host == url.host,
                  message.frameInfo.securityOrigin.protocol == "https" else { return }
            if message.name == "kardsPage", let action = body["action"] as? String,
               ["autoDraft", "manualDraft"].contains(action), let revision = body["revision"] as? String,
               VintedDraftMonitor.accepts(url) {
                owner.drafts.clicked(revision: revision, manualTitle: body["title"] as? String)
            } else if message.name == "kardsPage", body["action"] as? String == "ready", VintedWebPage.platform(url) == .vinted {
                owner.locationChanged()
                owner.configurePage()
            } else if message.name == "kardsBridge", VintedWebPage.platform(url) == .cardmarket {
                owner.marketEvents.send(body)
            } else if message.name == "kardsPage", let revision = body["revision"] as? String,
                      owner.valid(revision), body["path"] as? String == url.path(percentEncoded: true),
                      let action = body["action"] as? String, owner.page.allows(action) {
                owner.actions.send(action)
            }
        }
    }
}

struct VintedWebViewRepresentable: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
