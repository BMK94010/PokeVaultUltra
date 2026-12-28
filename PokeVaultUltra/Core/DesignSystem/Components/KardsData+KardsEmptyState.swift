import SwiftUI

/// Empty state: the same stack of three card outlines everywhere, a serif title, one sentence, one action.
struct KardsEmptyState: View {
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil
    @Environment(\.kards) private var k

    var body: some View {
        VStack(spacing: KardsMetrics.s4) {
            ZStack {
                ForEach(0..<3, id: \.self) { index in
                    RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous)
                        .fill(index == 2 ? KardsTokens.accent().opacity(0.17) : k.surface)
                        .overlay {
                            if index == 2 {
                                Image(systemName: "sparkles").kardsText(.title1).foregroundStyle(KardsTokens.accent())
                            }
                        }
                        .overlay(RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous).strokeBorder(k.lineStrong, lineWidth: 1))
                        .frame(width: 56, height: 78)
                        .rotationEffect(.degrees(Double(index - 1) * 10))
                        .offset(x: CGFloat(index - 1) * 18, y: index == 1 ? -4 : 2)
                }
            }
            .frame(height: 96)
            .accessibilityHidden(true)

            VStack(spacing: KardsMetrics.s2) {
                Text(title)
                    .kardsText(.title2)
                    .foregroundStyle(k.text)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(message)
                    .kardsText(.callout)
                    .foregroundStyle(k.textMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)

            if let actionTitle, let action {
                KardsButton(actionTitle, kind: .secondary, compact: true, action: action)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, KardsMetrics.s4)
        .padding(.horizontal, KardsMetrics.s5)
    }
}

/// Loading placeholder with a slow light sweep. The sweep stops with "Reduce Motion".
struct KardsSkeleton: View {
    @State private var phase: CGFloat = -1
    @Environment(\.kards) private var k

    var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            k.surfaceRaised
                .overlay(
                    LinearGradient(colors: [.clear, k.lineStrong, .clear], startPoint: .leading, endPoint: .trailing)
                        .frame(width: width * 0.7)
                        .offset(x: phase * width * 1.4)
                )
                .clipped()
                .onAppear {
                    guard !KardsMotion.reduceMotion else { return }
                    KardsMotion.animate(.linear(duration: 1.4).repeatForever(autoreverses: false)) { phase = 1 }
                }
        }
        .accessibilityHidden(true)
    }
}
