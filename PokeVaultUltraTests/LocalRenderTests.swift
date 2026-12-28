import SwiftUI
import SwiftData
import XCTest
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
            try await Task.sleep(for: .milliseconds((label.hasPrefix("Tab") || label.hasPrefix("Stock")) ? 1100 : 325))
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

        prefs.set("Photos Vinted", forKey: "kards.studio.space")
        for (label, tab) in [("TabAccueil", MainTab.dashboard), ("TabStock", .stocks), ("TabScan", .scanner), ("TabVendre", .vinted), ("TabPhotos", .social)] {
            app.selectedTab = tab
            try await capture(label, RootNavigationView())
        }
        app.selectedTab = .stocks
        prefs.set("withPhoto", forKey: "kards.stock.filter")
        try await capture("TabAvecPhotos", RootNavigationView())
        if only?.contains(where: { "StockPhoto".hasPrefix($0) }) == true {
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
