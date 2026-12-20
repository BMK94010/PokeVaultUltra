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
        case .all: return PVTheme.accentPrimary
        case .pro: return Color.orange
        case .perso: return Color.cyan
        }
    }

    func matches(isPersonal: Bool) -> Bool {
        switch self {
        case .all: return true
        case .pro: return !isPersonal
        case .perso: return isPersonal
        }
    }
}

/// Reusable compact segmented bar to switch between Pro, Perso, and All anywhere in the app.
struct WorkspaceScopeBar: View {
    @Environment(AppContainer.self) private var container

    var body: some View {
        HStack(spacing: 6) {
            ForEach(WorkspaceScope.allCases) { scope in
                let selected = container.activeWorkspace == scope
                Button {
                    withAnimation(PVTheme.snappySpring) {
                        container.activeWorkspace = scope
                    }
                    Haptics.selection()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: scope.icon)
                            .kardsFont(11, weight: .semibold)
                        Text(scope.shortLabel)
                            .font(.caption.weight(.bold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .foregroundStyle(selected ? KardsTokens.onAccent : PVTheme.textSecondary)
                    .background(selected ? scope.tint : PVTheme.bgSurface)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule().strokeBorder(PVTheme.borderSubtle, lineWidth: selected ? 0 : 1)
                    )
                }
                .buttonStyle(PVScaleButtonStyle(scale: 0.97))
            }
        }
    }
}
