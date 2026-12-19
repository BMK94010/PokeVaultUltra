import SwiftUI

// MARK: - v9.0 Obsidian Bento Design System (Pitch Black #000000 · Electric Lime PRO · Ice Cyan PERSO)

enum PVObsidian {
    static let canvas = Color.black
    static let card = Color(red: 0.055, green: 0.058, blue: 0.072)         // #0E0F12
    static let cardElevated = Color(red: 0.095, green: 0.100, blue: 0.120) // #18191F
    static let hairline = Color.white.opacity(0.09)

    // High-contrast editorial accents
    static let proLime = Color(red: 0.784, green: 1.000, blue: 0.000)      // #C8FF00
    static let persoCyan = Color(red: 0.220, green: 0.741, blue: 0.973)    // #38BDF8
    static let signalRed = Color(red: 1.000, green: 0.271, blue: 0.341)    // #FF4557
    static let textPrimary = Color.white
    static let textMuted = Color(white: 0.56)

    static func accent(for workspace: WorkspaceScope) -> Color {
        switch workspace {
        case .perso: return persoCyan
        case .pro, .all: return proLime
        }
    }

    static func accentForeground(for workspace: WorkspaceScope) -> Color {
        .black
    }
}

struct PVMicroLabel: View {
    let text: String
    var color: Color = PVObsidian.textMuted

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .tracking(1.3)
            .foregroundStyle(color)
    }
}

struct PVBentoModifier: ViewModifier {
    var radius: CGFloat = 24
    var padding: CGFloat = 16
    var borderTint: Color? = nil

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(PVObsidian.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(borderTint?.opacity(0.45) ?? PVObsidian.hairline, lineWidth: 1)
            )
    }
}

extension View {
    func pvBento(radius: CGFloat = 24, padding: CGFloat = 16, borderTint: Color? = nil) -> some View {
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
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(tint)
                    .frame(width: 34, height: 34)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                Text(title)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .pvBento(radius: 20, padding: 12)
        }
        .buttonStyle(PVScaleButtonStyle())
    }
}
