import SwiftUI
import SceneKit
import UIKit

// MARK: - 3D sealed product showcase (SceneKit): free rotation, pinch zoom, physically based lighting.

enum Kards3DSceneFactory {
    /// Sealed product box with real-world proportions per product type.
    static func sealedScene(name: String, category: SealedCategory, tint: UIColor, background: UIColor, photo: UIImage?) -> SCNScene {
        let scene = baseScene(background: background)
        var size = dimensions(for: category)
        let geometry: SCNGeometry
        let face: UIImage
        var sideColor = tint.withAlphaComponent(1)
        if let photo, let packshot = analyse(photo) {
            // Mock-up built from the photo: the box takes the packaging's own proportions and dominant color.
            let aspect = min(max(packshot.image.size.width / packshot.image.size.height, 0.4), 2.2)
            size.width = size.height * aspect
            face = packshot.image
            sideColor = packshot.dominant
        } else {
            let faceSize = CGSize(width: 600, height: 600 * size.height / size.width)
            face = photo.map { fitted($0, in: faceSize) } ?? label(name: name, category: category, tint: tint, size: faceSize)
        }
        let side = material(contents: sideColor)
        side.roughness.contents = 0.35

        if category == .pokebox {
            // Tins: brushed metal, rounded edges.
            let box = SCNBox(width: size.width, height: size.height, length: size.depth, chamferRadius: 0.5)
            let front = material(contents: face)
            front.metalness.contents = 0.8
            front.roughness.contents = 0.3
            side.metalness.contents = 0.8
            box.materials = [front, side, front, side, side, side]
            geometry = box
        } else {
            let chamfer: CGFloat = (category == .booster || category == .blister) ? 0.02 : 0.08
            let box = SCNBox(width: size.width, height: size.height, length: size.depth, chamferRadius: chamfer)
            let front = material(contents: face)
            // Shrink-wrap sheen.
            front.roughness.contents = 0.18
            front.clearCoat.contents = 1.0
            front.clearCoatRoughness.contents = 0.08
            side.clearCoat.contents = 1.0
            box.materials = [front, side, front, side, side, side]
            geometry = box
        }

        let node = SCNNode(geometry: geometry)
        node.name = "subject"
        node.eulerAngles = SCNVector3(-0.12, 0.6, 0)
        scene.rootNode.addChildNode(node)
        let largest = max(size.width, size.height, size.depth)
        addCamera(to: scene, distance: Float(largest) * 2.6)
        return scene
    }

    /// Width × height × depth in centimetres.
    static func dimensions(for category: SealedCategory) -> (width: CGFloat, height: CGFloat, depth: CGFloat) {
        switch category {
        case .display: return (14.5, 12.5, 7.0)
        case .etb: return (17.0, 19.0, 9.5)
        case .coffret: return (33.0, 26.0, 6.0)
        case .bundle: return (9.5, 13.5, 4.0)
        case .booster: return (6.6, 11.6, 0.5)
        case .blister, .duopack: return (12.0, 21.0, 1.2)
        case .tripack: return (15.0, 23.0, 1.5)
        case .pokebox: return (15.0, 11.0, 6.0)
        case .other: return (12.0, 17.0, 4.0)
        }
    }

    // MARK: Scene helpers

    private static func baseScene(background: UIColor) -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = background

        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 900
        key.eulerAngles = SCNVector3(-0.9, 0.5, 0)
        scene.rootNode.addChildNode(key)

        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 420
        scene.rootNode.addChildNode(fill)

