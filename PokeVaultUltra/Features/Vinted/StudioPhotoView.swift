import SwiftUI
import PhotosUI
import CoreGraphics

struct StudioPhotoView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var pickerItem: PhotosPickerItem?
    @State private var sourceImage: UIImage?
    @State private var aspect: PhotoStudioAspect = .portrait45
    @State private var watermark: String = "PokéVault"
    @State private var mode: StudioMode = .standard
    @State private var statusMessage: String?
    @State private var whiteningReport: WhiteningAnalysis?

    enum StudioMode: String, CaseIterable, Identifiable {
        case standard = "Standard"
        case fourCorners = "4 Coins 2×2"
        case whitening = "Verso (Whitening)"
        var id: String { rawValue }
    }

    struct WhiteningAnalysis {
        let edgeWhitePercent: Double
        let verdict: String
        let tint: Color
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Picker("Mode", selection: $mode) {
                        ForEach(StudioMode.allCases) { m in Text(m.rawValue).tag(m) }
                    }
                    .pickerStyle(.segmented)

                    if let sourceImage {
                        let rendered = renderCurrent(sourceImage)
                        Image(uiImage: rendered)
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(maxHeight: 310)
                            .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous)
                                    .strokeBorder(KardsTokens.hairline, lineWidth: 1)
                            )

                        if mode == .whitening, let report = whiteningReport {
                            HStack(spacing: 10) {
                                Image(systemName: "magnifyingglass.circle.fill")
                                    .font(.title2)
                                    .foregroundStyle(report.tint)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(report.verdict)
                                        .font(.subheadline.bold())
                                        .foregroundStyle(report.tint)
                                    Text(String(format: "Points blancs détectés sur les bordures : %.1f %%", report.edgeWhitePercent))
                                        .font(KardsFont.caption)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                }
                                Spacer()
                            }
                            .kardsCard()
                        }
                    } else {
                        EmptyStateView(
                            title: "Studio Photo Vinted Pro",
                            message: "Recadrage 1:1 / 4:5, mosaïque automatique des 4 coins 2×2 et analyse whitening verso 48 MP.",
                            systemImage: "photo.artframe"
                        )
                    }

                    VStack(spacing: 12) {
                        if mode == .standard {
                            Picker("Format", selection: $aspect) {
                                ForEach(PhotoStudioAspect.allCases) { a in Text(a.rawValue).tag(a) }
                            }
                            .pickerStyle(.segmented)

                            TextField("Filigrane (optionnel)", text: $watermark)
                                .textFieldStyle(.roundedBorder)
                        }

                        HStack(spacing: 10) {
                            PhotosPicker(selection: $pickerItem, matching: .images) {
                                Label("Choisir photo", systemImage: "photo")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(KardsQuietStyle())

                            Button {
                                guard let sourceImage else { return }
                                let processed = renderCurrent(sourceImage)
                                Task {
                                    do {
                                        try await PhotoStudioService.saveToVintedAlbum(processed)
                                        statusMessage = mode == .fourCorners
                                            ? "Mosaïque 4 coins enregistrée dans Photos."
                                            : "Photo enregistrée dans l'album Photos."
                                        Haptics.notification(.success)
                                    } catch {
                                        statusMessage = error.localizedDescription
                                    }
                                }
                            } label: {
                                Label("Exporter", systemImage: "square.and.arrow.down")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(KardsProminentStyle())
                            .tint(KardsTokens.info)
                            .disabled(sourceImage == nil)
                        }

                        if let statusMessage {
                            Text(statusMessage)
                                .font(KardsFont.caption)
                                .foregroundStyle(KardsTokens.gain)
                        }
                    }
                    .kardsCard()
                }
                .padding()
            }
            .background(KardsTokens.canvas)
            .navigationTitle("Studio photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .onChange(of: pickerItem) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self),
                       let img = UIImage(data: data) {
                        sourceImage = img
                        whiteningReport = analyzeBackWhitening(img)
                    }
                }
            }
        }
    }

    private func renderCurrent(_ img: UIImage) -> UIImage {
        switch mode {
        case .standard, .whitening:
            return PhotoStudioService.process(
                image: img,
                aspect: aspect,
                watermarkText: watermark.isEmpty ? nil : watermark
            )
        case .fourCorners:
            return buildFourCornersMosaic(from: img)
        }
    }

    /// Generates a crisp 1200×1200 2×2 zoomed mosaic of the 4 corners for Vinted buyers.
    private func buildFourCornersMosaic(from image: UIImage) -> UIImage {
        guard let cg = image.cgImage else { return image }
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)
        let cropW = w * 0.34
        let cropH = h * 0.34
        let rects = [
            CGRect(x: 0, y: 0, width: cropW, height: cropH),
            CGRect(x: w - cropW, y: 0, width: cropW, height: cropH),
            CGRect(x: 0, y: h - cropH, width: cropW, height: cropH),
            CGRect(x: w - cropW, y: h - cropH, width: cropW, height: cropH)
        ]
        let labels = ["HAUT G", "HAUT D", "BAS G", "BAS D"]
        let canvasSize = CGSize(width: 1200, height: 1200)
        let cell: CGFloat = 588
        let gap: CGFloat = 24
        let origins = [
            CGPoint(x: 0, y: 0),
            CGPoint(x: cell + gap, y: 0),
            CGPoint(x: 0, y: cell + gap),
            CGPoint(x: cell + gap, y: cell + gap)
        ]

        let renderer = UIGraphicsImageRenderer(size: canvasSize)
        return renderer.image { ctx in
            UIColor(red: 0.06, green: 0.06, blue: 0.09, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: canvasSize))

            for i in 0..<4 {
                if let sub = cg.cropping(to: rects[i]) {
                    let target = CGRect(origin: origins[i], size: CGSize(width: cell, height: cell))
                    UIImage(cgImage: sub, scale: image.scale, orientation: image.imageOrientation).draw(in: target)

                    let badgeRect = CGRect(x: target.minX + 16, y: target.minY + 16, width: 130, height: 34)
                    UIColor.black.withAlphaComponent(0.72).setFill()
                    UIBezierPath(roundedRect: badgeRect, cornerRadius: KardsMetrics.rS).fill()
                    let attrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.boldSystemFont(ofSize: 18),
                        .foregroundColor: UIColor.white
                    ]
                    (labels[i] as NSString).draw(in: badgeRect.insetBy(dx: 16, dy: 6), withAttributes: attrs)
                }
            }
        }
    }

    /// Scans the outer 6% edge ring of a card back photo for bright white spots (whitening).
    private func analyzeBackWhitening(_ image: UIImage) -> WhiteningAnalysis {
        guard let cg = image.cgImage else {
            return WhiteningAnalysis(edgeWhitePercent: 0, verdict: "Analyse indisponible", tint: KardsTokens.textSecondary)
        }
        let targetW = 240
        let targetH = max(1, Int(Double(cg.height) / Double(max(1, cg.width)) * Double(targetW)))
        var pixels = [UInt8](repeating: 0, count: targetW * targetH * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: targetW,
            height: targetH,
            bitsPerComponent: 8,
            bytesPerRow: targetW * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return WhiteningAnalysis(edgeWhitePercent: 0, verdict: "Analyse indisponible", tint: KardsTokens.textSecondary)
        }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))

        let marginX = max(4, targetW / 16)
        let marginY = max(4, targetH / 16)
        var edgeTotal = 0
        var edgeWhite = 0

        for y in 0..<targetH {
            for x in 0..<targetW {
                let isBorder = x < marginX || x >= targetW - marginX || y < marginY || y >= targetH - marginY
                guard isBorder else { continue }
                let idx = (y * targetW + x) * 4
                let r = Int(pixels[idx])
                let g = Int(pixels[idx + 1])
                let b = Int(pixels[idx + 2])
                edgeTotal += 1
                // Whitening shows as high luminance with low blue-dominance relative to dark Pokémon back
                if r > 185 && g > 185 && b > 185 {
                    edgeWhite += 1
                }
            }
        }

        let pct = edgeTotal > 0 ? (Double(edgeWhite) / Double(edgeTotal)) * 100.0 : 0
        if pct < 2.5 {
            return WhiteningAnalysis(edgeWhitePercent: pct, verdict: "Bords très propres · Potentiel NM / PSA 9-10", tint: KardsTokens.gain)
        } else if pct < 7.0 {
            return WhiteningAnalysis(edgeWhitePercent: pct, verdict: "Léger whitening détecté · État NM- / EX", tint: KardsTokens.warning)
        } else {
            return WhiteningAnalysis(edgeWhitePercent: pct, verdict: "Whitening marqué sur les bords · État GD / LP", tint: KardsTokens.loss)
        }
    }
}
