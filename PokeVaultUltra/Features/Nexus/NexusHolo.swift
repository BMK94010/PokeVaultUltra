import SwiftUI
import CoreMotion
import Observation

/// Shared device tilt (−1…1) driving the holo cards. Silent when Reduce Motion is on.
@Observable
final class NexusTilt {
    static let shared = NexusTilt()
    private(set) var x: Double = 0
    private(set) var y: Double = 0
    private let manager = CMMotionManager()
    private var users = 0

    func start() {
        users += 1
        guard users == 1, manager.isDeviceMotionAvailable, !KardsMotion.reduceMotion else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let gravity = motion?.gravity else { return }
            self.x = max(-1, min(1, gravity.x * 1.6))
            self.y = max(-1, min(1, (gravity.y + 0.55) * 1.6))
        }
    }

    func stop() {
        users = max(0, users - 1)
        guard users == 0 else { return }
        manager.stopDeviceMotionUpdates()
        x = 0
        y = 0
    }
}

/// A card that catches the light: tilt parallax, rainbow foil and a moving specular highlight.
struct NexusHoloCard: View {
    let item: StockItem
    var cornerScale: CGFloat = 1
    var intensity: Double = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let tilt = NexusTilt.shared

    var body: some View {
        GeometryReader { geo in
            let radius = KardsMetrics.cardCorner(width: geo.size.width) * cornerScale
            let tx = reduceMotion || intensity == 0 ? 0 : tilt.x * intensity
            let ty = reduceMotion || intensity == 0 ? 0 : tilt.y * intensity
            ZStack {
                AsyncCachedImage(urlString: item.imageURLString, localFilename: VaultPhotoGalleryStore.shared.primaryPhoto(for: item), fallbackText: "",
                                 maxPointSize: max(geo.size.width, geo.size.height, 1))
                if NexusHoloCard.isShiny(item) {
                    foil(tx: tx, ty: ty)
                        .blendMode(.colorDodge)
                        .opacity(0.38 + abs(tx) * 0.25)
                }
                RadialGradient(
                    colors: [Color.white.opacity(0.42), Color.white.opacity(0)],
                    center: UnitPoint(x: 0.5 + tx * 0.6, y: 0.4 - ty * 0.6),
                    startRadius: 0,
                    endRadius: geo.size.width * 0.9
                )
                .blendMode(.softLight)
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
            )
            .rotation3DEffect(.degrees(tx * 9), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
            .rotation3DEffect(.degrees(-ty * 7), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
            .shadow(color: .black.opacity(0.45), radius: 10, x: -tx * 6, y: 8 + ty * 4)
        }
        .aspectRatio(KardsMetrics.cardRatio, contentMode: .fit)
        .onAppear { if intensity != 0 { tilt.start() } }
        .onDisappear { if intensity != 0 { tilt.stop() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.name)
    }

    private func foil(tx: Double, ty: Double) -> some View {
        LinearGradient(
            colors: [KardsTokens.info, KardsTokens.studio, KardsTokens.loss, KardsTokens.warning, KardsTokens.gain, KardsTokens.info],
            startPoint: UnitPoint(x: -0.2 + tx * 0.5, y: 0 - ty * 0.3),
            endPoint: UnitPoint(x: 1.2 + tx * 0.5, y: 1 - ty * 0.3)
        )
    }

    /// Foil only on what really shines: rares, holos, graded slabs and sealed products.
    static func isShiny(_ item: StockItem) -> Bool {
        if item.itemType != .singleCard { return true }
        let r = (item.rarity ?? "").lowercased()
        return ["holo", "rare", "ex", "gx", "vmax", "vstar", "illustration", "secret", "ultra", "gold", "sar", "ar", "ur", "sr", "chr"]
            .contains { r.contains($0) } || item.variant != .normal
    }
}

/// Signed euro and percent helpers shared by the Nexus screens.
enum NexusFormat {
    static func signedEUR(_ value: Double) -> String {
        (value >= 0 ? "+" : "−") + abs(value).formattedEUR()
    }

    static func signedPercent(_ value: Double) -> String {
        String(format: "%@%.1f %%", value >= 0 ? "+" : "−", abs(value)).replacingOccurrences(of: ".", with: ",")
    }

    static func tint(_ value: Double) -> Color { value >= 0 ? KardsTokens.gain : KardsTokens.loss }
}
