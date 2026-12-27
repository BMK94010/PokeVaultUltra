import SwiftUI
import UIKit

/// Home-screen quick actions (long press on the icon): each one is turned into a `pokevault://` link.
enum KardsQuickActions {
    static let prefix = "com.pokevault.shortcut."
    static let opened = Notification.Name("kards.quickAction.opened")
    /// Kept until the SwiftUI scene is ready to read it (cold launch).
    static var pending: URL?

    static func url(for type: String) -> URL? {
        guard type.hasPrefix(prefix) else { return nil }
        return URL(string: "pokevault://" + type.dropFirst(prefix.count))
    }

    static func handle(_ item: UIApplicationShortcutItem) -> Bool {
        guard let url = url(for: item.type) else { return false }
        pending = url
        NotificationCenter.default.post(name: opened, object: nil)
        return true
    }
}

final class KardsAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem { _ = KardsQuickActions.handle(item) }
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = KardsSceneDelegate.self
        return configuration
    }
}

final class KardsSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        completionHandler(KardsQuickActions.handle(shortcutItem))
    }
}
