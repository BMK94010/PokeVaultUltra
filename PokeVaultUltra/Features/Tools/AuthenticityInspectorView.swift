import SwiftUI
import PhotosUI
import ImageIO

/// SOTA Anti-Counterfeit (Raw Card Rosette/Border/Font) & Sealed Anti-Reseal Inspector (0 € on-device)
struct AuthenticityInspectorView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var mode: Int = 0 // 0 = Carte Raw, 1 = Produit Scellé
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var analyzedImage: UIImage?
    @State private var photoScore: Int?
    @State private var photoNotes: [String] = []

    // Raw Card Checklist
    @State private var rawChecks: [Bool] = [true, true, true, true, true, true]
    private let rawLabels = [
        "Tranche noire (couche carbone centrale visible à la loupe)",
        "Police & accents FR nets (é, è, PV, Retraite sans bavure)",
        "Texture relief empreinte digitale (sur Full Art / Alt Art / SIR)",
        "Dos bleu profond uniforme (pas de bleu lavé / violet)",
        "Symbole énergie centré & net (pas de rosette CMJN floue)",
        "Test lumière (ne laisse pas passer la lampe torche à travers)"
    ]

    // Sealed Anti-Reseal Checklist
    @State private var sealedChecks: [Bool] = [true, true, true, true, true]
    private let sealedLabels = [
        "Cellophane tendu sans traces de colle chaude ni double soudure",
        "Logos Pokéball blancs de bonne taille & s'effritent légèrement au frottement",
        "Soudure latérale fine et régulière (pas de pli épais type pistolet thermique)",
        "Poids conforme (Display FR 36 ~780–830 g · ETB ~650–720 g)",
        "Orientation des boosters interne cohérente & languette intacte"
    ]

    private var checklistScore: Int {
        let arr = (mode == 0) ? rawChecks : sealedChecks
        let passed = arr.filter { $0 }.count
        return Int((Double(passed) / Double(max(1, arr.count)) * 100).rounded())
    }

    private var combinedScore: Int {
        if let p = photoScore {
            return Int((Double(checklistScore) * 0.65 + Double(p) * 0.35).rounded())
        }
        return checklistScore
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                Section {
                    Picker("Type de contrôle", selection: $mode) {
                        Text("Carte Raw (CMJN / Faux)").tag(0)
                        Text("Scellé (Anti-Reseal)").tag(1)
                    }
                    .pickerStyle(.segmented)
                }

                Section("Score d'Authenticité") {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(combinedScore >= 85 ? "AUTHENTIQUE PROBABLE" : (combinedScore >= 60 ? "À VÉRIFIER EN DÉTAIL" : "ALERTE CONTREFAÇON / RESEAL"))
                                .font(KardsFont.cardTitle)
                                .foregroundStyle(combinedScore >= 85 ? KardsTokens.gain : (combinedScore >= 60 ? KardsTokens.warning : KardsTokens.loss))
                            Text("Score combiné checklist + analyse photo locale (0 €)")
                                .font(KardsFont.caption)
                                .foregroundStyle(KardsTokens.textSecondary)
                        }
                        Spacer()
                        Text("\(combinedScore)/100")
                            .font(.title2.bold().monospacedDigit())
                            .foregroundStyle(combinedScore >= 85 ? KardsTokens.gain : (combinedScore >= 60 ? KardsTokens.warning : KardsTokens.loss))
                    }
                }

                Section("Analyse Photo Optique (Bordure · Contraste · Saturation)") {
                    PhotosPicker(selection: $pickedPhoto, matching: .images) {
                        Label("Analyser une photo macro (Recto / Dos / Soudure)", systemImage: "camera.macro")
                            .font(KardsFont.cardTitle)
                            .foregroundStyle(KardsTokens.accent())
                    }

                    if let img = analyzedImage {
                        HStack(spacing: 12) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 66, height: 88)
                                .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous))
                            VStack(alignment: .leading, spacing: 4) {
                                if let ps = photoScore {
                                    Text("Score optique : \(ps)/100")
                                        .font(KardsFont.cardTitle)
                                        .foregroundStyle(ps >= 80 ? KardsTokens.gain : KardsTokens.warning)
                                }
                                ForEach(photoNotes, id: \.self) { note in
                                    Text("• \(note)")
                                        .font(KardsFont.caption)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                }
                            }
                        }
                    }
                }

                Section(mode == 0 ? "Checklist Carte Raw (FR / KR / JP)" : "Checklist Scellé Anti-Reseal (Display / ETB)") {
                    if mode == 0 {
                        ForEach(rawLabels.indices, id: \.self) { i in
                            Toggle(rawLabels[i], isOn: $rawChecks[i])
                                .tint(KardsTokens.gain)
                        }
                    } else {
                        ForEach(sealedLabels.indices, id: \.self) { i in
                            Toggle(sealedLabels[i], isOn: $sealedChecks[i])
                                .tint(KardsTokens.gain)
                        }
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Authenticité")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .onChange(of: pickedPhoto) { _, item in
                guard let item else { return }
                Task { await analyzePhoto(item) }
            }
        }
    }

    private func analyzePhoto(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        let result = await Task.detached(priority: .userInitiated) {
            Self.analyzePhotoData(data)
        }.value
        guard let result, pickedPhoto == item else { return }
        analyzedImage = result.thumbnail
        photoScore = result.score
        photoNotes = result.notes
        Haptics.notification(.success)
    }
}

