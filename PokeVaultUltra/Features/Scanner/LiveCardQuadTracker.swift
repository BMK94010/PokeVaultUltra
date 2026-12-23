import SwiftUI
import Vision
import CoreVideo

// MARK: - Real-Time 4-Corner Pokémon Card Quad Tracker (VNDetectRectanglesRequest · v7.3)

struct TrackedCardQuad: Equatable, Sendable {
    var topLeft: CGPoint
    var topRight: CGPoint
    var bottomRight: CGPoint
    var bottomLeft: CGPoint
    var confidence: Float

    /// Smooth exponential interpolation between previous and new normalized quad corners.
    func interpolated(toward target: TrackedCardQuad, alpha: CGFloat = 0.38) -> TrackedCardQuad {
        func lerp(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * alpha, y: a.y + (b.y - a.y) * alpha)
        }
        return TrackedCardQuad(
            topLeft: lerp(topLeft, target.topLeft),
            topRight: lerp(topRight, target.topRight),
            bottomRight: lerp(bottomRight, target.bottomRight),
            bottomLeft: lerp(bottomLeft, target.bottomLeft),
            confidence: target.confidence
        )
    }
}

@MainActor
final class LiveCardQuadTracker: ObservableObject {
    @Published var trackedQuad: TrackedCardQuad? = nil

    private nonisolated(unsafe) var lastRunTime: CFTimeInterval = 0
    private nonisolated(unsafe) var isBusy = false
    private let queue = DispatchQueue(label: "com.pokevault.quadtracker", qos: .userInteractive)

    nonisolated func process(pixelBuffer: CVPixelBuffer) {
        let now = CACurrentMediaTime()
        guard !isBusy, (now - lastRunTime) >= 0.065 else { return } // ~15 Hz smooth tracking
        isBusy = true
        lastRunTime = now

        queue.async { [weak self] in
            defer { self?.isBusy = false }
            let req = VNDetectRectanglesRequest()
            req.maximumObservations = 1
            req.minimumConfidence = 0.55
            req.minimumAspectRatio = 0.50
            req.maximumAspectRatio = 0.88
            req.quadratureTolerance = 32
            req.minimumSize = 0.14

            let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .right, options: [:])
            try? handler.perform([req])

            if let obs = req.results?.first {
                // Convert Vision bottom-left normalized coords -> SwiftUI top-left normalized coords
                func toUI(_ p: CGPoint) -> CGPoint {
                    CGPoint(x: p.x, y: 1.0 - p.y)
                }
                let next = TrackedCardQuad(
                    topLeft: toUI(obs.topLeft),
                    topRight: toUI(obs.topRight),
                    bottomRight: toUI(obs.bottomRight),
                    bottomLeft: toUI(obs.bottomLeft),
                    confidence: obs.confidence
                )
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    if let current = self.trackedQuad {
                        self.trackedQuad = current.interpolated(toward: next, alpha: 0.40)
                    } else {
                        self.trackedQuad = next
                    }
                }
            } else {
                Task { @MainActor [weak self] in
                    self?.trackedQuad = nil
                }
            }
        }
    }
}

struct LiveCardQuadOverlay: View {
    let quad: TrackedCardQuad?
    let isLocked: Bool

    var body: some View {
        GeometryReader { geo in
            if let q = quad {
                let tl = CGPoint(x: q.topLeft.x * geo.size.width, y: q.topLeft.y * geo.size.height)
                let tr = CGPoint(x: q.topRight.x * geo.size.width, y: q.topRight.y * geo.size.height)
                let br = CGPoint(x: q.bottomRight.x * geo.size.width, y: q.bottomRight.y * geo.size.height)
                let bl = CGPoint(x: q.bottomLeft.x * geo.size.width, y: q.bottomLeft.y * geo.size.height)
                let strokeColor: Color = isLocked ? KardsTokens.gain : (q.confidence >= 0.6 ? KardsTokens.warning : KardsTokens.loss)

                ZStack {
                    Path { p in
                        p.move(to: tl)
                        p.addLine(to: tr)
                        p.addLine(to: br)
                        p.addLine(to: bl)
                        p.closeSubpath()
                    }
                    .fill(strokeColor.opacity(0.12))

                    Path { p in
                        p.move(to: tl)
                        p.addLine(to: tr)
                        p.addLine(to: br)
                        p.addLine(to: bl)
                        p.closeSubpath()
                    }
                    .stroke(strokeColor, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                    .shadow(color: strokeColor.opacity(0.8), radius: 10)

                    // Glowing corner dots
                    ForEach([tl, tr, br, bl].indices, id: \.self) { idx in
                        let pt = [tl, tr, br, bl][idx]
                        Circle()
                            .fill(strokeColor)
                            .frame(width: 10, height: 10)
                            .position(pt)
                    }
                }
                .kardsAnimation(.linear(duration: 0.06), value: q)
            } else {
                // Subtle ghost guide when no card is currently in camera view
                RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous)
                    .stroke(Color.white.opacity(0.32), style: StrokeStyle(lineWidth: 2, dash: [10, 8]))
                    .aspectRatio(KardsMetrics.cardRatio, contentMode: .fit)
                    .padding(.horizontal, 56)
                    .padding(.vertical, 134)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .allowsHitTesting(false)
    }
}
