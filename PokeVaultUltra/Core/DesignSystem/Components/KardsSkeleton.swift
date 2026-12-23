import SwiftUI

/// Loading placeholder with a slow light sweep. Respects "Reduce Motion".
struct KardsSkeleton: View {
    var cornerRadius: CGFloat = KardsMetrics.rS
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
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Skeleton preset for a metric / KPI card.
struct KardsMetricSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            KardsSkeleton(cornerRadius: 6).frame(width: 72, height: 12)
            KardsSkeleton(cornerRadius: 8).frame(width: 110, height: 26)
            KardsSkeleton(cornerRadius: 6).frame(width: 60, height: 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kardsCard(padding: KardsMetrics.s4)
    }
}

/// Skeleton preset for a list row (card thumbnail + 2 text lines + trailing price).
struct KardsListRowSkeleton: View {
    var body: some View {
        HStack(spacing: KardsMetrics.s3) {
            KardsSkeleton(cornerRadius: 6)
                .frame(width: 40, height: 56)
            VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                KardsSkeleton(cornerRadius: 6).frame(height: 14)
                KardsSkeleton(cornerRadius: 6).frame(width: 120, height: 12)
            }
            Spacer(minLength: KardsMetrics.s2)
            KardsSkeleton(cornerRadius: 6).frame(width: 56, height: 16)
        }
        .frame(minHeight: KardsMetrics.rowHeight)
    }
}

/// Skeleton preset for a Pokémon card grid item (63:88 aspect ratio).
struct KardsCardSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            KardsSkeleton(cornerRadius: KardsMetrics.rS)
                .aspectRatio(KardsMetrics.cardRatio, contentMode: .fit)
            KardsSkeleton(cornerRadius: 6).frame(height: 14)
            KardsSkeleton(cornerRadius: 6).frame(width: 64, height: 12)
        }
    }
}

/// Skeleton grid for Stock / Catalog loading states.
struct KardsGridSkeleton: View {
    var columns: Int = 2
    var count: Int = 6

    var body: some View {
        let gridColumns = Array(repeating: GridItem(.flexible(), spacing: KardsMetrics.s3), count: max(1, columns))
        LazyVGrid(columns: gridColumns, spacing: KardsMetrics.s4) {
            ForEach(0..<count, id: \.self) { _ in
                KardsCardSkeleton()
            }
        }
        .accessibilityLabel("Chargement en cours")
    }
}
