import SwiftUI
import UIKit

/// Text-style fonts for call sites that need a `Font` value. All follow the iPhone text size.
enum KardsFont {
    static let heroValue = Font.system(.largeTitle, design: .rounded).weight(.bold).monospacedDigit()
    static let sectionTitle = Font.title3.weight(.semibold).width(.expanded)
    static let cardTitle = Font.callout.weight(.semibold)
    static let body = Font.callout
    static let caption = Font.footnote.weight(.medium)
    static let micro = Font.caption.weight(.semibold)
}

// MARK: - Navigation bar

enum KardsAppearance {
    /// Wide, bold navigation titles on every screen; transparent bar until content scrolls under it.
    static func install() {
        let large = UIFont.systemFont(ofSize: 34, weight: .bold, width: .expanded)
        let inline = UIFont.systemFont(ofSize: 17, weight: .semibold, width: .expanded)
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: large, maximumPointSize: 44)]
        bar.titleTextAttributes = [.font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: inline, maximumPointSize: 24)]
    }
}

// MARK: - Amount privacy

struct CurrencyStyleModifier: ViewModifier {
    @Environment(PrivacyManager.self) private var privacyManager

    @ViewBuilder
    func body(content: Content) -> some View {
        let styled = content
            .monospacedDigit()
            .blur(radius: privacyManager.isBlurred ? 7 : 0)
            .kardsAnimation(KardsMotion.quick, value: privacyManager.isBlurred)
        // An empty label would hide the amount from VoiceOver, so only override it when masked.
        if privacyManager.isBlurred {
            styled.accessibilityLabel("Montant masqué")
        } else {
            styled
        }
    }
}

extension View {
    /// Monospaced digits, blurred when the user hides amounts.
    func currencyStyle() -> some View {
        modifier(CurrencyStyleModifier())
    }
}
