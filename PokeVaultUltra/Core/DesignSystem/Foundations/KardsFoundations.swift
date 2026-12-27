import SwiftUI
import UIKit

extension Color {
    init(kardsHex hex: UInt32) {
        self.init(
            red: Double((hex & 0xFF0000) >> 16) / 255,
            green: Double((hex & 0x00FF00) >> 8) / 255,
            blue: Double(hex & 0x0000FF) / 255
        )
    }
}

/// Every color role of one surface. Views ask for a role, never for a raw color.
struct KardsPalette: Equatable {
    let canvas: Color
    let canvasRaised: Color
    let surface: Color
    let surfaceRaised: Color
    let surfaceFloating: Color
    let line: Color
    let lineStrong: Color
    let text: Color
    let textMuted: Color
    let textFaint: Color
    let gain: Color
    let loss: Color
    let warn: Color
    let info: Color
    let accentPro: Color
    let onAccentPro: Color
    let accentPerso: Color
    let onAccentPerso: Color
    let isLight: Bool
    /// Liquid-glass surface: cards are translucent and the background carries soft lights.
    var isGlass: Bool = false
    /// Blurred lights behind the glass, back to front.
    var lights: [Color] = []

    /// Accent of a universe. One value serves as text on a surface and as a fill: on dark surfaces it is a
    /// light tone, so what sits on top of it (`onAccent`) is dark.
    func accent(_ workspace: WorkspaceScope) -> Color { workspace == .perso ? accentPerso : accentPro }
    /// Text and icons placed on an accent fill.
    func onAccent(_ workspace: WorkspaceScope) -> Color { workspace == .perso ? onAccentPerso : onAccentPro }
}

extension KardsSurfaceTheme {
    /// Contrast of every text / background pair below was computed with the WCAG 2 formula:
    /// text and textMuted ≥ 4.5:1, textFaint ≥ 3:1, signals and inks ≥ 4.5:1, onAccent ≥ 4.5:1.
    var palette: KardsPalette {
        switch self {
        case .prisme:
            return KardsPalette(
                canvas: Color(kardsHex: 0x0C0B0A), canvasRaised: Color(kardsHex: 0x12110F),
                surface: Color(kardsHex: 0x181614), surfaceRaised: Color(kardsHex: 0x221F1C),
                surfaceFloating: Color(kardsHex: 0x2B2824),
                line: Color.white.opacity(0.08), lineStrong: Color.white.opacity(0.17),
                text: Color(kardsHex: 0xFAF7F0), textMuted: Color(kardsHex: 0xB4AC9E), textFaint: Color(kardsHex: 0x80786C),
                gain: Color(kardsHex: 0x5EE6A0), loss: Color(kardsHex: 0xFF6E61),
                warn: Color(kardsHex: 0xFFC34D), info: Color(kardsHex: 0x7CC6FF),
                accentPro: Color(kardsHex: 0xD6FF3F), onAccentPro: Color(kardsHex: 0x131509),
                accentPerso: Color(kardsHex: 0xFF9A6B), onAccentPerso: Color(kardsHex: 0x1C0E07),
                isLight: false
            )
        case .obsidianPro:
            return KardsPalette(
                canvas: Color(kardsHex: 0x050609), canvasRaised: Color(kardsHex: 0x0A0C12),
                surface: Color(kardsHex: 0x10131C), surfaceRaised: Color(kardsHex: 0x171C28),
                surfaceFloating: Color(kardsHex: 0x1C2130),
                line: Color.white.opacity(0.09), lineStrong: Color.white.opacity(0.18),
                text: Color(kardsHex: 0xF7F8FA), textMuted: Color(kardsHex: 0x9BA2B2), textFaint: Color(kardsHex: 0x676E7E),
                gain: Color(kardsHex: 0x2CE080), loss: Color(kardsHex: 0xFF5A65),
                warn: Color(kardsHex: 0xF5AD32), info: Color(kardsHex: 0x5BA8FF),
                accentPro: Color(kardsHex: 0x6B93FF), onAccentPro: Color(kardsHex: 0x06080D),
                accentPerso: Color(kardsHex: 0xE5C16E), onAccentPerso: Color(kardsHex: 0x12100B),
                isLight: false
            )
        case .titaneBrut:
            return KardsPalette(
                canvas: Color(kardsHex: 0x0F1012), canvasRaised: Color(kardsHex: 0x151719),
                surface: Color(kardsHex: 0x1B1D21), surfaceRaised: Color(kardsHex: 0x25282D),
                surfaceFloating: Color(kardsHex: 0x303439),
                line: Color.white.opacity(0.08), lineStrong: Color.white.opacity(0.18),
                text: Color(kardsHex: 0xF2F2F0), textMuted: Color(kardsHex: 0xA6A8AA), textFaint: Color(kardsHex: 0x7C7F82),
                gain: Color(kardsHex: 0x3BD98A), loss: Color(kardsHex: 0xFF6B6B),
                warn: Color(kardsHex: 0xF2B03D), info: Color(kardsHex: 0x7DB8F2),
                accentPro: Color(kardsHex: 0xE8E4DA), onAccentPro: Color(kardsHex: 0x0F1012),
                accentPerso: Color(kardsHex: 0xD8B46A), onAccentPerso: Color(kardsHex: 0x0F1012),
                isLight: false
            )
        case .papierMineral:
            return KardsPalette(
                canvas: Color(kardsHex: 0xF4F2EE), canvasRaised: Color(kardsHex: 0xECE9E3),
                surface: .white, surfaceRaised: Color(kardsHex: 0xF8F6F2), surfaceFloating: .white,
                line: Color.black.opacity(0.08), lineStrong: Color.black.opacity(0.16),
                text: Color(kardsHex: 0x14161A), textMuted: Color(kardsHex: 0x5A5E66), textFaint: Color(kardsHex: 0x7E828A),
                gain: Color(kardsHex: 0x0B7A3C), loss: Color(kardsHex: 0xC92A2A),
                warn: Color(kardsHex: 0x9C5200), info: Color(kardsHex: 0x1B63BE),
                accentPro: Color(kardsHex: 0x1B56CC), onAccentPro: .white,
                accentPerso: Color(kardsHex: 0x7D5512), onAccentPerso: .white,
                isLight: true
            )
        case .holoMidnight:
            return KardsPalette(
                canvas: Color(kardsHex: 0x07061A), canvasRaised: Color(kardsHex: 0x0D0B26),
                surface: Color(kardsHex: 0x141033), surfaceRaised: Color(kardsHex: 0x1D1848),
                surfaceFloating: Color(kardsHex: 0x28215E),
                line: Color.white.opacity(0.10), lineStrong: Color.white.opacity(0.20),
                text: Color(kardsHex: 0xF4F2FF), textMuted: Color(kardsHex: 0xABA6D0), textFaint: Color(kardsHex: 0x7B76A6),
                gain: Color(kardsHex: 0x3BE38F), loss: Color(kardsHex: 0xFF6584),
                warn: Color(kardsHex: 0xFFB84D), info: Color(kardsHex: 0x7FA8FF),
                accentPro: Color(kardsHex: 0xA79CFF), onAccentPro: Color(kardsHex: 0x0D0B26),
                accentPerso: Color(kardsHex: 0xF0C36B), onAccentPerso: Color(kardsHex: 0x14161A),
                isLight: false
            )
        case .aurore, .givre, .onyx:
            return glassPalette
        }
    }

