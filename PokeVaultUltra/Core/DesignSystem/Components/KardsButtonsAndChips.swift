import SwiftUI

/// Press feedback shared by every tappable element.
struct KardsPressStyle: ButtonStyle {
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .kardsAnimation(KardsMotion.instant, value: configuration.isPressed)
    }
}

/// Action button. `primary` is the single main action of a screen.
struct KardsButton: View {
    enum Kind { case primary, secondary, ghost, destructive }

    let title: String
    var icon: String? = nil
    var kind: Kind = .primary
    var isLoading = false
    var compact = false
    let action: () -> Void
    @Environment(\.kards) private var k
    @Environment(\.isEnabled) private var isEnabled

    init(_ title: String, icon: String? = nil, kind: Kind = .primary, isLoading: Bool = false,
         compact: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.kind = kind
        self.isLoading = isLoading
        self.compact = compact
        self.action = action
    }

    var body: some View {
        Button {
            guard !isLoading else { return }
            Haptics.light()
            action()
        } label: {
            HStack(spacing: KardsMetrics.s2) {
                if isLoading {
                    ProgressView().tint(foreground)
                } else if let icon {
                    Image(systemName: icon).font(.body.weight(.semibold))
                }
                Text(title)
                    .kardsText(compact ? .callout : .bodyStrong)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, compact ? KardsMetrics.s4 : KardsMetrics.s5)
            .frame(maxWidth: compact ? nil : .infinity, minHeight: height)
            .background(background, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(KardsPressStyle())
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel(isLoading ? "\(title), en cours" : title)
    }

    private var height: CGFloat {
        if compact { return KardsMetrics.buttonCompact }
        return kind == .primary ? KardsMetrics.buttonPrimary : KardsMetrics.touch
    }

    private var foreground: Color {
        switch kind {
        case .primary: return KardsTokens.onAccent
        case .secondary: return k.text
        case .ghost: return KardsTokens.accent()
        case .destructive: return k.loss
        }
    }

    private var background: Color {
        switch kind {
        case .primary: return KardsTokens.accent()
        case .secondary: return k.surfaceRaised
        case .ghost: return .clear
        case .destructive: return k.loss.opacity(0.14)
        }
    }
}

/// Icon-only button. The accessibility label is mandatory.
struct KardsIconButton: View {
    enum Kind { case plain, filled, floating }

    let icon: String
    let label: String
    var kind: Kind = .plain
    var isSelected = false
    let action: () -> Void
    @Environment(\.kards) private var k

    init(_ icon: String, label: String, kind: Kind = .plain, isSelected: Bool = false, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.kind = kind
        self.isSelected = isSelected
        self.action = action
    }

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(isSelected ? KardsTokens.accent() : k.text)
                .frame(width: 40, height: 40)
                .background {
                    switch kind {
                    case .plain: Color.clear
                    case .filled: Circle().fill(k.surfaceRaised)
                    case .floating: Circle().fill(.ultraThinMaterial)
                    }
                }
                .frame(width: KardsMetrics.touch, height: KardsMetrics.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(KardsPressStyle())
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Filter, status or quick-action chip.
struct KardsChip: View {
    let text: String
    var icon: String? = nil
    var tint: Color? = nil
    var isSelected = false
    var action: (() -> Void)? = nil
    @Environment(\.kards) private var k

    init(_ text: String, icon: String? = nil, tint: Color? = nil, isSelected: Bool = false, action: (() -> Void)? = nil) {
        self.text = text
        self.icon = icon
        self.tint = tint
        self.isSelected = isSelected
        self.action = action
    }

    var body: some View {
        if let action {
            Button {
                Haptics.selection()
                action()
            } label: { label }
            .buttonStyle(KardsPressStyle())
            .accessibilityAddTraits(isSelected ? .isSelected : [])
        } else {
            label
        }
    }

    private var label: some View {
        let color = tint ?? KardsTokens.accent()
        let active = isSelected || (action == nil && tint != nil)
        return HStack(spacing: 6) {
            if let icon {
                Image(systemName: icon).font(.footnote.weight(.semibold))
            }
            Text(text)
                .kardsText(.callout)
                .fontWeight(active ? .semibold : .regular)
                .lineLimit(1)
        }
        .foregroundStyle(active ? color : k.text)
        .padding(.horizontal, KardsMetrics.s3)
        .frame(minHeight: KardsMetrics.buttonCompact)
        .background(active ? color.opacity(0.16) : k.surfaceRaised, in: Capsule())
        .overlay(Capsule().strokeBorder(isSelected ? color.opacity(0.6) : Color.clear, lineWidth: 1))
        .contentShape(Capsule())
    }
}

/// Non-interactive status pill with an optional dot.
struct KardsPill: View {
    let text: String
    var tint: Color = KardsTokens.accent()
    var showDot: Bool = true

    var body: some View {
        HStack(spacing: 5) {
            if showDot {
                Circle().fill(tint).frame(width: 6, height: 6)
            }
            Text(text)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(tint.opacity(0.14), in: Capsule())
    }
}
