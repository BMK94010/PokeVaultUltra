import SwiftUI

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
                    Button {
                        let current = Double(amountText.replacingOccurrences(of: ",", with: ".")) ?? 0
                        amountText = String(format: "%.2f", current + delta).replacingOccurrences(of: ".", with: ",")
                        Haptics.selection()
                    } label: {
                        Text("+\(Int(delta)) €")
                            .font(.footnote.weight(.semibold).monospacedDigit())
                            .foregroundStyle(k.text)
                            .frame(maxWidth: .infinity, minHeight: KardsMetrics.buttonCompact)
                            .background(k.surfaceRaised, in: Capsule())
                            .frame(minHeight: KardsMetrics.minTapTarget)
                            .contentShape(Rectangle())
                    }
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
