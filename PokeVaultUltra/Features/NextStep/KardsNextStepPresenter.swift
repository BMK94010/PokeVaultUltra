import SwiftData
import SwiftUI
import UIKit

/// Hosts the « étape suivante » banner in its own window so it stays above any open sheet,
/// and presents the proposed screen from the top-most controller.
@MainActor
final class KardsNextStepPresenter {
    static let shared = KardsNextStepPresenter()
    private var window: UIWindow?
    private static let height: CGFloat = 96

    private var scene: UIWindowScene? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
    }

    func show(_ suggestion: KardsNextStepSuggestion, container: AppContainer, onRun: @escaping () -> Void) {
        hide()
        guard let scene, let main = scene.windows.first(where: \.isKeyWindow) ?? scene.windows.first else { return }
        let banner = KardsNextStepBanner(suggestion: suggestion, onRun: onRun, onDismiss: { container.nextStep = nil })
            .environment(container)
            .environment(\.kards, container.surfaceTheme.palette)
            .tint(container.surfaceTheme.palette.accent(container.activeWorkspace))
        let host = UIHostingController(rootView: banner)
        host.view.backgroundColor = .clear
        host.safeAreaRegions = []
        let bounds = main.bounds
        // The window only covers the banner strip, so everything else stays touchable.
        let y = bounds.height - main.safeAreaInsets.bottom - KardsMetrics.dockClearance - Self.height
        let overlay = UIWindow(windowScene: scene)
        overlay.frame = CGRect(x: 0, y: y, width: bounds.width, height: Self.height)
        overlay.windowLevel = .statusBar - 1
        overlay.backgroundColor = .clear
        overlay.rootViewController = host
        overlay.isHidden = false
        overlay.alpha = 0
        overlay.transform = CGAffineTransform(translationX: 0, y: 24)
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.28) {
            overlay.alpha = 1
            overlay.transform = .identity
        }
        window = overlay
        UIAccessibility.post(notification: .announcement,
                             argument: "\(suggestion.done). Étape suivante : \(suggestion.title)")
    }

    func hide() {
        window?.isHidden = true
        window = nil
    }

    /// Presents a screen above whatever is on screen, sheets included.
    func present<Content: View>(_ view: Content, container: AppContainer, modelContext: ModelContext) {
        guard let root = scene?.windows.first(where: { $0 !== window && $0.rootViewController != nil })?.rootViewController else { return }
        var top = root
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        let host = UIHostingController(rootView: view
            .environment(container)
            .environment(container.privacyManager)
            .environment(\.kards, container.surfaceTheme.palette)
            .tint(container.surfaceTheme.palette.accent(container.activeWorkspace))
            .modelContainer(modelContext.container))
        top.present(host, animated: true)
    }
}
