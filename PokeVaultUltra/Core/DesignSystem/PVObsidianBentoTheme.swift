import SwiftUI

// MARK: - v10.0 Executive Apple-Pro / Swiss FinTech Design System (Clean · Accessible · Interactive)

enum PVObsidian {
    // Legacy names kept for the existing screens; the values come from the active KARDS surface.
    static var canvas: Color { KardsTokens.canvas }
    static var card: Color { KardsTokens.surface }
    static var cardElevated: Color { KardsTokens.surfaceElevated }
    static var hairline: Color { KardsTokens.hairline }

    static var proLime: Color { KardsTokens.accent(.pro) }
    static var persoCyan: Color { KardsTokens.accent(.perso) }
    static var signalRed: Color { KardsTokens.loss }
    static var textPrimary: Color { KardsTokens.text }
    static var textMuted: Color { KardsTokens.textSecondary }

    static func accent(for workspace: WorkspaceScope) -> Color {
        KardsTokens.accent(workspace)
    }

    static func accentForeground(for workspace: WorkspaceScope) -> Color {
        KardsTokens.onAccent
    }
}

struct PVMicroLabel: View {
    let text: String
    var color: Color = PVObsidian.textMuted

    var body: some View {
        Text(text.uppercased())
            .kardsFont(11, weight: .semibold, design: .default)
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
                    .kardsFont(17, weight: .semibold)
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                Text(title)
                    .kardsFont(12.5, weight: .semibold)
                    .foregroundStyle(PVObsidian.textPrimary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
            .pvBento(radius: 18, padding: 13)
        }
        .buttonStyle(PVScaleButtonStyle())
    }
}
