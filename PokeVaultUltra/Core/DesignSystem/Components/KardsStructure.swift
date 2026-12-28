import SwiftUI

// MARK: - Card

/// Shared surface with an opaque fallback for increased contrast.
struct KardsCardModifier: ViewModifier {
    enum Style { case plain, hero, raised }
    var style: Style = .plain
    var padding: CGFloat = KardsMetrics.s4
    var radius: CGFloat? = nil
    var tint: Color? = nil
    @Environment(\.kards) private var k
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let corner = radius ?? (style == .hero ? KardsMetrics.rL : KardsMetrics.rM)
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        let fill: Color = style == .raised ? k.surfaceRaised : k.surface
        let topBorder: Color = tint?.opacity(0.55) ?? (k.isLight ? k.lineStrong : Color.white.opacity(0.14))
        let bottomBorder: Color = tint?.opacity(0.15) ?? (k.isLight ? k.line : Color.white.opacity(0.03))
        return content
            .padding(padding)
            .background(
                ZStack {
                    if k.isGlass && !reduceTransparency && contrast != .increased {
                        KardsGlassFill(shape: shape, raised: style != .plain)
                    } else {
                        shape.fill(fill)
                    }
                    if !k.isLight && !reduceTransparency && !k.isGlass {
                        shape.fill(
                            LinearGradient(
                                colors: [Color.white.opacity(style == .hero ? 0.06 : 0.035), .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    }
                    if let tint, !reduceTransparency {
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
            .overlay {
                if contrast == .increased {
                    shape.strokeBorder(tint ?? k.lineStrong, lineWidth: 1.5)
                } else if !k.isGlass || reduceTransparency || tint != nil {
                    shape.strokeBorder(
                        LinearGradient(colors: [topBorder, bottomBorder], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
                }
            }
            .shadow(color: .black.opacity(reduceTransparency ? 0 : (k.isLight ? 0.05 : 0.16)), radius: style == .hero ? 16 : 6, y: 4)
    }
}

extension View {
    func kardsCard(_ style: KardsCardModifier.Style = .plain, padding: CGFloat = KardsMetrics.s4,
                   radius: CGFloat? = nil, tint: Color? = nil) -> some View {
        modifier(KardsCardModifier(style: style, padding: padding, radius: radius, tint: tint))
    }

    /// Same card, for call sites that still pass the surface.
    func kardsCard(theme: KardsSurfaceTheme, radius: CGFloat = KardsMetrics.rL, padding: CGFloat = KardsMetrics.s4,
                   borderTint: Color? = nil) -> some View {
        modifier(KardsCardModifier(style: .plain, padding: padding, radius: radius, tint: borderTint))
    }
}

// MARK: - Screen

/// Root container of a screen: canvas or ambient background, side margins, dock clearance, bottom action bar.
struct KardsScreen<Content: View, Bar: View>: View {
    private let title: String?
    private let ambient: Color?
    private let spacing: CGFloat
    private let content: () -> Content
    private let actionBar: () -> Bar
    @Environment(\.kards) private var k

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
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(.hidden)
        .background(KardsAmbientBackground(tint: ambient))
        .overlay(alignment: .top) {
            // Without a navigation bar, scrolled content would show through the clock and battery.
            if title == nil {
                GeometryReader { proxy in
                    k.canvas.opacity(0.94)
                        .frame(height: proxy.safeAreaInsets.top)
                        .offset(y: -proxy.safeAreaInsets.top)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .kardsActionBar(Bar.self == EmptyView.self ? nil : actionBar)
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
    /// An empty `safeAreaInset` takes the whole height on iOS 27 and collapses the scroll view, so it is only added for a real bar.
    @ViewBuilder func kardsActionBar<Bar: View>(_ bar: (() -> Bar)?) -> some View {
        if let bar { safeAreaInset(edge: .bottom, spacing: 0) { bar().fixedSize(horizontal: false, vertical: true) } } else { self }
    }

    @ViewBuilder func kardsNavigationTitle(_ title: String?) -> some View {
        if let title { navigationTitle(title) } else { self }
    }
}

// MARK: - Section header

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
                    .fixedSize(horizontal: false, vertical: true)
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

/// "Tout voir" style link used on the right of a section.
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

/// Small uppercase label above a value.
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

// MARK: - Bottom action bar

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
        KardsAdaptiveStack {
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

// MARK: - Adaptive stack and disclosure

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
        if k.isGlass {
            KardsGlassLights().ignoresSafeArea()
        } else {
            k.canvas.ignoresSafeArea()
        }
    }
}

extension View {
    /// Forms and lists sit on the canvas of the active surface instead of the system grouped background.
    func kardsListStyle() -> some View {
        self
            .scrollDismissesKeyboard(.interactively)
            .environment(\.defaultMinListRowHeight, KardsMetrics.touch)
            .scrollContentBackground(.hidden)
            .background(KardsBackdrop())
    }
}
