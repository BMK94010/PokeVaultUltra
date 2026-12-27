import Foundation
import Observation

enum MainTab: Int, CaseIterable, Identifiable {
    case dashboard = 0
    case stocks = 1
    case scanner = 2
    case social = 3
    case sales = 4
    case more = 5
    case vinted = 6
    case feed = 7

    var id: Int { rawValue }

    /// The five spaces of the dock, in reading order.
    static let dock: [MainTab] = [.dashboard, .stocks, .scanner, .vinted, .social]

    var title: String {
        switch self {
        case .dashboard: return "Accueil"
        case .stocks: return "Stock"
        case .scanner: return "Scan"
        case .feed: return "Fil"
        case .social: return "Studio"
        case .sales: return "Ventes"
        case .more: return "Plus"
        case .vinted: return "Vendre"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: return "house.fill"
        case .stocks: return "rectangle.stack.fill"
        case .feed: return "bolt.horizontal.fill"
        case .scanner: return "camera.viewfinder"
        case .social: return "camera.fill"
        case .sales: return "eurosign.circle.fill"
        case .more: return "ellipsis.circle.fill"
        case .vinted: return "tag.fill"
        }
    }
}

@Observable
@MainActor
final class AppContainer {
    let privacyManager = PrivacyManager()
    let authManager = AuthManager()
    let pokepokaSyncService = PokePokaSyncService()

    let tcgdexService = TCGdexService()
    let pokemonTCGService = PokemonTCGService()
    let sealedCatalogService = SealedCatalogService()
    let currencyService = CurrencyService()
    let pricingService: PricingService

    var selectedTab: MainTab = .dashboard
    var showQuickCommand: Bool = false
    /// Set by a home-screen shortcut or a `pokevault://` link: "photos", "videos" or "colis".
    var pendingShortcut: String?
    var showUniversalPortal: Bool = false
    /// Bumped by the dock centre button while the Scanner is open: sends the current frame to the « File Devin » queue.
    var scannerShutterSerial = 0
    var deepLinkedItemId: UUID?
    /// pokevault://sold/<uuid> — opens the sale sheet of this item (e.g. from a Vinted « vendu » notification shortcut).
    var deepLinkedSoldItemId: UUID?
    var incomingThermalPDFURL: URL?

    // KARDS v11.0 DA & Spatial UX State
    var surfaceTheme: KardsSurfaceTheme {
        didSet {
            UserDefaults.standard.set(surfaceTheme.rawValue, forKey: "kards.surfaceTheme")
            KardsTokens.apply(surfaceTheme)
        }
    }
    var focusMode: KardsFocusMode = .all
    var leftHandedMode: Bool {
        didSet { UserDefaults.standard.set(leftHandedMode, forKey: "kards.leftHanded") }
    }
    var pinnedPortalToolIds: [String] {
        didSet { UserDefaults.standard.set(pinnedPortalToolIds, forKey: "kards.pinnedPortalTools") }
    }
    var recentToolIds: [String] {
        didSet { UserDefaults.standard.set(recentToolIds.joined(separator: ","), forKey: "kards.portal.recentTools") }
    }
    var collapsedHubSections: [String] {
        didSet { UserDefaults.standard.set(collapsedHubSections, forKey: "kards.hub.collapsedSections") }
    }

    func recordToolUse(_ destination: KardsPortalDestination) {
        recentToolIds = KardsToolShortcuts.recorded(destination.rawValue, in: recentToolIds)
    }

    func toggleFavoriteTool(_ id: String) {
        pinnedPortalToolIds = KardsToolShortcuts.toggledFavorite(id, in: pinnedPortalToolIds)
    }
    var nextStep: KardsNextStepSuggestion?
    var nextStepEnabled: Bool = QoLPreferences.defaults.object(forKey: KardsNextStep.enabledKey) as? Bool ?? true {
        didSet { QoLPreferences.defaults.set(nextStepEnabled, forKey: KardsNextStep.enabledKey) }
    }

    /// Shows the « étape suivante » banner for 8 s after a finished step.
    func proposeNextStep(after event: KardsNextStepEvent) {
        guard nextStepEnabled, let suggestion = KardsNextStep.suggestion(after: event) else { return }
        nextStep = suggestion
        Task {
            try? await Task.sleep(for: .seconds(KardsNextStep.bannerSeconds))
            if nextStep == suggestion { nextStep = nil }
        }
    }

    var activeTaskPillText: String? = nil
    var toastMessage: String? = nil
    var toastUndoAction: (() -> Void)? = nil

