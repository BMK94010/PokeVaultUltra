import SwiftUI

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
    static let rL: CGFloat = 24
    static let rXL: CGFloat = 32

    static let touch: CGFloat = 48
    static let buttonPrimary: CGFloat = 56
    static let buttonCompact: CGFloat = 36
    static let rowHeight: CGFloat = 64
    static let dockClearance: CGFloat = 96
    static let cardRatio: CGFloat = 63.0 / 88.0
    static func cardCorner(width: CGFloat) -> CGFloat { max(4, width * 0.06) }
}

/// The type scale. Every style follows Dynamic Type.
enum KardsTextStyle {
    case hero, display, title1, title2, title3, body, bodyStrong, callout, caption, micro
    case amountL, amountM, amountS, mono, serifTitle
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
        case .hero: return Spec(size: 52, weight: .bold, design: .rounded, digits: true, tracking: -1.0, relativeTo: .largeTitle)
        case .display: return Spec(size: 32, weight: .bold, design: .rounded, tracking: -0.6, relativeTo: .largeTitle)
        case .title1: return Spec(size: 22, weight: .bold, tracking: -0.3, relativeTo: .title2)
        case .title2, .title: return Spec(size: 21, weight: .semibold, relativeTo: .title2)
        case .title3: return Spec(size: 18, weight: .semibold, relativeTo: .title3)
        case .body: return Spec(size: 17, weight: .regular)
        case .bodyStrong: return Spec(size: 17, weight: .semibold)
        case .callout: return Spec(size: 15, weight: .regular, relativeTo: .callout)
        case .caption: return Spec(size: 13, weight: .regular, relativeTo: .footnote)
        case .micro, .section: return Spec(size: 11, weight: .semibold, tracking: 0.6, relativeTo: .caption2)
        case .amountL, .figureLarge: return Spec(size: 34, weight: .bold, design: .rounded, digits: true, relativeTo: .title)
        case .amountM: return Spec(size: 22, weight: .semibold, design: .rounded, digits: true, relativeTo: .title3)
        case .amountS, .figure: return Spec(size: 15, weight: .semibold, design: .rounded, digits: true, relativeTo: .callout)
        case .mono: return Spec(size: 13, weight: .medium, design: .monospaced, relativeTo: .footnote)
        case .serifTitle: return Spec(size: 24, weight: .semibold, design: .serif, relativeTo: .title2)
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
