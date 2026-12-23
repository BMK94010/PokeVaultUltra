import Foundation
import UserNotifications
import UIKit

/// Local reminders (no server): quarterly URSSAF declaration.
enum KardsReminders {
    static let urssafKey = "pv.reminder.urssaf.v1"
    private static let urssafIDs = (1...4).map { "kards.urssaf.q\($0)" }

    /// Last day of the month following each quarter, 10:00.
    static let urssafDates: [DateComponents] = [(1, 31), (4, 30), (7, 31), (10, 31)].map {
        DateComponents(month: $0.0, day: $0.1, hour: 10)
    }

    static func setURSSAFReminder(_ enabled: Bool) async -> Bool {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: urssafIDs)
        guard enabled else { return true }
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return false }
        for (id, date) in zip(urssafIDs, urssafDates) {
            let content = UNMutableNotificationContent()
            content.title = "Déclaration URSSAF"
            content.body = "C'est le moment de déclarer ton chiffre d'affaires du trimestre (KARDS → Fiscalité)."
            let request = UNNotificationRequest(identifier: id, content: content,
                                                trigger: UNCalendarNotificationTrigger(dateMatching: date, repeats: true))
            try? await center.add(request)
        }
        return true
    }

    /// Shown when the 9:16 export finishes while KARDS is in the background.
    @MainActor
    static func notifyVideoExported() async {
        guard UIApplication.shared.applicationState != .active else { return }
        let content = UNMutableNotificationContent()
        content.title = "Vidéo prête"
        content.body = "Ton export 9:16 est terminé : ouvre KARDS pour la publier sur TikTok ou YouTube Shorts."
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: "kards.video.\(UUID().uuidString)", content: content, trigger: nil)
        )
    }
}
