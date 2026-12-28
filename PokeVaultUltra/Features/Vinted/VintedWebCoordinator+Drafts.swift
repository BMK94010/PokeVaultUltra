import Combine
import WebKit

/// A page revision ends on navigation. A private save can be acknowledged on the next page.
@MainActor
final class VintedDraftMonitor {
    struct Attempt {
        let id = UUID()
        let revision: String
        let itemID: UUID
        let deadline = ContinuousClock.now.advanced(by: .seconds(10))
    }

    let manual = PassthroughSubject<(Attempt, String), Never>()
    private var source: (revision: String, itemID: UUID)?
    private var pending: Attempt?
    private var automaticRevision: String?
    private var redirected = false

    func configure(revision: String, itemID: UUID?) {
        guard let itemID else { reset(); return }
        if source?.itemID != itemID { reset() }
        if pending == nil { redirected = false }
        source = (revision, itemID)
    }

    func reset() {
        source = nil
        pending = nil
        redirected = false
        automaticRevision = nil
    }

    func navigationStarted() {
        if redirected { reset() }
        else { redirected = true }
    }

    func clicked(revision: String, manualTitle: String?) {
        guard let source, source.revision == revision else { return }
        let attempt = Attempt(revision: revision, itemID: source.itemID)
        if let manualTitle {
            guard automaticRevision == nil else { return }
            pending = attempt
            manual.send((attempt, manualTitle))
        } else if automaticRevision == revision && pending == nil {
            pending = attempt
        }
    }

    func save(revision: String, browser: VintedWebCoordinator,
              click: () async throws -> Any?) async throws -> String {
        pending = nil
        automaticRevision = revision
        defer { automaticRevision = nil }
        do {
            let result = try await click() as? String
            if result != "clicked" { return result ?? "unconfirmed" }
            if pending == nil { clicked(revision: revision, manualTitle: nil) }
        } catch {
            // WebKit may tear down the calling document immediately after the click.
            guard pending?.revision == revision else { throw error }
        }
        guard let attempt = pending, attempt.revision == revision else { return "unconfirmed" }
        return await confirmed(attempt, browser: browser) ? "saved" : "unconfirmed"
    }

    func confirmed(_ attempt: Attempt, browser: VintedWebCoordinator) async -> Bool {
        defer { if pending?.id == attempt.id { pending = nil } }
        while !Task.isCancelled, ContinuousClock.now < attempt.deadline,
              pending?.id == attempt.id, browser.failure == nil {
            if !browser.loading, let url = browser.webView.url, url == browser.url {
                guard Self.accepts(url) else { return false }
                do {
                    let saved = try await browser.webView.callAsyncJavaScript(
                        "return window.__kardsPage?.savedNotice() === true",
                        arguments: [:], contentWorld: .world(name: "KARDS"))
                    if saved as? Bool == true, pending?.id == attempt.id,
                       browser.webView.url == url, !Task.isCancelled { return true }
                } catch {
                    if browser.failure != nil { return false }
                }
            }
            do { try await Task.sleep(for: .milliseconds(150)) } catch { return false }
        }
        return false
    }

    static func accepts(_ url: URL) -> Bool {
        guard VintedWebPage.platform(url) == .vinted else { return false }
        return [.create, .dressing, .home].contains(VintedWebPage.identify(url)) ||
            ["/drafts", "/items/drafts"].contains(url.path)
    }
}
