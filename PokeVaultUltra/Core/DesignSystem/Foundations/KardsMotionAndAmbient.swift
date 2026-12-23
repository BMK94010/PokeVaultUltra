import SwiftUI
import UIKit

/// Named durations and springs. Every animation goes through here so "Reduce Motion" is always honored.
enum KardsMotion {
    static let instant = Animation.easeOut(duration: 0.12)
    static let quick = Animation.easeInOut(duration: 0.22)
    static let standard = Animation.spring(response: 0.38, dampingFraction: 0.86)
    static let expressive = Animation.spring(response: 0.55, dampingFraction: 0.78)
    static let slow = Animation.easeInOut(duration: 0.8)

    static let snappy = Animation.spring(response: 0.26, dampingFraction: 0.82)
    static let spatial = standard
    static let silky = Animation.spring(response: 0.58, dampingFraction: 0.90)

    static var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }

    static func resolved(_ animation: Animation?) -> Animation? {
        guard let animation else { return nil }
        return reduceMotion ? .easeInOut(duration: 0.15) : animation
    }

    @discardableResult
    static func animate<Result>(_ animation: Animation? = standard, _ body: () throws -> Result) rethrows -> Result {
        try withAnimation(resolved(animation), body)
    }
}

extension View {
    func kardsAnimation<V: Equatable>(_ animation: Animation?, value: V) -> some View {
        self.animation(KardsMotion.resolved(animation), value: value)
    }
}

extension AnyTransition {
    func kardsAnimation(_ animation: Animation?) -> AnyTransition {
        self.animation(KardsMotion.resolved(animation))
    }
}

extension Binding {
    func kardsAnimation(_ animation: Animation? = .default) -> Binding<Value> {
        self.animation(KardsMotion.resolved(animation))
    }
}

/// Background tint taken from a picture (card artwork, product photo).
enum KardsAmbient {
    private static let cache = NSCache<NSString, UIColor>()
    private static let none = UIColor.clear

    static func tint(from image: UIImage) -> Color? {
        guard let source = image.cgImage else { return nil }
        let side = 24
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let context = CGContext(
            data: &pixels, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))

        var red = 0.0, green = 0.0, blue = 0.0, weightSum = 0.0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[index]) / 255, g = Double(pixels[index + 1]) / 255, b = Double(pixels[index + 2]) / 255
            let high = max(r, g, b), low = min(r, g, b)
            let saturation = high == 0 ? 0 : (high - low) / high
            guard saturation > 0.25, high > 0.2 else { continue }
            red += r * saturation
            green += g * saturation
            blue += b * saturation
            weightSum += saturation
        }
        guard weightSum > Double(side * side) * 0.08 * 0.4 else { return nil }
        return Color(red: red / weightSum, green: green / weightSum, blue: blue / weightSum)
    }

    static func tint(urlString: String?, localFilename: String?) async -> Color? {
        let key = "\(urlString ?? "")|\(localFilename ?? "")" as NSString
        if let cached = cache.object(forKey: key) {
            return cached === none ? nil : Color(uiColor: cached)
        }
        var image = ImageCacheManager.shared.cachedImageSync(urlString: urlString, localFilename: localFilename)
        if image == nil, let localFilename, !localFilename.isEmpty {
            image = await ImageCacheManager.shared.loadLocalImage(filename: localFilename)
        }
        if image == nil, let urlString, !urlString.isEmpty {
            image = await ImageCacheManager.shared.image(for: urlString)
        }
        guard let image else { return nil }
        let color = await Task.detached(priority: .utility) { tint(from: image) }.value
        cache.setObject(color.map { UIColor($0) } ?? none, forKey: key)
        return color
    }
}

struct KardsAmbientBackground: View {
    let tint: Color?
    @Environment(\.kards) private var k

    var body: some View {
        ZStack {
            k.canvas
            if let tint {
                LinearGradient(
                    stops: [
                        .init(color: tint.opacity(k.isLight ? 0.14 : 0.26), location: 0),
                        .init(color: tint.opacity(0), location: 0.5)
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .kardsAnimation(KardsMotion.slow, value: tint)
    }
}
