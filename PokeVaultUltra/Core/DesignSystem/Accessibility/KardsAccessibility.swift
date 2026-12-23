import SwiftUI

/// Accessibility helpers shared by every KARDS screen.
extension View {
    /// Guarantees the Apple minimum 44 × 44 pt hit area without changing the visual size.
    func kardsMinTapTarget() -> some View {
        frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
    }

    /// Icon-only control: French VoiceOver label, optional hint and the minimum hit area.
    func kardsIconButtonAccessibility(_ label: String, hint: String? = nil) -> some View {
        kardsMinTapTarget()
            .accessibilityLabel(Text(label))
            .accessibilityHint(Text(hint ?? ""))
            .accessibilityAddTraits(.isButton)
    }

    /// Money value read as a full sentence by VoiceOver (e.g. "Bénéfice net, 12,50 €").
    func kardsAmountAccessibility(_ label: String, amountEUR: Double) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(label))
            .accessibilityValue(Text(amountEUR.formatted(.currency(code: "EUR"))))
    }
}

/// Announces a short message to VoiceOver users (sale saved, photos injected…).
enum KardsAnnouncer {
    static func announce(_ message: String) {
        guard UIAccessibility.isVoiceOverRunning else { return }
        UIAccessibility.post(notification: .announcement, argument: message)
    }
}
