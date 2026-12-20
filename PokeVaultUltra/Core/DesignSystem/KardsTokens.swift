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
