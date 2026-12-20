import SwiftUI
import SceneKit
import UIKit

// MARK: - Real 3D viewers (SceneKit): free rotation, pinch zoom, physically based lighting.

enum Kards3DSceneFactory {
    /// Real card proportions: 63 × 88 mm, 0.35 mm thick (drawn slightly thicker so the edge stays visible).
    static func cardScene(front: UIImage?, title: String, holo: Bool, background: UIColor) -> SCNScene {
        let scene = baseScene(background: background)
        let box = SCNBox(width: 6.3, height: 8.8, length: 0.06, chamferRadius: 0.03)

        let frontMaterial = material(contents: front ?? placeholder(title: title, size: CGSize(width: 630, height: 880)))
        frontMaterial.metalness.contents = holo ? 0.55 : 0.05
        frontMaterial.roughness.contents = holo ? 0.22 : 0.55
        let backMaterial = material(contents: cardBack())
        backMaterial.roughness.contents = 0.5
        let edge = material(contents: UIColor(white: 0.92, alpha: 1))

        // SCNBox material order: front, right, back, left, top, bottom.
        box.materials = [frontMaterial, edge, backMaterial, edge, edge, edge]
        let node = SCNNode(geometry: box)
        node.name = "subject"
        node.eulerAngles = SCNVector3(-0.05, 0.35, 0)
        scene.rootNode.addChildNode(node)
        addCamera(to: scene, distance: 15)
        return scene
    }

    /// Sealed product box with real-world proportions per product type.
    static func sealedScene(name: String, category: SealedCategory, tint: UIColor, background: UIColor) -> SCNScene {
        let scene = baseScene(background: background)
        let size = dimensions(for: category)
        let geometry: SCNGeometry
        let face = label(name: name, category: category, tint: tint,
                         size: CGSize(width: 600, height: 600 * size.height / size.width))
        let side = material(contents: tint.withAlphaComponent(1))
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
        addCamera(to: scene, distance: Float(largest) * 2.4)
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

    private static func placeholder(title: String, size: CGSize) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor(white: 0.14, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 44, weight: .bold),
                .foregroundColor: UIColor(white: 0.85, alpha: 1),
                .paragraphStyle: style
            ]
            (title as NSString).draw(in: CGRect(x: 40, y: size.height / 2 - 80, width: size.width - 80, height: 200),
                                     withAttributes: attributes)
        }
    }

    private static func cardBack() -> UIImage {
        let size = CGSize(width: 630, height: 880)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let colors = [UIColor(red: 0.07, green: 0.16, blue: 0.42, alpha: 1).cgColor,
                          UIColor(red: 0.03, green: 0.07, blue: 0.2, alpha: 1).cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                cg.drawRadialGradient(gradient, startCenter: CGPoint(x: 315, y: 440), startRadius: 20,
                                      endCenter: CGPoint(x: 315, y: 440), endRadius: 560, options: [.drawsAfterEndLocation])
            }
            UIColor(white: 1, alpha: 0.16).setStroke()
            let frame = UIBezierPath(roundedRect: CGRect(x: 28, y: 28, width: 574, height: 824), cornerRadius: 26)
            frame.lineWidth = 6
            frame.stroke()
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            ("KARDS" as NSString).draw(
                in: CGRect(x: 0, y: 392, width: 630, height: 100),
                withAttributes: [.font: UIFont.systemFont(ofSize: 76, weight: .black),
                                 .foregroundColor: UIColor(white: 1, alpha: 0.9),
                                 .kern: 14, .paragraphStyle: style])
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

/// Full-screen 3D card viewer. Loads the local photo when there is one, otherwise the official scan.
struct Kards3DCardViewer: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    let title: String
    let subtitle: String
    let rarity: String
    let imageURLString: String?
    var localFilename: String? = nil

    @State private var scene: SCNScene?
    @State private var autoRotate = false

    private var isHolo: Bool {
        let r = rarity.lowercased()
        return ["holo", "ultra", "illustration", "secret", "hyper", "double"].contains { r.contains($0) }
    }

    var body: some View {
        let theme = container.surfaceTheme
        NavigationStack {
            ZStack {
                theme.canvas.ignoresSafeArea()
                if let scene {
                    Kards3DStageView(scene: scene, autoRotate: autoRotate)
                        .ignoresSafeArea(edges: .bottom)
                } else {
                    ProgressView()
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 4) {
                    Text(title).font(.headline).foregroundStyle(theme.textPrimary)
                    Text(subtitle).font(.caption).foregroundStyle(theme.textSecondary)
                    Text("Glisse pour tourner · pince pour zoomer · double tap pour retourner")
                        .font(.caption2)
                        .foregroundStyle(theme.textSecondary)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .navigationTitle("Vue 3D")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        autoRotate.toggle()
                    } label: {
                        Image(systemName: autoRotate ? "pause.circle" : "arrow.triangle.2.circlepath")
                    }
                    .accessibilityLabel(autoRotate ? "Arrêter la rotation" : "Rotation automatique")
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        var image: UIImage?
        if let localFilename, !localFilename.isEmpty {
            image = await ImageCacheManager.shared.loadLocalImage(filename: localFilename)
        }
        if image == nil, let imageURLString, !imageURLString.isEmpty {
            image = await ImageCacheManager.shared.image(for: imageURLString)
        }
        scene = Kards3DSceneFactory.cardScene(front: image, title: title, holo: isHolo,
                                              background: UIColor(container.surfaceTheme.canvas))
    }
}

/// Inline 3D sealed box (used in the sealed database and on sealed stock items).
struct Kards3DSealedBoxView: View {
    let name: String
    let category: SealedCategory
    let tint: Color
    let background: Color
    var autoRotate: Bool = true

    @State private var scene: SCNScene?

    var body: some View {
        ZStack {
            if let scene {
                Kards3DStageView(scene: scene, autoRotate: autoRotate)
            }
        }
        .task(id: "\(name)|\(category.rawValue)|\(background.description)") {
            scene = Kards3DSceneFactory.sealedScene(name: name, category: category, tint: UIColor(tint),
                                                    background: UIColor(background))
        }
    }
}
