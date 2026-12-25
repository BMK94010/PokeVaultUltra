import Foundation

/// Tax module switches, separate for Pro and Perso. Read by the fiscal engine and the Ordres screen.
enum KardsFiscalSettings {
    static let proEnabledKey = "pv.fiscal.proEnabled.v1"
    static let persoEnabledKey = "pv.fiscal.persoEnabled.v1"
    static let proRateKey = "pv.fiscal.contributionRate.v1"
    static let persoRateKey = "pv.fiscal.persoRate.v1"
    /// Taxe forfaitaire sur les objets de collection vendus plus de 5 000 € (particuliers).
    static let defaultPersoRatePercent = 6.5

    static func isEnabled(_ workspace: WorkspaceScope, defaults: UserDefaults = .standard) -> Bool {
        switch workspace {
        case .pro: return proEnabled(defaults)
        case .perso: return persoEnabled(defaults)
        case .all: return proEnabled(defaults) || persoEnabled(defaults)
        }
    }

    static func proEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: proEnabledKey) as? Bool ?? true
    }

    static func persoEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: persoEnabledKey) as? Bool ?? false
    }

    static func persoRate(_ defaults: UserDefaults = .standard) -> Double {
        defaults.object(forKey: persoRateKey) as? Double ?? defaultPersoRatePercent
    }

    /// Contribution rate applied to one sale, 0 when the module is off for its universe.
    static func rate(isPersonal: Bool, proRate: Double, defaults: UserDefaults = .standard) -> Double {
        if isPersonal { return persoEnabled(defaults) ? max(0, persoRate(defaults)) : 0 }
        return proEnabled(defaults) ? max(0, proRate) : 0
    }
}