    /// Short name shown in the surface picker.
    var label: String {
        switch self {
        case .prisme: return "Prisme"
        case .obsidianPro: return "Obsidian"
        case .titaneBrut: return "Titane"
        case .papierMineral: return "Papier"
        case .holoMidnight: return "Minuit"
        case .aurore: return "Aurore"
        case .givre: return "Givre"
        case .onyx: return "Onyx"
        }
    }
}

struct KardsPaletteKey: EnvironmentKey {
    /// Resolves to the active surface even where the palette was not injected explicitly.
    static var defaultValue: KardsPalette { KardsTokens.palette }
}

extension EnvironmentValues {
    /// Palette of the active surface.
    var kards: KardsPalette {
        get { self[KardsPaletteKey.self] }
        set { self[KardsPaletteKey.self] = newValue }
    }
}

// MARK: - Metrics

/// Spacing, radii and sizes. No screen uses a value outside this table.
enum KardsMetrics {
    static let s1: CGFloat = 4
    static let s2: CGFloat = 8
    static let s3: CGFloat = 12
    static let s4: CGFloat = 16
    static let s5: CGFloat = 20
    static let s6: CGFloat = 24
    static let s8: CGFloat = 32
    static let s10: CGFloat = 40
    static let s12: CGFloat = 48

    static let rXS: CGFloat = 8
    static let rS: CGFloat = 12
    static let rM: CGFloat = 16
    static let rL: CGFloat = 28
    static let rXL: CGFloat = 36

