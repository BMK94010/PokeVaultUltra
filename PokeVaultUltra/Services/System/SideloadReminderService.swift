import Foundation
import UserNotifications

/// Schedules a Day-6 local notification so Mattheo never gets locked out of his free 7-day sideload certificate.
enum SideloadReminderService {
    private static let notificationID = "pv.sideload.resign.day6"
    private static let lastScheduledVersionKey = "pv.sideload.lastScheduledBuildDate"

    static func scheduleIfNeeded() {
        let now = Date().timeIntervalSince1970
        let last = UserDefaults.standard.double(forKey: lastScheduledVersionKey)
        // Refresh the Day-6 reminder at most once every 24h on app launch
        guard now - last > 24 * 3600 else { return }

        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            UserDefaults.standard.set(now, forKey: lastScheduledVersionKey)

            let content = UNMutableNotificationContent()
            content.title = "PokéVault Ultra — Re-signature J-1"
            content.body = "Pense à rafraîchir PokéVault Ultra dans SideStore / Sideloadly (certificat gratuit 7 jours)."
            content.sound = .default

            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 6 * 24 * 3600, repeats: false)
            let request = UNNotificationRequest(identifier: notificationID, content: content, trigger: trigger)
            center.removePendingNotificationRequests(withIdentifiers: [notificationID])
            center.add(request)
        }
    }
}