    func showKardsToast(_ message: String, undo: (() -> Void)? = nil) {
        toastMessage = message
        toastUndoAction = undo
        Task {
            try? await Task.sleep(for: .seconds(4.5))
            if toastMessage == message {
                toastMessage = nil
                toastUndoAction = nil
            }
        }
    }

    var activeWorkspace: WorkspaceScope {
        didSet {
            UserDefaults.standard.set(activeWorkspace.rawValue, forKey: "pv.workspaceScope")
            KardsTokens.apply(workspace: activeWorkspace)
        }
    }

    var urssafRatePercent: Double {
        didSet { UserDefaults.standard.set(urssafRatePercent, forKey: "pv.urssafRate") }
    }

    /// Taux appliqué aux calculs de marge : 0 si la fiscalité est coupée ; en Perso, la taxe ne vise que les ventes > 5 000 €.
    var effectiveTaxRatePercent: Double {
        KardsFiscalSettings.rate(isPersonal: activeWorkspace == .perso, proRate: urssafRatePercent)
    }

    var preferredColorSchemeRaw: String {
        didSet { UserDefaults.standard.set(preferredColorSchemeRaw, forKey: "pv.colorScheme") }
    }

    init() {
        let savedScope = UserDefaults.standard.string(forKey: "pv.workspaceScope") ?? WorkspaceScope.all.rawValue
        self.activeWorkspace = WorkspaceScope(rawValue: savedScope) ?? .all
        let savedURSSAF = UserDefaults.standard.double(forKey: "pv.urssafRate")
        self.urssafRatePercent = savedURSSAF > 0 ? savedURSSAF : MicroEnterpriseCalculator.defaultURSSAFRatePercent
        self.preferredColorSchemeRaw = UserDefaults.standard.string(forKey: "pv.colorScheme") ?? "dark"
        let store = UserDefaults.standard
        if !store.bool(forKey: "pv.theme.prismeMigrated.v1") {
            store.set(KardsSurfaceTheme.prisme.rawValue, forKey: "kards.surfaceTheme")
            store.set(true, forKey: "pv.theme.prismeMigrated.v1")
        }
        // One-time switch to the liquid-glass look; any other surface can still be picked afterwards.
        if !store.bool(forKey: "pv.theme.glassMigrated.v1") {
            store.set(KardsSurfaceTheme.aurore.rawValue, forKey: "kards.surfaceTheme")
            store.set(true, forKey: "pv.theme.glassMigrated.v1")
        }
        let savedTheme = store.string(forKey: "kards.surfaceTheme") ?? KardsSurfaceTheme.prisme.rawValue
        let resolvedTheme = (KardsSurfaceTheme(rawValue: savedTheme) ?? .aurore).offeredEquivalent
        KardsTokens.apply(resolvedTheme)
        self.surfaceTheme = resolvedTheme
        self.leftHandedMode = store.bool(forKey: "kards.leftHanded")
        self.pinnedPortalToolIds = store.stringArray(forKey: "kards.pinnedPortalTools")
            ?? KardsToolShortcuts.defaultFavorites
        self.recentToolIds = (store.string(forKey: "kards.portal.recentTools") ?? "")
            .split(separator: ",").map(String.init)
        self.collapsedHubSections = store.stringArray(forKey: "kards.hub.collapsedSections") ?? []
        self.pricingService = PricingService(
            tcgdex: tcgdexService,
            pokemonTCG: pokemonTCGService,
            currencyService: currencyService
        )
    }

    func handleDeepLink(_ url: URL) {
        if url.isFileURL || url.pathExtension.lowercased() == "pdf" {
            incomingThermalPDFURL = url
            return
        }
        guard url.scheme?.lowercased() == "pokevault" else { return }
        if url.host == "scanner" {
            selectedTab = .scanner
        } else if url.host == "photos" || url.host == "videos" {
            pendingShortcut = url.host
        } else if url.host == "colis" {
            selectedTab = .vinted
            pendingShortcut = "colis"
        } else if url.host == "vinted" || url.host == "bridge" {
            selectedTab = .vinted
            if let last = url.pathComponents.last, let uuid = UUID(uuidString: last) {
                deepLinkedItemId = uuid
            }
        } else if url.host == "sold", let uuidString = url.pathComponents.last, let uuid = UUID(uuidString: uuidString) {
            selectedTab = .stocks
            deepLinkedSoldItemId = uuid
        } else if url.host == "item", let uuidString = url.pathComponents.last, let uuid = UUID(uuidString: uuidString) {
            deepLinkedItemId = uuid
            selectedTab = .stocks
        }
    }
}
