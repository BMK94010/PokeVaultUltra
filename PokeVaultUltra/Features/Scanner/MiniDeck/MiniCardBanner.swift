import SwiftUI

// MARK: - 84pt Compact Mini-Deck Card Banner (Instant Local Thumb + Auto-Add Ring + Gold Border >= 100€)

struct MiniCardBanner: View {
    let card: ScannedCardResult
    let dragOffset: CGSize
    let autoAddProgress: CGFloat
    let onQuickAccept: () -> Void

    @State private var localThumb: UIImage?

    private var swipeRightGlow: Double {
        dragOffset.width > 12 ? min(0.85, Double(dragOffset.width / 120.0)) : 0
    }

    private var isDeepRequeue: Bool {
        dragOffset.width <= -160
    }

    private var swipeLeftGlow: Double {
        dragOffset.width < -12 ? min(0.85, Double(abs(dragOffset.width) / 120.0)) : 0
    }

    var body: some View {
        HStack(spacing: 10) {
            thumbnailView

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(card.name)
                        .kardsFont(15, weight: .bold)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    let isJP = card.language.uppercased() == "JP"
                    Text(card.language.uppercased())
                        .kardsFont(10, weight: .bold, design: .rounded)
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(isJP ? KardsTokens.info : .white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background((isJP ? KardsTokens.info.opacity(0.22) : Color.white.opacity(0.16)), in: Capsule())
                }

                Text("\(card.setName) · \(card.number)")
                    .kardsFont(12, weight: .medium)
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(String(format: "%.2f €", card.priceEur))
                        .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(card.isHighValue ? KardsTokens.onAccentColor(for: .perso) : KardsTokens.onAccentColor(for: .pro))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(card.isHighValue ? KardsTokens.accent(.perso) : KardsTokens.gain)
                        )

                    Text(card.gradingEstimate ?? "\(Int(card.confidence * 100)) %")
                        .kardsFont(11, weight: .semibold, design: .rounded)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(KardsTokens.accent(.pro).opacity(0.32), in: Capsule())
                }
            }

            Spacer(minLength: 4)

            // 1-thumb quick accept button with optional circular 2.0s Auto-Add progress ring
            Button(action: onQuickAccept) {
                ZStack {
                    Circle()
                        .fill(KardsTokens.gain.opacity(0.20))
                        .frame(width: 42, height: 42)

                    if autoAddProgress > 0 {
                        Circle()
                            .trim(from: 0, to: autoAddProgress)
                            .stroke(KardsTokens.gain, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .frame(width: 42, height: 42)
                    }

                    Image(systemName: "checkmark")
                        .kardsFont(16, weight: .bold)
                        .foregroundStyle(KardsTokens.gain)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Valider \(card.name)")
        }
        .padding(.horizontal, 12)
        .frame(height: 86)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [KardsTokens.surface.opacity(0.88), KardsTokens.canvas.opacity(0.92)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
        )
        .overlay(alignment: .leading) {
            if swipeRightGlow > 0 {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(KardsTokens.gain.opacity(swipeRightGlow), lineWidth: 2.5)
            } else if swipeLeftGlow > 0 {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder((isDeepRequeue ? KardsTokens.warning : KardsTokens.loss).opacity(swipeLeftGlow), lineWidth: 2.5)
            } else {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: card.isHighValue
                                ? [KardsTokens.accent(.perso), KardsTokens.accent(.perso).opacity(0.35)]
                                : [Color.white.opacity(0.22), Color.white.opacity(0.06)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: card.isHighValue ? 1.5 : 1
                    )
            }
        }
        .shadow(color: .black.opacity(0.42), radius: 16, y: 8)
        .overlay(alignment: .trailing) {
            if swipeLeftGlow > 0.35 {
                Label(isDeepRequeue ? "Re-scan" : "Ignorer", systemImage: isDeepRequeue ? "arrow.clockwise.circle.fill" : "xmark.circle.fill")
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(isDeepRequeue ? KardsTokens.warning : KardsTokens.loss, in: Capsule())
                    .padding(.trailing, 12)
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
    }

    @ViewBuilder
    private var thumbnailView: some View {
        ZStack {
            if let localThumb {
                Image(uiImage: localThumb)
                    .resizable()
                    .scaledToFill()
            } else if let url = card.imageUrl {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        placeholderThumb
                    }
                }
            } else {
                placeholderThumb
            }
        }
        .frame(width: 52, height: 72)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .task(id: card.localThumbnailPath) {
            localThumb = nil
            guard let path = card.localThumbnailPath else { return }
            localThumb = await ImageCacheManager.shared.thumbnail(atPath: path, maxPixelSize: 240)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(card.isHighValue ? KardsTokens.warning : Color.white.opacity(0.25), lineWidth: card.isHighValue ? 1.5 : 0.8)
        )
    }

    private var placeholderThumb: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.white.opacity(0.12))
            .overlay(
                Image(systemName: "sparkles")
                    .foregroundStyle(.white.opacity(0.6))
            )
    }
}

struct StackedGhostCard: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(.ultraThinMaterial)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.black.opacity(0.55))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
            )
            .frame(height: 84)
    }
}

struct DevinAnalyzingPill: View {
    let pendingCount: Int

    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
                .tint(.white)
                .scaleEffect(0.8)
            Text("Devin analyse \(pendingCount) carte\(pendingCount > 1 ? "s" : "")…")
                .kardsFont(12, weight: .semibold)
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().fill(Color.black.opacity(0.45)))
        .overlay(Capsule().strokeBorder(KardsTokens.accent().opacity(0.6), lineWidth: 1))
    }
}
