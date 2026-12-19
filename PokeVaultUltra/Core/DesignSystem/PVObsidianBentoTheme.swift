import SwiftUI

// MARK: - v10.0 Executive Apple-Pro / Swiss FinTech Design System (Clean · Accessible · Interactive)

enum PVObsidian {
    static let canvas = Color(red: 0.035, green: 0.043, blue: 0.063)         // #090B10 Deep Charcoal OLED
    static let card = Color(red: 0.071, green: 0.082, blue: 0.118)           // #12151E Elevated Slate
    static let cardElevated = Color(red: 0.102, green: 0.122, blue: 0.173)   // #1A1F2C Soft Slate
    static let hairline = Color.white.opacity(0.08)

    // Calm, high-contrast executive accents (zero garish neon)
    static let proLime = Color(red: 0.231, green: 0.510, blue: 0.965)        // #3B82F6 Executive Blue (PRO)
    static let persoCyan = Color(red: 0.063, green: 0.725, blue: 0.506)      // #10B981 Refined Emerald (PERSO)
    static let signalRed = Color(red: 0.937, green: 0.267, blue: 0.267)      // #EF4444 Clean Alert Red
    static let textPrimary = Color.white.opacity(0.95)
    static let textMuted = Color.white.opacity(0.58)

    static func accent(for workspace: WorkspaceScope) -> Color {
        switch workspace {
        case .perso: return persoCyan
        case .pro, .all: return proLime
        }
    }

    static func accentForeground(for workspace: WorkspaceScope) -> Color {
        .white
    }
}

struct PVMicroLabel: View {
    let text: String
    var color: Color = PVObsidian.textMuted

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .semibold, design: .default))
            .tracking(0.9)
            .foregroundStyle(color)
    }
}

struct PVBentoModifier: ViewModifier {
    var radius: CGFloat = 20
    var padding: CGFloat = 16
    var borderTint: Color? = nil

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(PVObsidian.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(borderTint?.opacity(0.35) ?? PVObsidian.hairline, lineWidth: 1)
            )
    }
}

extension View {
    func pvBento(radius: CGFloat = 20, padding: CGFloat = 16, borderTint: Color? = nil) -> some View {
        modifier(PVBentoModifier(radius: radius, padding: padding, borderTint: borderTint))
    }
}

struct PVBentoActionSquare: View {
    let title: String
    let icon: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(PVObsidian.textPrimary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
            .pvBento(radius: 18, padding: 13)
        }
        .buttonStyle(PVScaleButtonStyle())
    }
}