    /// Minimum touch target.
    static let touch: CGFloat = 48
    /// Smallest hit area allowed for a control drawn smaller than `touch` (Apple HIG).
    static let minTapTarget: CGFloat = 44
    static let buttonPrimary: CGFloat = 56
    static let buttonCompact: CGFloat = 36
    static let rowHeight: CGFloat = 64
    /// Breathing room under the last element; ensures nothing clips behind the floating dock.
    static let dockClearance: CGFloat = 96
    /// A Pokémon card is 63 × 88 mm.
    static let cardRatio: CGFloat = 63.0 / 88.0
    /// Corner radius of a card picture, proportional like the real card.
    static func cardCorner(width: CGFloat) -> CGFloat { max(4, width * 0.06) }
}

// MARK: - Type

/// The type scale. Every style follows the iPhone text size.
enum KardsTextStyle {
    case hero, display, title1, title2, title3, body, bodyStrong, callout, caption, micro
    case amountL, amountM, amountS, mono, serifTitle
    // Names used by the first KARDS screens.
    case title, section, figure, figureLarge

    fileprivate struct Spec {
        let size: CGFloat
        let weight: Font.Weight
        var design: Font.Design = .default
        var expanded = false
        var digits = false
        var tracking: CGFloat = 0
        var relativeTo: Font.TextStyle = .body
    }

    fileprivate var spec: Spec {
        switch self {
        case .hero: return Spec(size: 54, weight: .heavy, expanded: true, digits: true, tracking: -1.4, relativeTo: .largeTitle)
        case .display: return Spec(size: 32, weight: .heavy, expanded: true, tracking: -0.8, relativeTo: .largeTitle)
        case .title1: return Spec(size: 22, weight: .bold, expanded: true, tracking: -0.4, relativeTo: .title2)
        case .title2, .title: return Spec(size: 21, weight: .semibold, relativeTo: .title2)
        case .title3: return Spec(size: 18, weight: .semibold, relativeTo: .title3)
        case .body: return Spec(size: 17, weight: .regular)
        case .bodyStrong: return Spec(size: 17, weight: .semibold)
        case .callout: return Spec(size: 15, weight: .regular, relativeTo: .callout)
        case .caption: return Spec(size: 13, weight: .regular, relativeTo: .footnote)
        case .micro, .section: return Spec(size: 11, weight: .semibold, tracking: 0.6, relativeTo: .caption2)
        case .amountL, .figureLarge: return Spec(size: 34, weight: .heavy, expanded: true, digits: true, relativeTo: .title)
        case .amountM: return Spec(size: 22, weight: .bold, expanded: true, digits: true, relativeTo: .title3)
        case .amountS, .figure: return Spec(size: 15, weight: .semibold, digits: true, relativeTo: .callout)
        case .mono: return Spec(size: 13, weight: .medium, design: .monospaced, relativeTo: .footnote)
        case .serifTitle: return Spec(size: 24, weight: .bold, expanded: true, tracking: -0.4, relativeTo: .title2)
        }
    }

    var isUppercase: Bool { self == .micro || self == .section }
}

struct KardsTextModifier: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let spec: KardsTextStyle.Spec
    private let uppercase: Bool

    init(style: KardsTextStyle) {
        let spec = style.spec
        self.spec = spec
        self.uppercase = style.isUppercase
        _size = ScaledMetric(wrappedValue: spec.size, relativeTo: spec.relativeTo)
    }

    func body(content: Content) -> some View {
        var font = Font.system(size: size, weight: spec.weight, design: spec.design)
        if spec.expanded { font = font.width(.expanded) }
        if spec.digits { font = font.monospacedDigit() }
        return content
            .font(font)
            .tracking(spec.tracking)
            .textCase(uppercase ? .uppercase : nil)
    }
}

/// Fixed-size system font that still follows the iPhone text size. For camera and video overlays only.
struct KardsScaledFont: ViewModifier {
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
    func kardsText(_ style: KardsTextStyle) -> some View { modifier(KardsTextModifier(style: style)) }

    func kardsFont(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> some View {
        modifier(KardsScaledFont(size: size, weight: weight, design: design))
    }
}

// MARK: - Motion

/// Named durations and springs. Every animation goes through here so "Reduce Motion" is always honored.
enum KardsMotion {
    static let instant = Animation.easeOut(duration: 0.12)
    static let quick = Animation.easeInOut(duration: 0.22)
    static let standard = Animation.spring(response: 0.38, dampingFraction: 0.86)
    static let expressive = Animation.spring(response: 0.55, dampingFraction: 0.78)
    static let slow = Animation.easeInOut(duration: 0.8)

    // Names used by the first KARDS screens.
    static let snappy = Animation.spring(response: 0.26, dampingFraction: 0.82)
    static let spatial = standard
    static let silky = Animation.spring(response: 0.58, dampingFraction: 0.90)

    static var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }

    /// With "Reduce Motion", any animation becomes a short cross-fade.
    static func resolved(_ animation: Animation?) -> Animation? {
        guard let animation else { return nil }
        return reduceMotion ? .easeInOut(duration: 0.15) : animation
    }

