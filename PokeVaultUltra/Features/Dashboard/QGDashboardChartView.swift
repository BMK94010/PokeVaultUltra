import SwiftUI

struct QGDashboardChartView: View {
    @Environment(\.kards) private var k
    let snapshots: [PriceSnapshot]
    let accent: Color
    let isBlurred: Bool
    @Binding var selectedTimeframe: ChartTimeframe
    @Binding var scrubbedIndex: Int?
    @Binding var compareMode: Bool
    @Binding var compareStart: Int?
    @Binding var compareEnd: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            interactiveScrubChart
                .frame(height: 148)
                .accessibilityLabel("Courbe de la valeur du stock")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: KardsMetrics.s2) {
                    ForEach(ChartTimeframe.allCases) { timeframe in
                        KardsChip(timeframe.rawValue, isSelected: selectedTimeframe == timeframe) {
                            KardsMotion.animate(KardsMotion.quick) {
                                selectedTimeframe = timeframe
                                scrubbedIndex = nil
                                compareStart = nil
                                compareEnd = nil
                            }
                        }
                    }
                    KardsChip("Comparer", icon: "arrow.left.and.right", isSelected: compareMode) {
                        compareMode.toggle()
                        compareStart = nil
                        compareEnd = nil
                    }
                }
                .padding(.horizontal, KardsMetrics.s5)
            }
            .padding(.horizontal, -KardsMetrics.s5)

            if compareMode {
                Text(comparisonText)
                    .kardsText(.callout)
                    .foregroundStyle(k.text)
            }
        }
    }

    private var interactiveScrubChart: some View {
        GeometryReader { geo in
            let points: [Double] = snapshots.map(\.valueEUR)
            let minV = points.min() ?? 0
            let maxV = max((points.max() ?? 1), minV + 1)

            ZStack {
                if points.count < 2 {
                    Text("La courbe apparaîtra après deux relevés de cotes.")
                        .kardsText(.callout)
                        .foregroundStyle(k.textMuted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if let a = compareStart, let b = compareEnd, points.count >= 2, max(a, b) < points.count {
                    let step = geo.size.width / CGFloat(points.count - 1)
                    Rectangle()
                        .fill(accent.opacity(0.14))
                        .frame(width: max(CGFloat(abs(b - a)) * step, 2), height: geo.size.height)
                        .position(x: CGFloat(a + b) / 2 * step, y: geo.size.height / 2)
                }
                areaPath(points: points, minV: minV, maxV: maxV, size: geo.size)
                    .fill(LinearGradient(colors: [accent.opacity(0.24), accent.opacity(0.0)], startPoint: .top, endPoint: .bottom))

                linePath(points: points, minV: minV, maxV: maxV, size: geo.size)
                    .stroke(accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

                if let idx = scrubbedIndex, idx >= 0, idx < points.count {
                    let x = geo.size.width * CGFloat(idx) / CGFloat(max(points.count - 1, 1))
                    let normY = (points[idx] - minV) / (maxV - minV)
                    let y = geo.size.height * (1.0 - CGFloat(normY) * 0.85 - 0.08)
                    Rectangle()
                        .fill(k.lineStrong)
                        .frame(width: 1, height: geo.size.height)
                        .position(x: x, y: geo.size.height / 2)
                    Circle()
                        .fill(accent)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(k.canvas, lineWidth: 2))
                        .position(x: x, y: y)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { val in
                        guard snapshots.count >= 2 else { return }
                        let ratio = min(max(val.location.x / max(geo.size.width, 1), 0), 1)
                        let nextIdx = Int(round(ratio * CGFloat(snapshots.count - 1)))
                        if compareMode {
                            let startRatio = min(max(val.startLocation.x / max(geo.size.width, 1), 0), 1)
                            compareStart = Int(round(startRatio * CGFloat(snapshots.count - 1)))
                            if nextIdx != compareEnd {
                                compareEnd = nextIdx
                                Haptics.selection()
                            }
                            return
                        }
                        if nextIdx != scrubbedIndex {
                            scrubbedIndex = nextIdx
                            Haptics.selection()
                        }
                    }
                    .onEnded { _ in
                        KardsMotion.animate(KardsMotion.snappy) { scrubbedIndex = nil }
                    }
            )
        }
    }

    private func areaPath(points: [Double], minV: Double, maxV: Double, size: CGSize) -> Path {
        Path { path in
            for (idx, v) in points.enumerated() {
                let x = size.width * CGFloat(idx) / CGFloat(max(points.count - 1, 1))
                let y = size.height * (1.0 - CGFloat((v - minV) / (maxV - minV)) * 0.85 - 0.08)
                if idx == 0 {
                    path.move(to: CGPoint(x: x, y: size.height))
                    path.addLine(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            }
            path.addLine(to: CGPoint(x: size.width, y: size.height))
            path.closeSubpath()
        }
    }

    private func linePath(points: [Double], minV: Double, maxV: Double, size: CGSize) -> Path {
        Path { path in
            for (idx, v) in points.enumerated() {
                let x = size.width * CGFloat(idx) / CGFloat(max(points.count - 1, 1))
                let y = size.height * (1.0 - CGFloat((v - minV) / (maxV - minV)) * 0.85 - 0.08)
                if idx == 0 { path.move(to: CGPoint(x: x, y: y)) }
                else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
        }
    }

    private var comparisonText: String {
        guard snapshots.count >= 2 else { return "Pas encore assez d'historique." }
        guard let a = compareStart, let b = compareEnd, a != b, max(a, b) < snapshots.count else {
            return "Glisse sur la courbe de la première date à la seconde."
        }
        if isBlurred { return "•••" }
        let first = snapshots[min(a, b)]
        let last = snapshots[max(a, b)]
        let delta = last.valueEUR - first.valueEUR
        let percent = first.valueEUR > 0 ? delta / first.valueEUR * 100 : 0
        let from = first.date.formatted(date: .abbreviated, time: .omitted)
        let to = last.date.formatted(date: .abbreviated, time: .omitted)
        return "\(from) → \(to) : \(String(format: "%+.0f €", delta)) (\(String(format: "%+.1f", percent)) %)"
    }
}
