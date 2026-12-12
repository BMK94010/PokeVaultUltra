import SwiftUI

enum PVTypography {
    static let heroValue = Font.system(size: 32, weight: .bold, design: .rounded)
    static let sectionTitle = Font.system(size: 18, weight: .semibold, design: .default)
    static let cardTitle = Font.system(size: 14, weight: .semibold, design: .default)
    static let body = Font.system(size: 14, weight: .regular, design: .default)
    static let caption = Font.system(size: 12, weight: .medium, design: .default)
    static let micro = Font.system(size: 10, weight: .semibold, design: .default)
}

struct CurrencyStyleModifier: ViewModifier {
    @Environment(PrivacyManager.self) private var privacyManager

    func body(content: Content) -> some View {
        content
            .monospacedDigit()
            .blur(radius: privacyManager.isBlurred ? 7 : 0)
            .animation(.easeInOut(duration: 0.2), value: privacyManager.isBlurred)
            .accessibilityLabel(privacyManager.isBlurred ? "Montant masqué" : "")
    }
}

extension View {
    func currencyStyle() -> some View {
        modifier(CurrencyStyleModifier())
    }
}
