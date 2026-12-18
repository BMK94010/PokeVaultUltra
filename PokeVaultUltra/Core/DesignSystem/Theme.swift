import SwiftUI
import UIKit

enum PVTheme {
    // v7.0 Quiet Luxury OLED FinTech & Creator Studio Palette
    static let bgPrimary = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x05070B) : UIColor(hex: 0xF4F6FA)
    })

    static let bgSurface = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x0E121B) : UIColor(hex: 0xFFFFFF)
    })

    static let bgElevated = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x161C29) : UIColor(hex: 0xEBF0F7)
    })

    static let bgInteractive = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x1E2638) : UIColor(hex: 0xE0E7F3)
    })

    static let borderSubtle = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark
            ? UIColor(white: 1.0, alpha: 0.075)
            : UIColor(hex: 0xDDE3EE)
    })

    static let borderHighlight = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark
            ? UIColor(white: 1.0, alpha: 0.16)
            : UIColor(white: 0.0, alpha: 0.07)
    })

    static let textPrimary = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0xF7F9FC) : UIColor(hex: 0x0B0E14)
    })

    static let textSecondary = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x8F99AD) : UIColor(hex: 0x5B6476)
    })

    static let textTertiary = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x616B80) : UIColor(hex: 0x8892A4)
    })

    // Signature Accents
    static let accentPrimary = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x4F8CFF) : UIColor(hex: 0x2563EB)
    })

    static let accentViolet = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x9B87FF) : UIColor(hex: 0x6D28D9)
    })

    static let accentCrimson = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0xF43F5E) : UIColor(hex: 0xE11D48)
    })

    static let accentGold = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0xF5B73B) : UIColor(hex: 0xD97706)
    })

    static let positive = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x22D37A) : UIColor(hex: 0x15803D)
    })

    static let negative = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0xFB5A73) : UIColor(hex: 0xDC2626)
    })

    static let warning = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0xF59E0B) : UIColor(hex: 0xD97706)
    })

    static let holoGradient = LinearGradient(
        colors: [accentPrimary, accentViolet],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let crimsonGoldGradient = LinearGradient(
        colors: [Color(red: 0.86, green: 0.14, blue: 0.24), Color(red: 0.96, green: 0.62, blue: 0.12)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let heroGlowGradient = LinearGradient(
        colors: [
            accentPrimary.opacity(0.14),
            accentViolet.opacity(0.08),
            Color.clear
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    // Radii & Spacing
    static let cornerSmall: CGFloat = 12
    static let cornerMedium: CGFloat = 18
    static let cornerLarge: CGFloat = 24
    static let spacingXS: CGFloat = 6
    static let spacingSM: CGFloat = 10
    static let spacingMD: CGFloat = 16
    static let spacingLG: CGFloat = 24
    static let cardAspectRatio: CGFloat = 63.0 / 88.0

    // Motion (120 Hz calibrated)
    static let snappySpring: Animation = .spring(response: 0.30, dampingFraction: 0.82)
    static let bouncySpring: Animation = .spring(response: 0.38, dampingFraction: 0.68)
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
            .background(
                ZStack {
                    PVTheme.bgSurface
                    LinearGradient(
                        colors: [Color.white.opacity(0.03), Color.clear],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [PVTheme.borderHighlight, PVTheme.borderSubtle],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: .black.opacity(0.22), radius: 14, x: 0, y: 6)
    }
}

struct PVHeroSurfaceModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(20)
            .background(
                ZStack {
                    PVTheme.bgSurface
                    PVTheme.heroGlowGradient
                    RadialGradient(
                        colors: [PVTheme.accentPrimary.opacity(0.14), Color.clear],
                        center: .topTrailing,
                        startRadius: 10,
                        endRadius: 240
                    )
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: PVTheme.cornerLarge, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: PVTheme.cornerLarge, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(0.20),
                                PVTheme.accentPrimary.opacity(0.32),
                                PVTheme.borderSubtle
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: PVTheme.accentPrimary.opacity(0.14), radius: 22, x: 0, y: 10)
    }
}

struct PVScaleButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .opacity(configuration.isPressed ? 0.90 : 1.0)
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
