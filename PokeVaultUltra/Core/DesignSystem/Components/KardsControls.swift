import SwiftUI

// MARK: - Buttons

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

// MARK: - Segmented control

/// Segmented selector with a sliding thumb.
struct KardsSegmented<Item: Hashable & Identifiable>: View {
    let items: [Item]
    @Binding var selection: Item
    let title: (Item) -> String
    @Namespace private var thumb
    @Environment(\.kards) private var k

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                let isSelected = selection == item
                Button {
                    guard !isSelected else { return }
                    Haptics.selection()
                    KardsMotion.animate(KardsMotion.snappy) { selection = item }
                } label: {
                    Text(title(item))
                        .kardsText(.callout)
                        .fontWeight(isSelected ? .semibold : .regular)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(isSelected ? k.text : k.textMuted)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(k.surfaceFloating)
                                    .overlay(Capsule().strokeBorder(k.line, lineWidth: 1))
                                    .matchedGeometryEffect(id: "thumb", in: thumb)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(k.surfaceRaised, in: Capsule())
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
                        .foregroundStyle(isSelected ? KardsTokens.onAccentColor(for: scope) : k.textMuted)
                        .padding(.horizontal, KardsMetrics.s3)
                        .frame(minHeight: 32)
                        .background(isSelected ? k.accent(scope) : Color.clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Univers \(scope.shortLabel)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(k.surfaceRaised, in: Capsule())
    }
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
                    TextField(placeholder, text: $text)
                }
            }
            .font(.body)
            .foregroundStyle(k.text)
            .focused($isFocused)

            if !text.isEmpty {
                Button {
                    text = ""
                    Haptics.selection()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(k.textFaint)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Effacer")
            }
        }
        .padding(.horizontal, KardsMetrics.s3)
        .frame(minHeight: KardsMetrics.touch)
        .background(k.surfaceRaised, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous)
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

/// Numeric keypad to type a price, with quick amounts.
struct KardsAmountPad: View {
    @Binding var amountText: String
    var confirmTitle: String = "Enregistrer"
    var accent: Color = KardsTokens.accent()
    var onConfirm: () -> Void
    @Environment(\.kards) private var k

    private let keys = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], [",", "0", "⌫"]]
    private let quickAdds = [1.0, 5.0, 10.0, 20.0]

    var body: some View {
        VStack(spacing: KardsMetrics.s2) {
            HStack(spacing: KardsMetrics.s2) {
                ForEach(quickAdds, id: \.self) { delta in
                    Button("+\(Int(delta)) €") {
                        let current = Double(amountText.replacingOccurrences(of: ",", with: ".")) ?? 0
                        amountText = String(format: "%.2f", current + delta).replacingOccurrences(of: ".", with: ",")
                        Haptics.selection()
                    }
                    .font(.footnote.weight(.semibold).monospacedDigit())
                    .foregroundStyle(k.text)
                    .frame(maxWidth: .infinity, minHeight: KardsMetrics.buttonCompact)
                    .background(k.surfaceRaised, in: Capsule())
                    .accessibilityLabel("Ajouter \(Int(delta)) euros")
                }
            }
            ForEach(keys, id: \.self) { row in
                HStack(spacing: KardsMetrics.s2) {
                    ForEach(row, id: \.self) { key in
                        Button {
                            Haptics.selection()
                            press(key)
                        } label: {
                            Text(key)
                                .font(.system(.title2, design: .rounded).weight(.semibold).monospacedDigit())
                                .foregroundStyle(k.text)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(k.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous)
                                        .strokeBorder(k.line, lineWidth: 1)
                                )
                        }
                        .buttonStyle(KardsPressStyle())
                        .accessibilityLabel(key == "⌫" ? "Effacer" : (key == "," ? "Virgule" : key))
                    }
                }
            }
            Button {
                Haptics.success()
                onConfirm()
            } label: {
                Text(confirmTitle)
                    .kardsText(.bodyStrong)
                    .foregroundStyle(KardsTokens.onAccent)
                    .frame(maxWidth: .infinity, minHeight: KardsMetrics.buttonPrimary)
                    .background(accent, in: Capsule())
            }
            .buttonStyle(KardsPressStyle())
        }
    }

    private func press(_ key: String) {
        if key == "⌫" {
            if !amountText.isEmpty { amountText.removeLast() }
        } else if key == "," {
            if !amountText.contains(",") { amountText.append(amountText.isEmpty ? "0," : ",") }
        } else {
            amountText.append(key)
        }
    }
}

/// Quantity stepper with large targets.
struct KardsStepper: View {
    @Binding var value: Int
    var range: ClosedRange<Int> = 0...999
    @Environment(\.kards) private var k

    var body: some View {
        HStack(spacing: KardsMetrics.s2) {
            stepButton("minus", label: "Diminuer", enabled: value > range.lowerBound) { value -= 1 }
            Text("\(value)")
                .kardsText(.amountM)
                .foregroundStyle(k.text)
                .frame(minWidth: 44)
                .contentTransition(.numericText())
            stepButton("plus", label: "Augmenter", enabled: value < range.upperBound) { value += 1 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Quantité")
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if value < range.upperBound { value += 1 }
            case .decrement: if value > range.lowerBound { value -= 1 }
            @unknown default: break
            }
        }
    }

    private func stepButton(_ icon: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.selection()
            KardsMotion.animate(KardsMotion.quick, action)
        } label: {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(enabled ? k.text : k.textFaint)
                .frame(width: KardsMetrics.touch, height: KardsMetrics.touch)
                .background(k.surfaceRaised, in: Circle())
        }
        .buttonStyle(KardsPressStyle())
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// Settings row with a switch and an explanation.
struct KardsToggleRow: View {
    let title: String
    var detail: String? = nil
    var icon: String? = nil
    @Binding var isOn: Bool
    @Environment(\.kards) private var k

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: KardsMetrics.s3) {
                if let icon {
                    Image(systemName: icon)
                        .font(.body.weight(.medium))
                        .foregroundStyle(k.textMuted)
                        .frame(width: 28)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).kardsText(.body).foregroundStyle(k.text)
                    if let detail {
                        Text(detail).kardsText(.caption).foregroundStyle(k.textMuted)
                    }
                }
            }
        }
        .tint(KardsTokens.accent())
        .frame(minHeight: KardsMetrics.rowHeight)
    }
}

/// Compact filled button style for inline actions.
struct KardsProminentStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.semibold))
            .foregroundStyle(KardsTokens.onAccent)
            .padding(.horizontal, KardsMetrics.s4)
            .frame(minHeight: KardsMetrics.touch)
            .background(KardsTokens.accent(), in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .kardsAnimation(KardsMotion.instant, value: configuration.isPressed)
    }
}

/// Compact neutral button style for secondary inline actions.
struct KardsQuietStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.semibold))
            .foregroundStyle(KardsTokens.text)
            .padding(.horizontal, KardsMetrics.s4)
            .frame(minHeight: KardsMetrics.touch)
            .background(KardsTokens.surfaceElevated, in: Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .kardsAnimation(KardsMotion.instant, value: configuration.isPressed)
    }
}
