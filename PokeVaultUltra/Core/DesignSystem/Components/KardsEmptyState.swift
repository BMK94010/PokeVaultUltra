import SwiftUI

/// Unified empty state across KARDS: card stack or optional icon, serif title, concise message, single CTA.
struct KardsEmptyState: View {
    let title: String
    let message: String
    var systemImage: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    @Environment(\.kards) private var k

    var body: some View {
        VStack(spacing: KardsMetrics.s4) {
            if let systemImage {
                KardsIconBadge(icon: systemImage, tint: KardsTokens.accent(), side: 56)
            } else {
                ZStack {
                    ForEach(0..<3, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(k.surface)
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(k.lineStrong, lineWidth: 1))
                            .frame(width: 56, height: 78)
                            .rotationEffect(.degrees(Double(index - 1) * 10))
                            .offset(x: CGFloat(index - 1) * 18, y: index == 1 ? -4 : 2)
                    }
                }
                .frame(height: 96)
                .accessibilityHidden(true)
            }

            VStack(spacing: KardsMetrics.s2) {
                Text(title)
                    .kardsText(.serifTitle)
                    .foregroundStyle(k.text)
                    .multilineTextAlignment(.center)
                Text(message)
                    .kardsText(.callout)
                    .foregroundStyle(k.textMuted)
                    .multilineTextAlignment(.center)
            }
            .accessibilityElement(children: .combine)

            if let actionTitle, let action {
                KardsButton(actionTitle, kind: .secondary, compact: true, action: action)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, KardsMetrics.s8)
        .padding(.horizontal, KardsMetrics.s5)
    }
}

/// Non-blocking inline error fallback with optional retry action.
struct KardsErrorFallback: View {
    let title: String
    let message: String
    var retryTitle: String = "Réessayer"
    var onRetry: (() -> Void)? = nil
    @Environment(\.kards) private var k

    var body: some View {
        VStack(spacing: KardsMetrics.s3) {
            KardsIconBadge(icon: "exclamationmark.triangle.fill", tint: k.loss, side: 48)
            VStack(spacing: KardsMetrics.s1) {
                Text(title)
                    .kardsText(.title3)
                    .foregroundStyle(k.text)
                    .multilineTextAlignment(.center)
                Text(message)
                    .kardsText(.callout)
                    .foregroundStyle(k.textMuted)
                    .multilineTextAlignment(.center)
            }
            .accessibilityElement(children: .combine)

            if let onRetry {
                KardsButton(retryTitle, icon: "arrow.clockwise", kind: .secondary, compact: true) {
                    Haptics.impact(.light)
                    onRetry()
                }
            }
        }
        .frame(maxWidth: .infinity)
        .kardsCard(tint: k.loss)
    }
}
