import SwiftUI

/// One action of a list row: offered by swipe, in the long-press menu and to VoiceOver.
/// Titles are unique within a row, so the title is a stable identity across renders.
struct KardsRowAction: Identifiable {
    var id: String { title }
    let title: String
    let icon: String
    var tint: Color = KardsTokens.accent()
    var isDestructive = false
    let handler: () -> Void

    init(_ title: String, icon: String, tint: Color = KardsTokens.accent(), isDestructive: Bool = false,
         handler: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.tint = isDestructive ? KardsTokens.loss : tint
        self.isDestructive = isDestructive
        self.handler = handler
    }
}

extension View {
    /// The one gesture grammar of KARDS lists: swipe left = main action (full swipe runs it),
    /// swipe right = secondary action, long press = every action, destructive ones last.
    /// Every swipe action is also in the menu and exposed as a VoiceOver custom action.
    func kardsRowActions(primary: KardsRowAction?, secondary: KardsRowAction? = nil,
                         menu: [KardsRowAction] = []) -> some View {
        let all = KardsRowActions.ordered(primary: primary, secondary: secondary, menu: menu)
        return self
            .swipeActions(edge: .trailing, allowsFullSwipe: primary?.isDestructive == false) {
                if let primary { KardsRowActions.button(primary) }
            }
            .swipeActions(edge: .leading, allowsFullSwipe: false) {
                if let secondary { KardsRowActions.button(secondary) }
            }
            .contextMenu {
                ForEach(all.filter { !$0.isDestructive }) { KardsRowActions.menuButton($0) }
                if all.contains(where: \.isDestructive) {
                    Divider()
                    ForEach(all.filter(\.isDestructive)) { KardsRowActions.menuButton($0) }
                }
            }
            .accessibilityActions {
                ForEach(all) { action in Button(action.title) { action.handler() } }
            }
    }
}

enum KardsRowActions {
    /// Menu order: main, secondary, the rest, and destructive actions always last.
    static func ordered(primary: KardsRowAction?, secondary: KardsRowAction?, menu: [KardsRowAction]) -> [KardsRowAction] {
        let all = [primary, secondary].compactMap { $0 } + menu
        return all.filter { !$0.isDestructive } + all.filter(\.isDestructive)
    }

    static func button(_ action: KardsRowAction) -> some View {
        Button {
            Haptics.selection()
            action.handler()
        } label: { Label(action.title, systemImage: action.icon) }
            .tint(action.tint)
    }

    static func menuButton(_ action: KardsRowAction) -> some View {
        Button(role: action.isDestructive ? .destructive : nil) {
            Haptics.selection()
            action.handler()
        } label: { Label(action.title, systemImage: action.icon) }
    }
}

/// Deletion with a 5 s « Annuler »: the row is hidden at once and only deleted when the delay ends.
@MainActor
enum KardsUndoableDelete {
    static let delay: Duration = .seconds(5)

    static func run(id: UUID, hidden: Binding<Set<UUID>>, message: String, container: AppContainer,
                    commit: @escaping () -> Void) {
        run(ids: [id], hidden: hidden, message: message, container: container, commit: commit)
    }

    static func run(ids: [UUID], hidden: Binding<Set<UUID>>, message: String, container: AppContainer,
                    commit: @escaping () -> Void) {
        guard let id = ids.first else { return }
        KardsMotion.animate { hidden.wrappedValue.formUnion(ids) }
        Haptics.notification(.warning)
        container.showKardsToast(message) {
            KardsMotion.animate { hidden.wrappedValue.subtract(ids) }
        }
        Task { @MainActor in
            try? await Task.sleep(for: delay)
            guard hidden.wrappedValue.contains(id) else { return }
            commit()
            hidden.wrappedValue.subtract(ids)
        }
    }
}
