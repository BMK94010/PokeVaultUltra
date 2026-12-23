import Foundation
import UserNotifications


/// Local notification when cards of the stock gained value at the last quote refresh.
enum KardsRiseAlerts {
    private static let enabledKey = "kards.alerts.rise.enabled"
    private static let thresholdKey = "kards.alerts.rise.thresholdPercent"

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
    }

    /// Minimum rise, in percent, between two quote refreshes.
    static var thresholdPercent: Double {
        get {
            let stored = UserDefaults.standard.double(forKey: thresholdKey)
            return stored > 0 ? stored : 15
        }
        set { UserDefaults.standard.set(newValue, forKey: thresholdKey) }
    }

    struct Rise: Sendable {
        let name: String
        let oldEUR: Double
        let newEUR: Double
        var percent: Double { (newEUR - oldEUR) / oldEUR * 100 }
    }

    /// A rise counts when the card is worth at least 2 € and gained at least the threshold.
    static func rise(name: String, oldEUR: Double, newEUR: Double) -> Rise? {
        guard isEnabled, oldEUR > 0, newEUR >= 2 else { return nil }
        let candidate = Rise(name: name, oldEUR: oldEUR, newEUR: newEUR)
        return candidate.percent >= thresholdPercent ? candidate : nil
    }

    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func notify(_ rises: [Rise]) {
        guard isEnabled, !rises.isEmpty else { return }
        let top = rises.sorted { $0.percent > $1.percent }.prefix(3)
        let content = UNMutableNotificationContent()
        content.title = rises.count == 1 ? "1 carte en hausse" : "\(rises.count) cartes en hausse"
        content.body = top
            .map { "\($0.name) +\(Int($0.percent.rounded())) % (\(String(format: "%.2f", $0.newEUR)) €)" }
            .joined(separator: " · ")
        content.sound = .default
        let request = UNNotificationRequest(identifier: "kards.rise.\(Int(Date().timeIntervalSince1970))",
                                            content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
