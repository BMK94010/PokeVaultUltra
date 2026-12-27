import SwiftUI
import PhotosUI
import CoreGraphics

struct StudioPhotoView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var pickerItem: PhotosPickerItem?
    @State private var sourceImage: UIImage?
    @State private var sourceData: Data?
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

    struct WhiteningAnalysis: Sendable {
        enum Level: Sendable { case unavailable, clean, light, marked }

        let edgeWhitePercent: Double
        let verdict: String
        let level: Level

        var tint: Color {
            switch level {
            case .unavailable: return KardsTokens.textSecondary
            case .clean: return KardsTokens.gain
            case .light: return KardsTokens.warning
            case .marked: return KardsTokens.loss
            }
        }
    }

    private struct PreparedPhoto: Sendable {
        let image: UIImage
        let report: WhiteningAnalysis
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
                                guard let sourceData else { return }
                                let exportMode = mode
                                let exportAspect = aspect
                                let exportWatermark = watermark
                                Task {
                                    do {
                                        let processed = try await Task.detached(priority: .userInitiated) {
                                            try Self.renderExport(
                                                from: sourceData,
                                                mode: exportMode,
                                                aspect: exportAspect,
                                                watermark: exportWatermark
                                            )
                                        }.value
                                        try await PhotoStudioService.saveToVintedAlbum(processed)
                                        statusMessage = exportMode == .fourCorners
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
            .background(KardsBackdrop())
            .navigationTitle("Studio photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .onChange(of: pickerItem) { _, item in
                Task { await loadPickedPhoto(item) }
            }
        }
    }

    @MainActor
    private func loadPickedPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                statusMessage = "Photo illisible."
                return
            }
            let prepared = await Task.detached(priority: .userInitiated) {
                Self.preparePhoto(from: data)
            }.value
            guard pickerItem == item else { return }
            guard let prepared else {
                statusMessage = "Photo illisible."
                return
            }
            sourceImage = prepared.image
            sourceData = data
            whiteningReport = prepared.report
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private nonisolated static func preparePhoto(from data: Data) -> PreparedPhoto? {
        // Preview and analysis only; exports re-decode the original data at full resolution.
        guard let image = PhotoStudioService.downsampledImage(from: data, maxPixelSize: 2400) else {
            return nil
        }
        return PreparedPhoto(image: image, report: analyzeBackWhitening(image))
    }

    private nonisolated static func renderExport(
        from data: Data,
        mode: StudioMode,
        aspect: PhotoStudioAspect,
        watermark: String
    ) throws -> UIImage {
        guard let fullImage = PhotoStudioService.downsampledImage(from: data, maxPixelSize: nil) else {
            throw AppError.exportFailed("Photo illisible.")
        }
        return render(fullImage, mode: mode, aspect: aspect, watermark: watermark)
    }

    private func renderCurrent(_ img: UIImage) -> UIImage {
        Self.render(img, mode: mode, aspect: aspect, watermark: watermark)
    }

    private nonisolated static func render(
        _ img: UIImage,
        mode: StudioMode,
        aspect: PhotoStudioAspect,
        watermark: String
    ) -> UIImage {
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
    private nonisolated static func buildFourCornersMosaic(from image: UIImage) -> UIImage {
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
    private nonisolated static func analyzeBackWhitening(_ image: UIImage) -> WhiteningAnalysis {
        guard let cg = image.cgImage else {
            return WhiteningAnalysis(edgeWhitePercent: 0, verdict: "Analyse indisponible", level: .unavailable)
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
            return WhiteningAnalysis(edgeWhitePercent: 0, verdict: "Analyse indisponible", level: .unavailable)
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
            return WhiteningAnalysis(edgeWhitePercent: pct, verdict: "Bords très propres · Potentiel NM / PSA 9-10", level: .clean)
        } else if pct < 7.0 {
            return WhiteningAnalysis(edgeWhitePercent: pct, verdict: "Léger whitening détecté · État NM- / EX", level: .light)
        } else {
            return WhiteningAnalysis(edgeWhitePercent: pct, verdict: "Whitening marqué sur les bords · État GD / LP", level: .marked)
        }
    }
}
