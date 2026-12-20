import SwiftUI

struct ProgressBanner: View {
    let title: String
    let progress: Double
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                ProgressView()
                    .scaleEffect(0.8)
                    .tint(KardsTokens.accent())
                Text(title)
                    .font(KardsFont.caption)
                    .foregroundStyle(KardsTokens.text)
                Spacer()
                Text(detail)
                    .font(KardsFont.micro)
                    .foregroundStyle(KardsTokens.textSecondary)
            }
            ProgressView(value: min(max(progress, 0), 1))
                .tint(KardsTokens.accent())
        }
        .padding(12)
        .background(KardsTokens.surface)
        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous)
                .stroke(KardsTokens.accent().opacity(0.4), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}