    /// Drop-in replacement for `withAnimation`.
    @discardableResult
    static func animate<Result>(_ animation: Animation? = standard, _ body: () throws -> Result) rethrows -> Result {
        try withAnimation(resolved(animation), body)
    }
}

extension View {
    /// Drop-in replacement for `.animation(_:value:)`.
    func kardsAnimation<V: Equatable>(_ animation: Animation?, value: V) -> some View {
        self.animation(KardsMotion.resolved(animation), value: value)
    }
}

extension AnyTransition {
    /// Drop-in replacement for `AnyTransition.animation(_:)`.
    func kardsAnimation(_ animation: Animation?) -> AnyTransition {
        self.animation(KardsMotion.resolved(animation))
    }
}

extension Binding {
    /// Drop-in replacement for `Binding.animation(_:)`.
    func kardsAnimation(_ animation: Animation? = .default) -> Binding<Value> {
        self.animation(KardsMotion.resolved(animation))
    }
}

// MARK: - Ambient color

/// Background tint taken from a picture (card artwork, product photo).
enum KardsAmbient {
    private static let cache = NSCache<NSString, UIColor>()
    private static let none = UIColor.clear

    /// Average of the saturated pixels. Nil when the picture is too grey to give a reliable tint.
    static func tint(from image: UIImage) -> Color? {
        guard let source = image.cgImage else { return nil }
        let side = 24
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let context = CGContext(
            data: &pixels, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))

        var red = 0.0, green = 0.0, blue = 0.0, weightSum = 0.0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[index]) / 255, g = Double(pixels[index + 1]) / 255, b = Double(pixels[index + 2]) / 255
            let high = max(r, g, b), low = min(r, g, b)
            let saturation = high == 0 ? 0 : (high - low) / high
            guard saturation > 0.25, high > 0.2 else { continue }
            red += r * saturation
            green += g * saturation
            blue += b * saturation
            weightSum += saturation
        }
        // Fewer than ~8 % of saturated pixels: the picture is essentially grey.
        guard weightSum > Double(side * side) * 0.08 * 0.4 else { return nil }
        return Color(red: red / weightSum, green: green / weightSum, blue: blue / weightSum)
    }

    /// Cached tint for a stored or remote picture. Never invents a color: nil when there is no picture.
    static func tint(urlString: String?, localFilename: String?) async -> Color? {
        let key = "\(urlString ?? "")|\(localFilename ?? "")" as NSString
        if let cached = cache.object(forKey: key) {
            return cached === none ? nil : Color(uiColor: cached)
        }
        // A 24 px average only needs the smallest variant.
        let sample = CGFloat(ImageCacheManager.thumbnailBuckets[0])
        var image = ImageCacheManager.shared.cachedImageSync(urlString: urlString, localFilename: localFilename, maxPixelSize: sample)
        if image == nil, let localFilename, !localFilename.isEmpty {
            image = await ImageCacheManager.shared.loadLocalImage(filename: localFilename, maxPixelSize: sample)
        }
        if image == nil, let urlString, !urlString.isEmpty {
            image = await ImageCacheManager.shared.image(for: urlString, maxPixelSize: sample)
        }
        guard let image else { return nil }
        let color = await Task.detached(priority: .utility) { tint(from: image) }.value
        cache.setObject(color.map { UIColor($0) } ?? none, forKey: key)
        return color
    }
}

/// Vertical wash of the ambient tint over the canvas.
struct KardsAmbientBackground: View {
    let tint: Color?
    @Environment(\.kards) private var k

    var body: some View {
        ZStack {
            k.canvas
            if k.isGlass { KardsGlassLights() }
            if KardsTokens.theme == .prisme {
                GeometryReader { geo in
                    ZStack {
                        Circle()
                            .fill(KardsTokens.accent().opacity(k.isLight ? 0.10 : 0.12))
                            .frame(width: geo.size.width * 1.1)
                            .blur(radius: 90)
                            .offset(x: geo.size.width * 0.45, y: -geo.size.width * 0.55)
                        Circle()
                            .fill(k.info.opacity(0.08))
                            .frame(width: geo.size.width * 0.9)
                            .blur(radius: 100)
                            .offset(x: -geo.size.width * 0.5, y: -geo.size.width * 0.35)
                    }
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            if let tint {
                LinearGradient(
                    stops: [
                        .init(color: tint.opacity(k.isLight ? 0.14 : 0.26), location: 0),
                        .init(color: tint.opacity(0), location: 0.5)
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .kardsAnimation(KardsMotion.slow, value: tint)
    }
}

// MARK: - Legacy font names
