import SwiftUI

/// Press feedback shared by every tappable element.
struct KardsPressStyle: ButtonStyle {
    var scale: CGFloat = 0.97
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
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
                    .multilineTextAlignment(.center)
                    .padding(.vertical, compact ? KardsMetrics.s1 : KardsMetrics.s2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, compact ? KardsMetrics.s4 : KardsMetrics.s5)
            .frame(maxWidth: compact ? nil : .infinity, minHeight: height)
            .background {
                let shape = RoundedRectangle(cornerRadius: compact ? KardsMetrics.rM : KardsMetrics.rL, style: .continuous)
                shape.fill(background.gradient)
                    .overlay(shape.strokeBorder(kind == .ghost ? .clear : k.lineStrong, lineWidth: 1))
            }
            .frame(minHeight: KardsMetrics.minTapTarget)
            .contentShape(Rectangle())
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
                .kardsFont(18, weight: .medium)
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

// MARK: - Chips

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
            } label: {
                label
                    .frame(minWidth: KardsMetrics.minTapTarget, minHeight: KardsMetrics.minTapTarget)
                    .contentShape(Rectangle())
            }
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
            if isSelected && icon == nil {
                Image(systemName: "checkmark").font(.caption.bold()).accessibilityHidden(true)
            } else if let icon {
                Image(systemName: icon).font(.footnote.weight(.semibold)).accessibilityHidden(true)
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

// MARK: - Segmented control

/// Segmented selector with a sliding thumb.
struct KardsSegmented<Item: Hashable & Identifiable>: View {
    let items: [Item]
    @Binding var selection: Item
    let title: (Item) -> String
    @Namespace private var thumb
    @Environment(\.kards) private var k

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            Menu {
                Picker("Choisir", selection: $selection) {
                    ForEach(items) { item in Text(title(item)).tag(item) }
                }
            } label: {
                Label(title(selection), systemImage: "chevron.up.chevron.down")
                    .kardsText(.callout).foregroundStyle(k.text)
                    .padding(KardsMetrics.s2)
                    .frame(maxWidth: .infinity, minHeight: KardsMetrics.touch)
                    .background(k.surfaceRaised, in: RoundedRectangle(cornerRadius: KardsMetrics.rM))
            }
            .accessibilityLabel(title(selection))
            .accessibilityHint("Changer de sélection")
        } else {
            segments
        }
    }

    private var segments: some View {
        let shape = RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous)
        return HStack(spacing: 2) {
            ForEach(items) { item in
                let selected = selection == item
                Button {
                    guard !selected else { return }
                    Haptics.selection()
                    KardsMotion.animate(KardsMotion.snappy) { selection = item }
                } label: {
                    Text(title(item))
                        .kardsText(items.count > 3 ? .caption : .callout)
                        .fontWeight(selected ? .bold : .medium)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .foregroundStyle(selected ? KardsTokens.onAccent : k.textMuted)
                        .padding(.vertical, KardsMetrics.s1)
                        .frame(maxWidth: .infinity, minHeight: KardsMetrics.minTapTarget)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous)
                                    .fill(KardsTokens.accent().gradient)
                                    .matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title(item))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(KardsMetrics.s1)
        .background(k.surface, in: shape)
        .overlay(shape.strokeBorder(k.line, lineWidth: 1))
    }
}

/// Pro / Perso / Tout universe switch shown in the top bar of root screens.
struct KardsWorkspaceSwitch: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.kards) private var k

    var body: some View {
        HStack(spacing: 2) {
            ForEach([WorkspaceScope.all, .pro, .perso]) { scope in
                let isSelected = container.activeWorkspace == scope
                Button {
                    guard !isSelected else { return }
                    Haptics.selection()
                    KardsMotion.animate(KardsMotion.quick) { container.activeWorkspace = scope }
                } label: {
                    Text(scope.shortLabel)
                        .font(.footnote.weight(isSelected ? .semibold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .foregroundStyle(isSelected ? KardsTokens.onAccentColor(for: scope) : k.textMuted)
                        .padding(.horizontal, KardsMetrics.s2)
                        .frame(minWidth: KardsMetrics.minTapTarget, minHeight: Self.segmentHeight)
                        .background(isSelected ? k.accent(scope) : Color.clear, in: Capsule())
                        .padding(.vertical, Self.hitOutset)
                        .frame(minWidth: KardsMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Univers \(scope.shortLabel)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.horizontal, Self.inset)
        .layoutPriority(1)
        .background {
            Capsule()
                .fill(k.surfaceRaised)
                .padding(.vertical, Self.hitOutset - Self.inset)
        }
    }

    private static let segmentHeight: CGFloat = 32
    private static let inset: CGFloat = 3
    private static let hitOutset = (KardsMetrics.minTapTarget - segmentHeight) / 2
}

// MARK: - Inputs

/// Text field with an optional leading icon and a clear button.
struct KardsField: View {
    let placeholder: String
    @Binding var text: String
    var icon: String? = nil
    var isSecure: Bool = false
    @FocusState private var isFocused: Bool
    @Environment(\.kards) private var k

    var body: some View {
        HStack(spacing: KardsMetrics.s2) {
            if let icon {
                Image(systemName: icon)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(k.textMuted)
            }
            Group {
                if isSecure {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text, prompt: Text(placeholder).foregroundColor(k.textMuted))
                }
            }
            .font(.body)
            .foregroundStyle(k.text)
            .accessibilityLabel(placeholder)
            .focused($isFocused)

            if !text.isEmpty {
                Button {
                    text = ""
                    Haptics.selection()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(k.textFaint)
                        .frame(width: KardsMetrics.minTapTarget, height: KardsMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.trailing, -(KardsMetrics.minTapTarget - 32) / 2)
                .accessibilityLabel("Effacer")
            }
        }
        .padding(.horizontal, KardsMetrics.s3)
        .frame(minHeight: KardsMetrics.touch)
        .background(k.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous)
                .strokeBorder(isFocused ? KardsTokens.accent() : k.line, lineWidth: isFocused ? 1.5 : 1)
        )
        .kardsAnimation(KardsMotion.quick, value: isFocused)
    }
}

/// Search field for root screens.
struct KardsSearchField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        KardsField(placeholder: placeholder, text: $text, icon: "magnifyingglass")
            .submitLabel(.search)
            .autocorrectionDisabled()
            .accessibilityAddTraits(.isSearchField)
    }
}
