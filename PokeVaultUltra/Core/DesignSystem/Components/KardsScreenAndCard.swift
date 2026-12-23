import SwiftUI

/// Level-1 content card: flat surface, subtle hairline, soft depth.
struct KardsCardModifier: ViewModifier {
    enum Style { case plain, hero, raised }
    var style: Style = .plain
    var padding: CGFloat = KardsMetrics.s4
    var radius: CGFloat? = nil
    var tint: Color? = nil
    @Environment(\.kards) private var k

    func body(content: Content) -> some View {
        let corner = radius ?? (style == .hero ? KardsMetrics.rXL : KardsMetrics.rL)
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        let fill: Color = style == .raised ? k.surfaceRaised : k.surface
        let topBorder: Color = tint?.opacity(0.55) ?? (k.isLight ? k.lineStrong : Color.white.opacity(0.14))
        let bottomBorder: Color = tint?.opacity(0.15) ?? (k.isLight ? k.line : Color.white.opacity(0.03))
        return content
            .padding(padding)
            .background(
                ZStack {
                    shape.fill(fill)
                    if !k.isLight {
                        shape.fill(
                            LinearGradient(
                                colors: [Color.white.opacity(style == .hero ? 0.06 : 0.035), .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    }
                    if let tint {
                        shape.fill(
                            LinearGradient(
                                colors: [tint.opacity(0.12), .clear],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
                }
            )
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [topBorder, bottomBorder], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
            )
            .shadow(color: .black.opacity(k.isLight ? 0.06 : 0.28), radius: style == .hero ? 18 : 10, y: 6)
    }
}

extension View {
    func kardsCard(_ style: KardsCardModifier.Style = .plain, padding: CGFloat = KardsMetrics.s4,
                   radius: CGFloat? = nil, tint: Color? = nil) -> some View {
        modifier(KardsCardModifier(style: style, padding: padding, radius: radius, tint: tint))
    }

    func kardsCard(theme: KardsSurfaceTheme, radius: CGFloat = KardsMetrics.rL, padding: CGFloat = KardsMetrics.s4,
                   borderTint: Color? = nil) -> some View {
        modifier(KardsCardModifier(style: .plain, padding: padding, radius: radius, tint: borderTint))
    }
}

/// Root container of a screen: canvas or ambient background, side margins, dock clearance, bottom action bar.
struct KardsScreen<Content: View, Bar: View>: View {
    private let title: String?
    private let ambient: Color?
    private let spacing: CGFloat
    private let content: () -> Content
    private let actionBar: () -> Bar

    init(_ title: String? = nil, ambient: Color? = nil, spacing: CGFloat = KardsMetrics.s6,
         @ViewBuilder content: @escaping () -> Content, @ViewBuilder actionBar: @escaping () -> Bar) {
        self.title = title
        self.ambient = ambient
        self.spacing = spacing
        self.content = content
        self.actionBar = actionBar
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) {
                content()
            }
            .padding(.horizontal, KardsMetrics.s5)
            .padding(.top, KardsMetrics.s2)
            .padding(.bottom, KardsMetrics.dockClearance)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .background(KardsAmbientBackground(tint: ambient))
        .safeAreaInset(edge: .bottom, spacing: 0) { actionBar() }
        .kardsNavigationTitle(title)
    }
}

extension KardsScreen where Bar == EmptyView {
    init(_ title: String? = nil, ambient: Color? = nil, spacing: CGFloat = KardsMetrics.s6,
         @ViewBuilder content: @escaping () -> Content) {
        self.init(title, ambient: ambient, spacing: spacing, content: content, actionBar: { EmptyView() })
    }
}

private extension View {
    @ViewBuilder func kardsNavigationTitle(_ title: String?) -> some View {
        if let title { navigationTitle(title) } else { self }
    }
}

/// Section title with an optional action on the right.
struct KardsSection<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    private let trailing: () -> Trailing
    @Environment(\.kards) private var k

    init(_ title: String, subtitle: String? = nil, @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: KardsMetrics.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .kardsText(.title1)
                    .foregroundStyle(k.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle)
                        .kardsText(.callout)
                        .foregroundStyle(k.textMuted)
                }
            }
            Spacer(minLength: KardsMetrics.s2)
            trailing()
        }
        .padding(.top, KardsMetrics.s2)
    }
}

struct KardsSectionLink: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .kardsText(.callout)
                .foregroundStyle(KardsTokens.accent())
                .frame(minHeight: KardsMetrics.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(KardsPressStyle())
    }
}

struct KardsMicroLabel: View {
    let text: String
    var color: Color? = nil
    @Environment(\.kards) private var k

    var body: some View {
        Text(text)
            .kardsText(.micro)
            .foregroundStyle(color ?? k.textMuted)
    }
}