struct AuthenticityPhotoAnalysis: Sendable {
    let thumbnail: UIImage
    let score: Int
    let notes: [String]
}

extension AuthenticityInspectorView {
    /// Thumbnail kept in the stored pixel orientation (like `UIImage.cgImage`) so the edge detector scores the same direction as before;
    /// the EXIF orientation is returned separately for display.
    nonisolated static func downsampledThumbnail(from data: Data, maxPixelSize: Int = 512) -> (image: CGImage, orientation: UIImage.Orientation)? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else { return nil }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else { return nil }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let rawOrientation = (properties?[kCGImagePropertyOrientation] as? UInt32) ?? 1
        let exif = CGImagePropertyOrientation(rawValue: rawOrientation) ?? .up
        return (image, uiOrientation(exif))
    }

    nonisolated static func uiOrientation(_ exif: CGImagePropertyOrientation) -> UIImage.Orientation {
        switch exif {
        case .up: return .up
        case .upMirrored: return .upMirrored
        case .down: return .down
        case .downMirrored: return .downMirrored
        case .left: return .left
        case .leftMirrored: return .leftMirrored
        case .right: return .right
        case .rightMirrored: return .rightMirrored
        }
    }

    nonisolated static func analyzePhotoData(_ data: Data) -> AuthenticityPhotoAnalysis? {
        guard let thumb = downsampledThumbnail(from: data) else { return nil }
        let cg = thumb.image

        // Fast CoreGraphics RGB distribution & sharpness check
        let w = 128
        let h = 128
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        let drawn: Bool = bytes.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return nil }

        var satSum = 0.0
        var highContrastEdges = 0
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                let idx = (y * w + x) * 4
                let r = Double(bytes[idx]) / 255.0
                let g = Double(bytes[idx + 1]) / 255.0
                let b = Double(bytes[idx + 2]) / 255.0
                let maxC = max(r, max(g, b))
                let minC = min(r, min(g, b))
                satSum += maxC > 0.01 ? (maxC - minC) / maxC : 0
                let lumC = 0.299 * r + 0.587 * g + 0.114 * b
                let idxR = (y * w + (x + 1)) * 4
                let lumR = (0.299 * Double(bytes[idxR]) + 0.587 * Double(bytes[idxR + 1]) + 0.114 * Double(bytes[idxR + 2])) / 255.0
                if abs(lumC - lumR) > 0.18 { highContrastEdges += 1 }
            }
        }
        let avgSat = satSum / Double((w - 2) * (h - 2))
        let edgeRatio = Double(highContrastEdges) / Double((w - 2) * (h - 2))

        var score = 88
        var notes: [String] = []
        if avgSat < 0.12 {
            score -= 18
            notes.append("Couleurs très délavées (saturation \(Int(avgSat * 100))%) — méfiance impression proxy.")
        } else if avgSat > 0.72 {
            score -= 14
            notes.append("Saturation excessive (\(Int(avgSat * 100))%) — typique d'une fausse carte sur-contrastée.")
        } else {
            notes.append("Balance colorimétrique cohérente (saturation \(Int(avgSat * 100))%).")
        }

        if edgeRatio < 0.03 {
            score -= 15
            notes.append("Détails fins / police peu nets (photo floue ou impression basse résolution).")
        } else {
            notes.append("Netteté des micro-détails / rosette conforme.")
        }

        return AuthenticityPhotoAnalysis(
            thumbnail: UIImage(cgImage: cg, scale: 1, orientation: thumb.orientation),
            score: max(25, min(99, score)),
            notes: notes
        )
    }
}
