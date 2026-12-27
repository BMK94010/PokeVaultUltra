import Foundation
import Observation

/// Main-actor load state of `PriorityBlocksCatalog`, observed by SwiftUI views to show a loading state.
@MainActor
@Observable
final class PriorityCatalogReadiness {
    static let shared = PriorityCatalogReadiness()

    private(set) var isReady = false
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    private init() {}

    func startLoading() {
        guard !isReady, loadTask == nil else { return }
        loadTask = Task {
            await Task.detached(priority: .userInitiated) {
                PriorityBlocksCatalog.shared.warmUp()
            }.value
            isReady = true
        }
    }

    func load() async {
        startLoading()
        await loadTask?.value
    }
}
