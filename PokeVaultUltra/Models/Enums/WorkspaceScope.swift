import SwiftUI

/// Separates Mattheo's Micro-Entreprise resale business (Pro) from his Personal Collection (Perso / PC).
enum WorkspaceScope: String, CaseIterable, Identifiable, Codable, Sendable {
    case all = "all"
    case pro = "pro"
    case perso = "perso"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .all: return "Tout"
        case .pro: return "Pro"
        case .perso: return "Perso"
        }
    }

    var fullLabel: String {
        switch self {
        case .all: return "Tout (Pro + Perso)"
        case .pro: return "Pro · Revente"
        case .perso: return "Perso · Collection"
        }
    }

    var icon: String {
        switch self {
        case .all: return "square.stack.3d.up.fill"
        case .pro: return "briefcase.fill"
        case .perso: return "heart.fill"
        }
    }

    var tint: Color {
        switch self {
        case .all: return KardsTokens.accent()
        case .pro: return KardsTokens.accent(.pro)
        case .perso: return KardsTokens.accent(.perso)
        }
    }

    func matches(isPersonal: Bool) -> Bool {
        switch self {
        case .all: return true
        case .pro: return !isPersonal
        case .perso: return isPersonal
        }
    }

    /// Item still in stock and belonging to this universe.
    func holds(_ item: StockItem) -> Bool {
        item.quantity > 0 && matches(isPersonal: item.isPersonal)
    }
}

/// Reusable compact segmented bar to switch between Pro, Perso, and All anywhere in the app.
/// Universe switch placed at the top of a root screen.
struct WorkspaceScopeBar: View {
    @Environment(\.kardsHostShowsWorkspace) private var hostShowsWorkspace

    var body: some View {
        if !hostShowsWorkspace {
            HStack {
                KardsWorkspaceSwitch()
                Spacer(minLength: 0)
            }
        }
    }
}

private struct KardsHostShowsWorkspaceKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True when the hosting screen already shows the Tout / Pro / Perso switch.
    var kardsHostShowsWorkspace: Bool {
        get { self[KardsHostShowsWorkspaceKey.self] }
        set { self[KardsHostShowsWorkspaceKey.self] = newValue }
    }
}
