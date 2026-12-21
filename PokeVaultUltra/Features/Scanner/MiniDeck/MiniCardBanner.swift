import SwiftUI

// MARK: - 84pt Compact Mini-Deck Card Banner (Instant Local Thumb + Auto-Add Ring + Gold Border >= 100€)

struct MiniCardBanner: View {
    let card: ScannedCardResult
    let dragOffset: CGSize
    let autoAddProgress: CGFloat
    let onQuickAccept: () -> Void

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
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(card.language.uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.18), in: Capsule())
                }

                Text("\(card.setName) • \(card.number)")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(String(format: "%.2f €", card.priceEur))
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(card.isHighValue ? Color.black : Color.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(card.isHighValue ? Color.yellow : Color.green.opacity(0.85))
                        )

                    Text(card.gradingEstimate ?? "\(Int(card.confidence * 100))%")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.indigo.opacity(0.75), in: Capsule())
                }
            }

            Spacer(minLength: 4)

            // 1-thumb quick accept button with optional circular 2.0s Auto-Add progress ring
            Button(action: onQuickAccept) {
                ZStack {
                    Circle()
                        .fill(Color.green.opacity(0.24))
                        .frame(width: 40, height: 40)

                    if autoAddProgress > 0 {
                        Circle()
                            .trim(from: 0, to: autoAddProgress)
                            .stroke(Color.green, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .frame(width: 40, height: 40)
                    }

                    Image(systemName: "checkmark")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.green)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Valider \(card.name)")
        }
        .padding(.horizontal, 10)
        .frame(height: 84)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.black.opacity(0.45))
                )
        )
        .overlay(alignment: .leading) {
            if swipeRightGlow > 0 {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.green.opacity(swipeRightGlow), lineWidth: 2.5)
            } else if swipeLeftGlow > 0 {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder((isDeepRequeue ? Color.orange : Color.red).opacity(swipeLeftGlow), lineWidth: 2.5)
            } else {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(card.isHighValue ? Color.yellow.opacity(0.85) : Color.white.opacity(0.18), lineWidth: card.isHighValue ? 1.5 : 1)
            }
        }
        .overlay(alignment: .trailing) {
            if swipeLeftGlow > 0.35 {
                Label(isDeepRequeue ? "Re-scan" : "Ignorer", systemImage: isDeepRequeue ? "arrow.clockwise.circle.fill" : "xmark.circle.fill")
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(isDeepRequeue ? Color.orange : Color.red, in: Capsule())
                    .padding(.trailing, 12)
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
    }

    @ViewBuilder
    private var thumbnailView: some View {
        ZStack {
            if let localPath = card.localThumbnailPath, let uiImg = UIImage(contentsOfFile: localPath) {
                Image(uiImage: uiImg)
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
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(card.isHighValue ? Color.yellow : Color.white.opacity(0.25), lineWidth: card.isHighValue ? 1.5 : 0.8)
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
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().fill(Color.black.opacity(0.45)))
        .overlay(Capsule().strokeBorder(Color.indigo.opacity(0.6), lineWidth: 1))
    }
}
