import SwiftUI
import SwiftData
import XCTest
import WebKit
@testable import PokeVaultUltra

@MainActor final class LocalRenderTests: XCTestCase {
    func testRender() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["KARDS_RENDER_ONLY"] != nil, "Captures sur simulateur à la demande")
        let app = AppContainer()
        let schema = Schema([StockItem.self, Binder.self, SaleRecord.self, PurchaseRecord.self, Parcel.self, SupplyItem.self, ClientContact.self, WishlistItem.self, OpeningSession.self, PriceSnapshot.self])
        let store = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)])
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let small = window.bounds.width < 400
        let prefs = UserDefaults.standard
        let only = ProcessInfo.processInfo.environment["KARDS_RENDER_ONLY"].flatMap { $0.isEmpty ? nil : $0.split(separator: ",").map(String.init) }
        let oldBackup = prefs.object(forKey: "kards.autoBackup.last.v1")
        prefs.set(Date(), forKey: "kards.autoBackup.last.v1")
        let oldRefresh = QoLPreferences.defaults.object(forKey: "pv.lastAutoQuoteRefresh")
        QoLPreferences.defaults.set(Date().timeIntervalSince1970, forKey: "pv.lastAutoQuoteRefresh")
        let oldFilter = prefs.object(forKey: "kards.stock.filter")
        prefs.set("all", forKey: "kards.stock.filter")
        let oldSpace = prefs.string(forKey: "kards.studio.space")
        let oldOnboard = QoLPreferences.defaults.object(forKey: KardsLaunchScreens.onboardingKey)
        let oldVer = QoLPreferences.defaults.object(forKey: KardsLaunchScreens.whatsNewKey)
        QoLPreferences.defaults.set(true, forKey: KardsLaunchScreens.onboardingKey)
        QoLPreferences.defaults.set(KardsLaunchScreens.currentVersion, forKey: KardsLaunchScreens.whatsNewKey)
        defer {
            window.isHidden = true
            prefs.set(oldBackup, forKey: "kards.autoBackup.last.v1")
            QoLPreferences.defaults.set(oldRefresh, forKey: "pv.lastAutoQuoteRefresh")
            prefs.set(oldFilter, forKey: "kards.stock.filter")
            prefs.set(oldSpace, forKey: "kards.studio.space")
            QoLPreferences.defaults.set(oldOnboard, forKey: KardsLaunchScreens.onboardingKey)
            QoLPreferences.defaults.set(oldVer, forKey: KardsLaunchScreens.whatsNewKey)
        }
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
        func capture(_ label: String, _ content: some View) async throws {
            if let only, !only.contains(where: { label.hasPrefix($0) }) { return }
            let host = UIHostingController(rootView: content.environment(app).environment(app.privacyManager)
                .environment(\.kards, app.surfaceTheme.palette)
                .environment(\.locale, Locale(identifier: "fr_FR"))
                .dynamicTypeSize(small ? .xLarge : .large)
                .preferredColorScheme(app.surfaceTheme.preferredScheme)
                .tint(app.surfaceTheme.palette.accent(app.activeWorkspace)).modelContainer(store))
            window.rootViewController = host
            window.makeKeyAndVisible()
            if label.hasPrefix("Web") {
                func findBrowser(_ view: UIView) -> WKWebView? {
                    if let browser = view as? WKWebView { return browser }
                    for child in view.subviews {
                        if let browser = findBrowser(child) { return browser }
                    }
                    return nil
                }
                var ready = false
                for _ in 0..<100 {
                    try await Task.sleep(for: .milliseconds(75))
                    guard let browser = findBrowser(host.view), !browser.isLoading, browser.url != nil else { continue }
                    let count = try await browser.evaluateJavaScript("document.querySelectorAll('[data-kards-tools=main]').length")
                    ready = count as? Int == 1
                    if ready { break }
                }
                XCTAssertTrue(ready, label)
                // DOM readiness can precede WebKit's composited frame on the compact simulator.
                if let browser = findBrowser(host.view) {
                    if label == "WebChamps" {
                        _ = try await browser.evaluateJavaScript("document.querySelector('[data-kards-tools=main] [aria-expanded]').click()")
                    }
                    _ = try await browser.takeSnapshot(configuration: nil)
                }
            }
            try await Task.sleep(for: .milliseconds(["Tab","Stock","Web","Fiches","Dressing"].contains(where: label.hasPrefix) ? 1100 : 325))
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            try XCTUnwrap(image.pngData()).write(to: dir.appendingPathComponent("render\(label).png"))
        }
        app.selectedTab = .stocks
        try await capture("StockVide", RootNavigationView())
        let first = StockItem(name: "Dracaufeu ex", setName: "151", quantity: 1, purchasePriceUnit: 18, marketQuoteUnit: 58.75)
        first.targetSalePriceUnit = 39.95
        first.isListedOnVinted = true
        store.mainContext.insert(first)
        for name in ["Évolutions Prismatiques", "Pikachu", "Florizarre", "Tortank"] {
            store.mainContext.insert(StockItem(name: name, setName: "Collection", quantity: 1, purchasePriceUnit: 1, marketQuoteUnit: 23))
        }
        store.mainContext.insert(Parcel(trackingNumber: "FR234", carrier: "Mondial Relay", status: .toPrepare, recipientName: "Alex", saleSummary: "Carte 151"))
        try store.mainContext.save()

        if only?.contains("Dressing") == true {
            let card = StockItem(name: "Évoli", setName: "151", quantity: 1, marketQuoteUnit: 3)
            card.isPersonal = app.activeWorkspace == .perso
            store.mainContext.insert(card)
            try store.mainContext.save()
            let queue = VintedPublicationQueue.shared
            queue.flagUnconfirmed(card.id, true)
            defer { queue.flagUnconfirmed(card.id, false) }
            app.selectedTab = .vinted
            try await capture("DressingAvant", RootNavigationView())
            try await capture("DressingVerification", VintedDraftRecoverySheet {})
            XCTAssertTrue(queue.markOnline(card, link: nil, scope: app.activeWorkspace, context: store.mainContext))
            try await capture("DressingApres", RootNavigationView())
            return
        }

        prefs.set("Photos Vinted", forKey: "kards.studio.space")
        for (label, tab) in [("TabAccueil", MainTab.dashboard), ("TabStock", .stocks), ("TabScan", .scanner), ("TabVendre", .vinted), ("TabPhotos", .social)] {
            app.selectedTab = tab
            try await capture(label, RootNavigationView())
        }
        app.selectedTab = .stocks
        prefs.set("withPhoto", forKey: "kards.stock.filter")
        try await capture("TabAvecPhotos", RootNavigationView())
        if only?.contains(where: { "StockPhoto".hasPrefix($0) || $0.hasPrefix("Fiches") }) == true {
            let image = UIGraphicsImageRenderer(size: CGSize(width: 180, height: 250)).image { ctx in
                UIColor.systemIndigo.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: 180, height: 250))
                UIImage(systemName: "camera.fill")?.withTintColor(.white, renderingMode: .alwaysOriginal)
                    .draw(in: CGRect(x: 50, y: 95, width: 80, height: 60))
            }
            let filename = try await ImageCacheManager.shared.saveLocalImage(image)
            let urls = await ImageCacheManager.shared.shareablePhotos([filename])
            let url = try XCTUnwrap(urls.first)
            defer {
                first.localImageFilename = nil
                XCTAssertNoThrow(try FileManager.default.removeItem(at: url))
            }
            first.localImageFilename = filename
            try store.mainContext.save()
            try await capture("StockPhoto", RootNavigationView())
            prefs.set("noPhoto", forKey: "kards.stock.filter")
            try await capture("StockPhotoSans", RootNavigationView())
            if only?.contains(where: { $0.hasPrefix("Fiches") }) == true {
                let url = try XCTUnwrap(URL(string: KardsResalePlatform.vinted.newListingURL))
                let html = "<meta name='viewport' content='width=device-width'><main><h1>Vends ton article</h1></main>"
                func picker() -> VintedBridgeView {
                    VintedBridgeView(item: nil, fixture: (html, url), fixtureReady: { view in
                        Task { @MainActor in
                            for _ in 0..<50 {
                                if view.page == .create && !view.browser.loading {
                                    view.handle("pick")
                                    return
                                }
                                try await Task.sleep(for: .milliseconds(50))
                            }
                            XCTFail("Formulaire Vinted indisponible")
                        }
                    })
                }
                prefs.set("toList", forKey: "kards.stock.filter")
                try await capture("FichesStockVide", RootNavigationView())
                try await capture("FichesVide", picker())
                let card = StockItem(name: "Évoli", setName: "151", quantity: 1, marketQuoteUnit: 3)
                card.isPersonal = app.activeWorkspace == .perso
                card.localImageFilename = filename
                store.mainContext.insert(card)
                try store.mainContext.save()
                try await capture("FichesStockPhoto", RootNavigationView())
                try await capture("FichesPhoto", picker())
            }
        }
        prefs.set("all", forKey: "kards.stock.filter")
        app.selectedTab = .social
        prefs.set("Vidéos TikTok", forKey: "kards.studio.space")
        try await capture("StudioVideos", SocialStudioHubView())
        try await capture("StudioPlanifier", SocialStudioHubView(section: .planner))
        for section in VintedHubSection.allCases {
            try await capture("Vinted-\(section)", NavigationStack { VintedHubView(section: section) })
        }
        for (label, index) in [("Ventes", 0), ("Colis", 1), ("Achats", 3), ("Fournitures", 4), ("Clients", 5)] {
            try await capture("Vendre-\(label)", NavigationStack { SalesHubView(showsOverview: false, section: index) })
        }
        try await capture("Fiche", NavigationStack { ItemDetailView(item: first) })
        try await capture("FicheRapide", NexusCardSheet(item: first))
        try await capture("Ajouter", EditItemSheet(existingItem: nil))
        try await capture("Modifier", EditItemSheet(existingItem: first))
        try await capture("VenteRapide", QuickSaleSheet(item: first))
        try await capture("Annonce", VintedListingGeneratorSheet(item: first))
        #if DEBUG
        if only?.contains(where: { $0.hasPrefix("Web") }) == true {
            let unlisted = StockItem(name: "Dracaufeu ex", setName: "151", quantity: 1, marketQuoteUnit: 39.95)
            store.mainContext.insert(unlisted)
            for (name, path, content) in [
                ("Accueil","","<h2>Accueil</h2>"),
                ("Annonce","items/new","<form><h2>Vends ton article</h2><div><input placeholder='Dis aux membres ce que tu vends'></div><div><textarea placeholder='Donne plus de détails aux membres'></textarea></div><select name='category_id'><option value=''>Sélectionne une catégorie</option></select><div><input placeholder='0,00 €'></div><button type='button'>Sauvegarder le brouillon</button><button>Mettre en ligne</button></form>"),
                ("Edition","items/123/edit","<form><h2>Modifier l’annonce</h2><div><input name='title' value='Dracaufeu ex'></div><div><textarea name='description'>Carte française</textarea></div><div><input name='price' value='39,95'></div><button>Enregistrer</button></form>"),
                ("Vide","items/new","<h1>Vends ton article</h1><form><input placeholder='Dis aux membres ce que tu vends'></form>"),
                ("Messages","inbox/123","<h2>Conversation</h2><form><textarea name='message' placeholder='Message'></textarea><button>Envoyer</button></form>"),
                ("Fiche","items/123-carte","<h2>Dracaufeu ex</h2>22 vues · 3 favoris"),
                ("Commandes","my_orders","<h2>Mes ventes</h2><a href='/transaction/123'>Dracaufeu ex<br>39,95 €</a>"),
                ("Dressing","member/123","<h2>Dressing</h2><a href='/items/123'>Dracaufeu ex<br>39,95 €</a>"),
                ("Recherche","catalog","<h2>Résultats</h2><a href='/items/123'>Dracaufeu ex<br>39,95 €</a>")
            ] {
                let html = """
                <meta name="viewport" content="width=device-width"><meta charset="utf-8">
                <style>body{font: -apple-system-body;padding:12px}input,textarea,select,button{font:inherit;padding:10px;max-width:100%;box-sizing:border-box}input,textarea{width:100%}div{margin-bottom:12px}</style>
                <small>Simulation locale · données de test</small><main>\(content)</main>
                """
                let url = try XCTUnwrap(URL(string: "https://www.vinted.fr/\(path)"))
                let card = name == "Vide" ? nil : (name == "Annonce" ? unlisted : first)
                try await capture("Web\(name)", VintedBridgeView(item: card, fixture: (html, url)))
                if name == "Annonce" {
                    try await capture("WebChamps", VintedBridgeView(item: card, fixture: (html, url)))
                }
                if name == "Messages" {
                    let dark = "<style>html{color-scheme:dark;background:#15171a;color:white}</style>" + html
                    try await capture("WebSombre", VintedBridgeView(item: card, fixture: (dark, url)))
                }
            }
        }
        #endif
        try await capture("Outils", MoreHubView())
        try await capture("Recherche", KardsSearchView())
        try await capture("Bilan", NavigationStack { QGDashboardView() })
        try await capture("Bienvenue", KardsOnboardingView())
        try await capture("Nouveautes", KardsWhatsNewView())
        try await capture("Connexion", AuthGateView())
        for tool in KardsFeatureCatalog.tools where ![.scannerTab, .salesTab, .socialHub].contains(tool.destination) {
            try await capture("Outil-\(tool.destination.rawValue)", KardsFeatureScreen(destination: tool.destination))
            if let group = KardsToolGroup.group(containing: tool.destination) {
                for member in group.members where member.destination != group.lead {
                    try await capture("Outil-\(tool.destination.rawValue)-\(member.destination.rawValue)",
                                      KardsFeatureScreen(destination: member.destination))
                }
            }
        }
    }
}
