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

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "QG"
        case .stocks: return "Stocks"
        case .scanner: return "Scanner"
        case .social: return "Réseaux"
        case .sales: return "Ventes"
        case .more: return "Plus"
        case .vinted: return "Vinted"
        }
    }

    var icon: String {
        switch self {
        case .dashboard: return "chart.xyaxis.line"
        case .stocks: return "square.grid.2x2.fill"
        case .scanner: return "camera.viewfinder"
        case .social: return "sparkles.tv.fill"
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
    var showUniversalPortal: Bool = false
    var deepLinkedItemId: UUID?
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

    var preferredColorSchemeRaw: String {
        didSet { UserDefaults.standard.set(preferredColorSchemeRaw, forKey: "pv.colorScheme") }
    }

    init() {
        let savedScope = UserDefaults.standard.string(forKey: "pv.workspaceScope") ?? WorkspaceScope.all.rawValue
        self.activeWorkspace = WorkspaceScope(rawValue: savedScope) ?? .all
        let savedURSSAF = UserDefaults.standard.double(forKey: "pv.urssafRate")
        self.urssafRatePercent = savedURSSAF > 0 ? savedURSSAF : MicroEnterpriseCalculator.defaultURSSAFRatePercent
        self.preferredColorSchemeRaw = UserDefaults.standard.string(forKey: "pv.colorScheme") ?? "dark"
        let savedTheme = UserDefaults.standard.string(forKey: "kards.surfaceTheme") ?? KardsSurfaceTheme.obsidianPro.rawValue
        self.surfaceTheme = KardsSurfaceTheme(rawValue: savedTheme) ?? .obsidianPro
        self.leftHandedMode = UserDefaults.standard.bool(forKey: "kards.leftHanded")
        self.pinnedPortalToolIds = UserDefaults.standard.stringArray(forKey: "kards.pinnedPortalTools")
            ?? ["devin_ai", "binder_3d", "swipe_tinder", "video_editor"]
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
        } else if url.host == "bridge",
                  let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  let token = comps.queryItems?.first(where: { $0.name == "token" })?.value,
                  !token.isEmpty {
            let panelURL = comps.queryItems?.first(where: { $0.name == "url" })?.value ?? PokePokaCloudSyncClient.defaultBaseURL
            let email = comps.queryItems?.first(where: { $0.name == "email" })?.value
            Task { @MainActor in
                do {
                    try await PokePokaCloudSyncClient.shared.savePairing(baseURL: panelURL, token: token, email: email)
                    self.showKardsToast("Panel pokepoka.com appairé (mattheocaulier@gmail.com)")
                } catch {
                    self.showKardsToast(error.localizedDescription)
                }
            }
            selectedTab = .more
        } else if url.host == "vinted" || url.host == "bridge" {
            selectedTab = .vinted
            if let last = url.pathComponents.last, let uuid = UUID(uuidString: last) {
                deepLinkedItemId = uuid
            }
        } else if url.host == "item", let uuidString = url.pathComponents.last, let uuid = UUID(uuidString: uuidString) {
            deepLinkedItemId = uuid
            selectedTab = .stocks
        }
    }
}
