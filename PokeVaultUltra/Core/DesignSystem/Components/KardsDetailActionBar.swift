import SwiftUI

/// One action of a detail screen: shown in the bottom bar or in its « Plus » sheet.
struct KardsDetailAction: Identifiable {
    /// Stable across body re-evaluations so ForEach updates rows instead of recreating them.
    let id: String
    let title: String
    let icon: String
    var detail: String?
    var isDestructive = false
    let handler: () -> Void

    init(_ title: String, icon: String, detail: String? = nil, isDestructive: Bool = false, id: String? = nil, handler: @escaping () -> Void) {
        self.id = id ?? "\(title)|\(icon)"
        self.title = title
        self.icon = icon
        self.detail = detail
        self.isDestructive = isDestructive
        self.handler = handler
    }
}

struct KardsDetailActionGroup: Identifiable {
    let id: String
    let title: String
    let actions: [KardsDetailAction]

    init(_ title: String, _ actions: [KardsDetailAction], id: String? = nil) {
        self.id = id ?? title
        self.title = title
        self.actions = actions
    }
}

/// Bottom bar shared by every detail screen: one wide main button, two labelled shortcuts, then « Plus ».
struct KardsDetailActionBar: View {
    let primary: KardsDetailAction
    var shortcuts: [KardsDetailAction] = []
    var more: [KardsDetailActionGroup] = []
    @State private var showMore = false
    @State private var pending: KardsDetailAction?
    @Environment(\.kards) private var k
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(spacing: KardsMetrics.s2) {
            if !typeSize.isAccessibilitySize {
                ForEach(shortcuts.prefix(2)) { action in
                    small(action.title, icon: action.icon) { action.handler() }
                }
            }
            if !moreGroups.isEmpty {
                small("Plus", icon: "ellipsis") { showMore = true }
                    .accessibilityLabel("Plus d'actions")
            }
            KardsButton(primary.title, icon: primary.icon, kind: .primary, action: primary.handler)
        }
        .padding(.horizontal, KardsMetrics.s4)
        .padding(.top, KardsMetrics.s3)
        .padding(.bottom, KardsMetrics.s2)
        .background(.ultraThinMaterial)
        .background(k.surfaceFloating.opacity(0.82))
        .overlay(alignment: .top) { Rectangle().fill(k.line).frame(height: 1) }
        .sheet(isPresented: $showMore, onDismiss: runPending) { moreSheet }
    }

    /// At accessibility text sizes the shortcuts leave the bar and head the « Plus » sheet.
    private var moreGroups: [KardsDetailActionGroup] {
        guard typeSize.isAccessibilitySize, !shortcuts.isEmpty else { return more }
        return [KardsDetailActionGroup("Raccourcis", Array(shortcuts.prefix(2)))] + more
    }

    private func small(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.body.weight(.semibold)).accessibilityHidden(true)
                Text(title).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(k.text)
            .frame(minWidth: 50, idealWidth: 66)
            .frame(minHeight: KardsTokens.minTouch + 4)
            .background(k.surfaceRaised, in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(KardsPressStyle(scale: 0.97))
    }

    private var moreSheet: some View {
        NavigationStack {
            KardsScreen(spacing: KardsMetrics.s5) {
                ForEach(moreGroups) { group in
                    VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                        KardsSection(group.title)
                        VStack(spacing: 0) {
                            ForEach(Array(group.actions.enumerated()), id: \.element.id) { index, action in
                                Button {
                                    Haptics.selection()
                                    pending = action
                                    showMore = false
                                } label: {
                                    KardsRow(action.title, subtitle: action.detail, showsChevron: false) {
                                        KardsIconBadge(icon: action.icon, tint: action.isDestructive ? KardsTokens.loss : KardsTokens.accent())
                                    }
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(KardsPressStyle(scale: 0.99))
                                if index < group.actions.count - 1 {
                                    Rectangle().fill(k.line).frame(height: 1).padding(.leading, 52)
                                }
                            }
                        }
                        .kardsCard(padding: KardsMetrics.s3)
                    }
                }
            }
            .navigationTitle("Plus d'actions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { showMore = false } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// The chosen action runs once the sheet is gone, so it can present its own sheet.
    private func runPending() {
        pending?.handler()
        pending = nil
    }
}
