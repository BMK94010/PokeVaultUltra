import SwiftUI

// MARK: - PokéVault Ultra v8.0 Liquid OLED Design System (Zero White Inputs · 120Hz Physics · PRO/PERSO Glow)

enum PVLiquidTokens {
    // 4-Layer True OLED Palette
    static let bgLayer0 = Color(red: 0.020, green: 0.027, blue: 0.047) // #05070C
    static let bgLayer1 = Color(red: 0.051, green: 0.067, blue: 0.110) // #0D111C
    static let bgLayer2 = Color(red: 0.086, green: 0.110, blue: 0.180) // #161C2E

    // Workspace-Aware Accents (PRO = Gold FinTech, PERSO = Violet Gallery)
    static let proAccent = Color(red: 0.96, green: 0.72, blue: 0.23)
    static let persoAccent = Color(red: 0.56, green: 0.36, blue: 0.98)

    // 120 Hz ProMotion Spring Curves
    static let spatialSpring = Animation.spring(response: 0.28, dampingFraction: 0.84)
    static let microSpring = Animation.spring(response: 0.20, dampingFraction: 0.88)
    static let cardFlipSpring = Animation.spring(response: 0.36, dampingFraction: 0.78)

    static var zenithBorder: LinearGradient {
        LinearGradient(
            colors: [Color.white.opacity(0.14), Color.white.opacity(0.02)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    static func accent(for workspace: WorkspaceScope) -> Color {
        switch workspace {
        case .pro: return proAccent
        case .perso: return persoAccent
        case .all: return PVTheme.accentPrimary
        }
    }
}

struct PVLiquidSurfaceModifier: ViewModifier {
    var cornerRadius: CGFloat = 18
    var padding: CGFloat = 14
    var accentGlow: Color? = nil

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(PVLiquidTokens.bgLayer1, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        accentGlow.map {
                            LinearGradient(
                                colors: [$0.opacity(0.55), $0.opacity(0.08)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        } ?? PVLiquidTokens.zenithBorder,
                        lineWidth: 1
                    )
            )
    }
}

extension View {
    func pvLiquidSurface(cornerRadius: CGFloat = 18, padding: CGFloat = 14, accentGlow: Color? = nil) -> some View {
        modifier(PVLiquidSurfaceModifier(cornerRadius: cornerRadius, padding: padding, accentGlow: accentGlow))
    }
}

// MARK: - Dark OLED Glass Input (Replaces stark white .roundedBorder TextFields)

struct PVGlassInput: View {
    let placeholder: String
    @Binding var text: String
    var icon: String? = nil
    var isSecure: Bool = false

    var body: some View {
        HStack(spacing: 8) {
            if let icon {
                Image(systemName: icon)
                    .font(.caption.bold())
                    .foregroundStyle(PVTheme.textSecondary)
            }
            if isSecure {
                SecureField(placeholder, text: $text)
                    .font(.subheadline)
                    .foregroundStyle(PVTheme.textPrimary)
            } else {
                TextField(placeholder, text: $text)
                    .font(.subheadline)
                    .foregroundStyle(PVTheme.textPrimary)
            }
            if !text.isEmpty {
                Button {
                    text = ""
                    Haptics.selection()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(PVTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(PVLiquidTokens.bgLayer2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(PVLiquidTokens.zenithBorder, lineWidth: 1)
        )
    }
}

// MARK: - Animated Numeric Counter

struct PVNumericText: View {
    let value: String
    var font: Font = .headline.bold()
    var color: Color = PVTheme.textPrimary

    var body: some View {
        Text(value)
            .font(font.monospacedDigit())
            .foregroundStyle(color)
            .contentTransition(.numericText())
    }
}

// MARK: - Integrated FinTech OLED Keypad

struct PVFintechKeypad: View {
    @Binding var amountText: String
    var confirmTitle: String = "Valider"
    var accent: Color = PVLiquidTokens.proAccent
    var onConfirm: () -> Void

    private let keys = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], [",", "0", "⌫"]]
    private let quickAdds = [1.0, 5.0, 10.0, 20.0]

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(quickAdds, id: \.self) { delta in
                    Button("+\(Int(delta)) €") {
                        let current = Double(amountText.replacingOccurrences(of: ",", with: ".")) ?? 0
                        amountText = String(format: "%.2f", current + delta).replacingOccurrences(of: ".", with: ",")
                        Haptics.selection()
                    }
                    .font(.caption.bold().monospacedDigit())
                    .foregroundStyle(PVTheme.textPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(PVLiquidTokens.bgLayer2, in: Capsule())
                }
            }
            ForEach(keys, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.self) { key in
                        Button {
                            Haptics.selection()
                            if key == "⌫" {
                                if !amountText.isEmpty { amountText.removeLast() }
                            } else if key == "," {
                                if !amountText.contains(",") { amountText.append(amountText.isEmpty ? "0," : ",") }
                            } else {
                                amountText.append(key)
                            }
                        } label: {
                            Text(key)
                                .font(.title3.weight(.semibold).monospacedDigit())
                                .foregroundStyle(PVTheme.textPrimary)
                                .frame(maxWidth: .infinity, minHeight: 46)
                                .background(PVLiquidTokens.bgLayer1, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(PVLiquidTokens.zenithBorder, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Button {
                Haptics.success()
                onConfirm()
            } label: {
                Text(confirmTitle)
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(accent, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }
}