        let rim = SCNNode()
        rim.light = SCNLight()
        rim.light?.type = .omni
        rim.light?.intensity = 500
        rim.position = SCNVector3(-10, 6, 12)
        scene.rootNode.addChildNode(rim)
        return scene
    }

    private static func addCamera(to scene: SCNScene, distance: Float) {
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 38
        camera.camera?.zNear = 0.1
        camera.camera?.zFar = 400
        camera.position = SCNVector3(0, 0, distance)
        camera.name = "camera"
        scene.rootNode.addChildNode(camera)
    }

    private static func material(contents: Any) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = contents
        material.metalness.contents = 0.0
        material.roughness.contents = 0.5
        return material
    }

    // MARK: Textures

    /// Trims the white studio margins around a product shot and measures the packaging's average color.
    /// Returns nil when the photo has no usable subject (blank or fully white image).
    private static func analyse(_ photo: UIImage) -> (image: UIImage, dominant: UIColor)? {
        guard let source = photo.cgImage else { return nil }
        let side = 64
        var pixels = [UInt8](repeating: 255, count: side * side * 4)
        guard let context = CGContext(
            data: &pixels, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.setFillColor(UIColor.white.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        context.draw(source, in: CGRect(x: 0, y: 0, width: side, height: side))

        var minX = side, minY = side, maxX = -1, maxY = -1
        var red = 0, green = 0, blue = 0, count = 0
        for y in 0..<side {
            for x in 0..<side {
                let i = (y * side + x) * 4
                let r = Int(pixels[i]), g = Int(pixels[i + 1]), b = Int(pixels[i + 2])
                guard r < 238 || g < 238 || b < 238 else { continue }
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
                red += r; green += g; blue += b; count += 1
            }
        }
        guard count > side * side / 20, maxX > minX, maxY > minY else { return nil }

        // Bitmap rows are stored top to bottom, like CGImage cropping coordinates.
        let scaleX = CGFloat(source.width) / CGFloat(side)
        let scaleY = CGFloat(source.height) / CGFloat(side)
        let crop = CGRect(x: CGFloat(minX) * scaleX, y: CGFloat(minY) * scaleY,
                          width: CGFloat(maxX - minX + 1) * scaleX, height: CGFloat(maxY - minY + 1) * scaleY)
        guard let cropped = source.cropping(to: crop.integral) else { return nil }
        // Slightly darkened so the sides read as the shaded faces of the same packaging.
        let dominant = UIColor(red: CGFloat(red) / CGFloat(count) / 255 * 0.8,
                               green: CGFloat(green) / CGFloat(count) / 255 * 0.8,
                               blue: CGFloat(blue) / CGFloat(count) / 255 * 0.8, alpha: 1)
        return (UIImage(cgImage: cropped), dominant)
    }

    /// Product photo centred on a white panel with the face proportions (product shots have a white background).
    private static func fitted(_ photo: UIImage, in size: CGSize) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let scale = min(size.width / photo.size.width, size.height / photo.size.height)
            let drawn = CGSize(width: photo.size.width * scale, height: photo.size.height * scale)
            photo.draw(in: CGRect(x: (size.width - drawn.width) / 2, y: (size.height - drawn.height) / 2,
                                  width: drawn.width, height: drawn.height))
        }
    }

    private static func label(name: String, category: SealedCategory, tint: UIColor, size: CGSize) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let colors = [tint.cgColor, UIColor(white: 0.05, alpha: 1).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            }
            UIColor(white: 1, alpha: 0.22).setStroke()
            let frame = UIBezierPath(rect: CGRect(origin: .zero, size: size).insetBy(dx: 18, dy: 18))
            frame.lineWidth = 3
            frame.stroke()

            let style = NSMutableParagraphStyle()
            style.alignment = .center
            style.lineBreakMode = .byWordWrapping
            (category.label.uppercased() as NSString).draw(
                in: CGRect(x: 30, y: 44, width: size.width - 60, height: 50),
                withAttributes: [.font: UIFont.monospacedSystemFont(ofSize: 30, weight: .bold),
                                 .foregroundColor: UIColor(white: 1, alpha: 0.75),
                                 .kern: 6, .paragraphStyle: style])
            (name as NSString).draw(
                in: CGRect(x: 40, y: size.height * 0.34, width: size.width - 80, height: size.height * 0.45),
                withAttributes: [.font: UIFont.systemFont(ofSize: 52, weight: .heavy),
                                 .foregroundColor: UIColor.white, .paragraphStyle: style])
            ("KARDS" as NSString).draw(
                in: CGRect(x: 30, y: size.height - 86, width: size.width - 60, height: 44),
                withAttributes: [.font: UIFont.systemFont(ofSize: 28, weight: .black),
                                 .foregroundColor: UIColor(white: 1, alpha: 0.55),
                                 .kern: 10, .paragraphStyle: style])
        }
    }
}

/// SceneKit stage shared by cards and sealed boxes: drag to rotate, pinch to zoom, double tap to flip.
struct Kards3DStageView: View {
    let scene: SCNScene
    var autoRotate: Bool = false

    var body: some View {
        SceneView(
            scene: scene,
            pointOfView: scene.rootNode.childNode(withName: "camera", recursively: false),
            options: [.allowsCameraControl]
        )
        .onTapGesture(count: 2) { flip() }
        .onAppear { setAutoRotate(autoRotate) }
        .onChange(of: autoRotate) { _, enabled in setAutoRotate(enabled) }
        .accessibilityLabel("Vue 3D. Glisser pour tourner, pincer pour zoomer, double tap pour retourner.")
    }

    private var subject: SCNNode? {
        scene.rootNode.childNode(withName: "subject", recursively: false)
    }

    private func flip() {
        subject?.runAction(.rotateBy(x: 0, y: .pi, z: 0, duration: 0.45))
        Haptics.selection()
    }

    private func setAutoRotate(_ enabled: Bool) {
        subject?.removeAction(forKey: "spin")
        guard enabled, !UIAccessibility.isReduceMotionEnabled else { return }
        subject?.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 14)), forKey: "spin")
    }
}

/// Inline 3D sealed box (used in the sealed database and on sealed stock items).
/// Shows the product photo on the front and back faces when one is available, a labelled mock-up otherwise.
struct Kards3DSealedBoxView: View {
    let name: String
    let category: SealedCategory
    let tint: Color
    let background: Color
    var imageURLString: String? = nil
    var localFilename: String? = nil
    var autoRotate: Bool = true

    @State private var scene: SCNScene?

    var body: some View {
        ZStack {
            if let scene {
                Kards3DStageView(scene: scene, autoRotate: autoRotate)
            } else {
                ProgressView()
            }
        }
        .task(id: "\(name)|\(category.rawValue)|\(background.description)|\(imageURLString ?? "")") {
            var photo: UIImage?
            if let localFilename, !localFilename.isEmpty {
                photo = await ImageCacheManager.shared.loadLocalImage(filename: localFilename)
            }
            var remote = imageURLString ?? ""
            if photo == nil, remote.isEmpty {
                remote = await KardsCatalogEngine.shared.sealedImageURL(named: name) ?? ""
            }
            if photo == nil, !remote.isEmpty {
                photo = await ImageCacheManager.shared.image(for: remote)
            }
            scene = Kards3DSceneFactory.sealedScene(name: name, category: category, tint: UIColor(tint),
                                                    background: UIColor(background), photo: photo)
        }
    }
}
