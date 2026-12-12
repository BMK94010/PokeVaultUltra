import SwiftUI
import UIKit

enum PVTheme {
    // Semantic Colors (Dark default + Light adaptive)
    static let bgPrimary = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x0B0B0F) : UIColor(hex: 0xF5F5F7)
    })

    static let bgSurface = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x16161D) : UIColor(hex: 0xFFFFFF)
    })

    static let bgElevated = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x1F1F29) : UIColor(hex: 0xEFEFF4)
    })

    static let borderSubtle = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x2A2A36) : UIColor(hex: 0xE5E5EA)
    })

    static let textPrimary = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0xF5F5F7) : UIColor(hex: 0x111115)
    })

    static let textSecondary = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x8E8E98) : UIColor(hex: 0x6E6E73)
    })

    static let accentPrimary = Color(UIColor { tc in
        tc.userInterfaceStyle == .dark ? UIColor(hex: 0x3B82F6) : UIColor(hex: 0x2563EB)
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
        colors: [
            Color(UIColor { tc in tc.userInterfaceStyle == .dark ? UIColor(hex: 0x3B82F6) : UIColor(hex: 0x2563EB) }),
            Color(UIColor { tc in tc.userInterfaceStyle == .dark ? UIColor(hex: 0x8B5CF6) : UIColor(hex: 0x7C3AED) })
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    // Radii & Spacing
    static let cornerSmall: CGFloat = 8
    static let cornerMedium: CGFloat = 14
    static let cornerLarge: CGFloat = 20
    static let spacingXS: CGFloat = 6
    static let spacingSM: CGFloat = 10
    static let spacingMD: CGFloat = 16
    static let spacingLG: CGFloat = 24
    static let cardAspectRatio: CGFloat = 63.0 / 88.0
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

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(PVTheme.bgSurface)
            .clipShape(RoundedRectangle(cornerRadius: PVTheme.cornerMedium, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: PVTheme.cornerMedium, style: .continuous)
                    .stroke(PVTheme.borderSubtle, lineWidth: 1)
            )
    }
}

extension View {
    func pvCardSurface(padding: CGFloat = PVTheme.spacingMD) -> some View {
        modifier(PVCardSurfaceModifier(padding: padding))
    }
}
