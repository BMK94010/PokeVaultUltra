import SwiftUI

/// Empty state used by the existing screens; draws the shared KARDS empty state.
struct EmptyStateView: View {
    let title: String
    let message: String
    let systemImage: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        KardsEmptyState(title: title, message: message, actionTitle: actionTitle, action: action)
    }
}
