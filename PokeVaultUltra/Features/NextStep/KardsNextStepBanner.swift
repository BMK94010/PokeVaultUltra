import SwiftUI

/// Bottom banner shown after a finished step: one proposal, one button, swipe down to close.
struct KardsNextStepBanner: View {
    let suggestion: KardsNextStepSuggestion
    let onRun: () -> Void
    let onDismiss: () -> Void
    @Environment(\.kards) private var k

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s1) {
            Label("\(suggestion.done) · étape suivante", systemImage: "checkmark.circle.fill")
                .font(KardsFont.caption).foregroundStyle(KardsTokens.gain)
                .lineLimit(1).minimumScaleFactor(0.8)
            HStack(spacing: KardsMetrics.s1) {
                KardsButton(suggestion.title, icon: suggestion.icon, compact: true, action: onRun)
                    .accessibilityHint("Étape suivante proposée")
                Button(action: onDismiss) {
                    Image(systemName: "xmark").font(.footnote.weight(.bold)).foregroundStyle(k.textMuted)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Fermer la proposition")
            }
        }
        .padding(.leading, KardsMetrics.s4)
        .padding(.vertical, KardsMetrics.s2)
        .kardsCard(padding: 0, radius: 22)
        .padding(.horizontal, KardsMetrics.s4)
        .gesture(DragGesture(minimumDistance: 12).onEnded { if $0.translation.height > 12 { onDismiss() } })
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Permanent line of a detail screen: five dots plus the current stage written in full.
struct KardsStageLine: View {
    let stage: KardsItemStage
    @Environment(\.kards) private var k

    var body: some View {
        HStack(spacing: KardsMetrics.s3) {
            HStack(spacing: 5) {
                ForEach(KardsItemStage.allCases, id: \.self) { step in
                    Capsule()
                        .fill(step.rawValue <= stage.rawValue ? KardsTokens.accent() : k.textMuted.opacity(0.3))
                        .frame(width: step == stage ? 18 : 8, height: 8)
                }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Étape \(stage.rawValue + 1) sur \(KardsItemStage.allCases.count) · \(stage.label)")
                    .font(KardsFont.caption.bold()).foregroundStyle(KardsTokens.text)
                if let next = stage.nextLabel {
                    Text("Ensuite : \(next)").font(KardsFont.micro).foregroundStyle(k.textMuted)
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}
