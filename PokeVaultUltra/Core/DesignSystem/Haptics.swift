import UIKit

@MainActor
enum Haptics {
    /// Réglages → Retours : vibrations on/off (on by default).
    static var isEnabled: Bool { QoLPreferences.defaults.object(forKey: "qol.haptics.v1") as? Bool ?? true }

    static func selection() {
        guard isEnabled else { return }
        let generator = UISelectionFeedbackGenerator()
        generator.prepare()
        generator.selectionChanged()
    }

    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .medium) {
        guard isEnabled else { return }
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
    }

    static func notification(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        guard isEnabled else { return }
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(type)
    }

    static func light() { impact(.light) }
    static func medium() { impact(.medium) }
    static func heavy() { impact(.heavy) }
    static func success() { notification(.success) }
    static func error() { notification(.error) }

    /// #29 Nuanced Apple Taptic Engine pattern for > 50 € Jackpot hits
    static func hitJackpot() {
        guard isEnabled else { return }
        let heavy = UIImpactFeedbackGenerator(style: .heavy)
        heavy.prepare()
        heavy.impactOccurred(intensity: 1.0)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
            let notif = UINotificationFeedbackGenerator()
            notif.notificationOccurred(.success)
        }
    }

    /// #29 Distinct double-tap warning for duplicate card detected
    static func duplicateWarning() {
        let soft = UIImpactFeedbackGenerator(style: .rigid)
        soft.prepare()
        soft.impactOccurred(intensity: 0.7)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            soft.impactOccurred(intensity: 0.5)
        }
    }
}
