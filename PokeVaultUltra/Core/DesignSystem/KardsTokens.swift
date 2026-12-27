import SwiftUI

/// Compatibility access to the active palette for code that is not a view (services, default arguments).
enum KardsTokens {
    private static let defaultsKey = "kards.surfaceTheme"

    /// Active surface and universe, cached so color lookups stay cheap. `AppContainer` keeps them in sync.
    private(set) static var theme: KardsSurfaceTheme =
        UserDefaults.standard.string(forKey: defaultsKey).flatMap(KardsSurfaceTheme.init(rawValue:))?.offeredEquivalent ?? .aurore
    private(set) static var workspace: WorkspaceScope =
        UserDefaults.standard.string(forKey: "pv.workspaceScope").flatMap(WorkspaceScope.init(rawValue:)) ?? .all

    static func apply(_ newTheme: KardsSurfaceTheme) { theme = newTheme }
    static func apply(workspace newWorkspace: WorkspaceScope) { workspace = newWorkspace }

    static var palette: KardsPalette { theme.palette }

    // Surfaces
    static var canvas: Color { palette.canvas }
    static var canvasRaised: Color { palette.canvasRaised }
    static var surface: Color { palette.surface }
    static var surfaceElevated: Color { palette.surfaceRaised }
    static var surfaceRaised: Color { palette.surfaceRaised }
    static var surfaceFloating: Color { palette.surfaceFloating }
    static var surfaceInteractive: Color { overlay(theme.isLight ? 0.08 : 0.10) }
    static var hairline: Color { palette.line }
    static var hairlineStrong: Color { palette.lineStrong }

    // Text
    static var text: Color { palette.text }
    static var textSecondary: Color { palette.textMuted }
    static var textTertiary: Color { palette.textFaint }

    // Signals
    static var gain: Color { palette.gain }
    static var loss: Color { palette.loss }
    static var warning: Color { palette.warn }
    static var info: Color { palette.info }

    /// Accent of a universe. Defaults to the active one.
    static func accent(_ scope: WorkspaceScope? = nil) -> Color { palette.accent(scope ?? workspace) }
    /// Text or icon placed on top of an accent fill.
    static var onAccent: Color { palette.onAccent(workspace) }
    static func onAccentColor(for scope: WorkspaceScope) -> Color { palette.onAccent(scope) }

    /// Brand colors of the selling and video spaces, identical on every theme.
    static var vinted: Color { Color(kardsHex: 0x09B1BA) }
    static var studio: Color { Color(kardsHex: 0xA78BFA) }

    /// Neutral tint that stays visible on every surface: white on dark surfaces, black on the light one.
    static func overlay(_ opacity: Double) -> Color {
        theme.isLight ? Color.black.opacity(opacity) : Color.white.opacity(opacity)
    }

    // Layout
    enum Space {
        static let xs: CGFloat = KardsMetrics.s1
        static let s: CGFloat = KardsMetrics.s2
        static let m: CGFloat = KardsMetrics.s3
        static let l: CGFloat = KardsMetrics.s4
        static let xl: CGFloat = KardsMetrics.s6
        static let xxl: CGFloat = KardsMetrics.s8
    }
    static let screenMargin: CGFloat = KardsMetrics.s5
    static let cardRadius: CGFloat = KardsMetrics.rL
    static let controlRadius: CGFloat = KardsMetrics.rS
    static let minTouch: CGFloat = KardsMetrics.touch
}

// MARK: - Shared components

/// Primary (filled), secondary (tinted) and destructive buttons with a 48 pt minimum height.
struct KardsButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, destructive }

    var kind: Kind = .primary
    var workspace: WorkspaceScope = .pro
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let accent = KardsTokens.accent(workspace)
        let foreground: Color
        let background: Color
        switch kind {
        case .primary: foreground = KardsTokens.onAccentColor(for: workspace); background = accent
        case .secondary: foreground = accent; background = accent.opacity(0.14)
        case .destructive: foreground = KardsTokens.loss; background = KardsTokens.loss.opacity(0.14)
        }
        return configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: KardsTokens.minTouch)
            .foregroundStyle(foreground)
            .background(background, in: RoundedRectangle(cornerRadius: KardsTokens.controlRadius, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

/// Live preview of the four surfaces. Tapping a tile previews it; nothing changes until "Appliquer".
struct KardsSurfacePicker: View {
    @Environment(AppContainer.self) private var container
    @State private var candidate: KardsSurfaceTheme?

    var body: some View {
        let selected = candidate ?? container.surfaceTheme
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                ForEach(KardsSurfaceTheme.offered) { theme in
                    Button {
                        candidate = theme
                        Haptics.selection()
                    } label: {
                        tile(theme, selected: theme == selected)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Surface \(theme.rawValue)")
                    .accessibilityAddTraits(theme == selected ? .isSelected : [])
                }
            }
            if let candidate, candidate != container.surfaceTheme {
                Button("Appliquer \(candidate.rawValue)") {
                    KardsMotion.animate(KardsMotion.spatial) { container.surfaceTheme = candidate }
                    self.candidate = nil
                }
                .buttonStyle(KardsButtonStyle(workspace: container.activeWorkspace))
            }
        }
    }

    private func tile(_ theme: KardsSurfaceTheme, selected: Bool) -> some View {
        let accent = theme.accent(for: container.activeWorkspace)
        return VStack(alignment: .leading, spacing: 6) {
            Text(theme.rawValue)
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.textPrimary)
            Text("1 248,00 €")
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(theme.textPrimary)
            HStack(spacing: 6) {
                Text("+4,2 %")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(accent)
                Spacer()
                Capsule().fill(accent).frame(width: 28, height: 10)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(4)
        .background(theme.canvas, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(selected ? accent : KardsTokens.hairline, lineWidth: selected ? 2 : 1)
        )
    }
}
