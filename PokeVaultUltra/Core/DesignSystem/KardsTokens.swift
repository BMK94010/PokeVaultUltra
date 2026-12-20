import SwiftUI

/// Single source of truth for colors, spacing and type. Every legacy palette (`PVTheme`, `PVObsidian`,
/// `PVLiquidTokens`) resolves through these tokens, so all screens follow the active KARDS surface.
enum KardsTokens {
    private static let defaultsKey = "kards.surfaceTheme"

    /// Active surface, cached so color lookups stay cheap. `AppContainer` calls `apply` when the user switches.
    private(set) static var theme: KardsSurfaceTheme =
        UserDefaults.standard.string(forKey: defaultsKey).flatMap(KardsSurfaceTheme.init(rawValue:)) ?? .obsidianPro

    static func apply(_ newTheme: KardsSurfaceTheme) {
        theme = newTheme
    }

    // Surfaces
    static var canvas: Color { theme.canvas }
    static var surface: Color { theme.surface }
    static var surfaceElevated: Color { theme.surfaceElevated }
    static var surfaceInteractive: Color { overlay(theme.isLight ? 0.08 : 0.10) }
    static var hairline: Color { theme.hairline }
    static var hairlineStrong: Color { overlay(0.16) }

    // Text
    static var text: Color { theme.textPrimary }
    static var textSecondary: Color { theme.textSecondary }
    static var textTertiary: Color { overlay(theme.isLight ? 0.45 : 0.40) }

    // Signals (darker on the light surface to keep a 4.5:1 contrast on white)
    static var gain: Color { theme.isLight ? Color(red: 0.08, green: 0.50, blue: 0.24) : Color(red: 0.13, green: 0.83, blue: 0.48) }
    static var loss: Color { theme.isLight ? Color(red: 0.80, green: 0.13, blue: 0.13) : Color(red: 0.98, green: 0.35, blue: 0.45) }
    static var warning: Color { theme.isLight ? Color(red: 0.71, green: 0.33, blue: 0.02) : Color(red: 0.96, green: 0.62, blue: 0.04) }

    static func accent(_ workspace: WorkspaceScope = .pro) -> Color { theme.accent(for: workspace) }
    /// Text or icon placed on top of an accent fill.
    static var onAccent: Color { theme == .titaneBrut ? Color.black : Color.white }

    /// Neutral tint that stays visible on every surface: white on dark surfaces, black on the light one.
    static func overlay(_ opacity: Double) -> Color {
        theme.isLight ? Color.black.opacity(opacity) : Color.white.opacity(opacity)
    }

    // Layout
    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }
    static let screenMargin: CGFloat = 16
    static let cardRadius: CGFloat = 20
    static let controlRadius: CGFloat = 12
    static let minTouch: CGFloat = 48
}

/// Fixed-size system font that still follows Dynamic Type.
private struct KardsScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design

    init(size: CGFloat, weight: Font.Weight, design: Font.Design) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
        self.weight = weight
        self.design = design
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight, design: design))
    }
}

extension View {
    func kardsFont(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(KardsScaledFont(size: size, weight: weight, design: design))
    }
}

// MARK: - Shared components

/// The 7 text styles of the app. All follow Dynamic Type.
enum KardsTextStyle {
    case display, title, section, body, caption, figure, figureLarge

    var font: Font {
        switch self {
        case .display: return .largeTitle.weight(.bold)
        case .title: return .title3.weight(.bold)
        case .section: return .footnote.weight(.semibold)
        case .body: return .body
        case .caption: return .caption
        case .figure: return .body.weight(.semibold).monospacedDigit()
        case .figureLarge: return .system(.largeTitle, design: .rounded).weight(.bold).monospacedDigit()
        }
    }
}

extension View {
    func kardsText(_ style: KardsTextStyle) -> some View { font(style.font) }
}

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
        case .primary: foreground = KardsTokens.onAccent; background = accent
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
                ForEach(KardsSurfaceTheme.allCases) { theme in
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
                    withAnimation(KardsMotion.spatial) { container.surfaceTheme = candidate }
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
