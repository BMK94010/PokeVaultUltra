import SwiftUI

/// Floating bar pinned to the bottom of a detail screen: one primary action, at most one secondary.
struct KardsActionBar<Leading: View>: View {
    struct Action {
        let title: String
        var icon: String? = nil
        var isEnabled = true
        let handler: () -> Void

        init(_ title: String, icon: String? = nil, isEnabled: Bool = true, handler: @escaping () -> Void) {
            self.title = title
            self.icon = icon
            self.isEnabled = isEnabled
            self.handler = handler
        }
    }

    let primary: Action
    var secondary: Action? = nil
    private let leading: () -> Leading
    @Environment(\.kards) private var k

    init(primary: Action, secondary: Action? = nil, @ViewBuilder leading: @escaping () -> Leading = { EmptyView() }) {
        self.primary = primary
        self.secondary = secondary
        self.leading = leading
    }

    var body: some View {
        HStack(spacing: KardsMetrics.s3) {
            leading()
            if let secondary {
                KardsButton(secondary.title, icon: secondary.icon, kind: .secondary, action: secondary.handler)
                    .disabled(!secondary.isEnabled)
            }
            KardsButton(primary.title, icon: primary.icon, kind: .primary, action: primary.handler)
                .disabled(!primary.isEnabled)
        }
        .padding(.horizontal, KardsMetrics.s5)
        .padding(.top, KardsMetrics.s3)
        .padding(.bottom, KardsMetrics.s2)
        .background(.ultraThinMaterial)
        .background(k.surfaceFloating.opacity(0.82))
        .overlay(alignment: .top) { Rectangle().fill(k.line).frame(height: 1) }
    }
}

/// Row that becomes a column at accessibility text sizes.
struct KardsAdaptiveStack<Content: View>: View {
    var spacing: CGFloat = KardsMetrics.s3
    @ViewBuilder var content: () -> Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: spacing, content: content)
        } else {
            HStack(alignment: .top, spacing: spacing, content: content)
        }
    }
}

/// Collapsible section inside a detail screen.
struct KardsDisclosure<Content: View>: View {
    let title: String
    @State private var isOpen: Bool
    private let content: () -> Content
    @Environment(\.kards) private var k

    init(_ title: String, isOpen: Bool = true, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        _isOpen = State(initialValue: isOpen)
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            Button {
                Haptics.selection()
                KardsMotion.animate(KardsMotion.standard) { isOpen.toggle() }
            } label: {
                HStack {
                    Text(title)
                        .kardsText(.title3)
                        .foregroundStyle(k.text)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(k.textMuted)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .frame(minHeight: KardsMetrics.touch)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(isOpen ? "développé" : "réduit")

            if isOpen {
                content()
                    .transition(.opacity)
            }
        }
        .kardsCard()
    }
}

/// Plain canvas background for full-screen tools.
struct KardsBackdrop: View {
    var accent: Color? = nil
    @Environment(\.kards) private var k

    var body: some View {
        k.canvas.ignoresSafeArea()
    }
}

extension View {
    func kardsListStyle() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(KardsTokens.canvas.ignoresSafeArea())
    }
}
