import SwiftUI
import UIKit

enum PVTheme {
    // Semantic Colors (Dark default + Light adaptive)
    static let bgPrimary = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x09090D) : UIColor(hex: 0xF4F5F8)
    })

    static let bgSurface = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x14141C) : UIColor(hex: 0xFFFFFF)
    })

    static let bgElevated = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x1D1D28) : UIColor(hex: 0xEEEEF4)
    })

    static let borderSubtle = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x292938) : UIColor(hex: 0xE4E4EC)
    })

    static let borderHighlight = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark
            ? UIColor(white: 1.0, alpha: 0.11)
            : UIColor(white: 0.0, alpha: 0.06)
    })

    static let textPrimary = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0xF6F6FA) : UIColor(hex: 0x101016)
    })

    static let textSecondary = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x8F90A0) : UIColor(hex: 0x6B6C78)
    })

    static let accentPrimary = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x3B82F6) : UIColor(hex: 0x2563EB)
    })

    static let accentViolet = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x8B5CF6) : UIColor(hex: 0x7C3AED)
    })

    static let positive = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x22C55E) : UIColor(hex: 0x16A34A)
    })

    static let negative = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0xEF4444) : UIColor(hex: 0xDC2626)
    })

    static let warning = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0xF59E0B) : UIColor(hex: 0xD97706)
    })

    static let holoGradient = LinearGradient(
        colors: [accentPrimary, accentViolet],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let heroGlowGradient = LinearGradient(
        colors: [
            accentPrimary.opacity(0.18),
            accentViolet.opacity(0.10),
            Color.clear
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    // Radii & Spacing
    static let cornerSmall: CGFloat = 10
    static let cornerMedium: CGFloat = 16
    static let cornerLarge: CGFloat = 22
    static let spacingXS: CGFloat = 6
    static let spacingSM: CGFloat = 10
    static let spacingMD: CGFloat = 16
    static let spacingLG: CGFloat = 24
    static let cardAspectRatio: CGFloat = 63.0 / 88.0

    // Motion
    static let snappySpring: Animation = .snappy(duration: 0.24, extraBounce: 0.04)
}

private extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1.0) {
        let r = CGFloat((hex & 0xFF0000) >> 16) / 255.0
        let g = CGFloat((hex & 0x00FF00) >> 8) / 255.0
        let b = CGFloat(hex & 0x0000FF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }
}

struct PVCardSurfaceModifier: ViewModifier {
    var padding: CGFloat = PVTheme.spacingMD
    var cornerRadius: CGFloat = PVTheme.cornerMedium

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(PVTheme.bgSurface)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [PVTheme.borderHighlight, PVTheme.borderSubtle],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: .black.opacity(0.08), radius: 10, x: 0, y: 4)
    }
}

struct PVHeroSurfaceModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(18)
            .background(
                ZStack {
                    PVTheme.bgSurface
                    PVTheme.heroGlowGradient
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: PVTheme.cornerLarge, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: PVTheme.cornerLarge, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                PVTheme.accentPrimary.opacity(0.35),
                                PVTheme.accentViolet.opacity(0.20),
                                PVTheme.borderSubtle
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: PVTheme.accentPrimary.opacity(0.10), radius: 18, x: 0, y: 8)
    }
}

struct PVScaleButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .opacity(configuration.isPressed ? 0.92 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

struct PVShimmerView: View {
    @State private var phase: CGFloat = -1.0

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            PVTheme.bgElevated
                .overlay(
                    LinearGradient(
                        colors: [.clear, .white.opacity(0.08), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: width * 0.7)
                    .offset(x: phase * width * 1.4)
                )
                .clipped()
                .onAppear {
                    withAnimation(.linear(duration: 1.25).repeatForever(autoreverses: false)) {
                        phase = 1.0
                    }
                }
        }
    }
}

extension View {
    func pvCardSurface(padding: CGFloat = PVTheme.spacingMD, cornerRadius: CGFloat = PVTheme.cornerMedium) -> some View {
        modifier(PVCardSurfaceModifier(padding: padding, cornerRadius: cornerRadius))
    }

    func pvHeroSurface() -> some View {
        modifier(PVHeroSurfaceModifier())
    }
}
