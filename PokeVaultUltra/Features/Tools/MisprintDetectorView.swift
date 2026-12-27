import SwiftUI
import PhotosUI

/// SOTA Misprint, Miscut, Crimp & Printing Error Detector (0 € on-device CoreGraphics analysis)
struct MisprintDetectorView: View {
    @Environment(\.dismiss) private var dismiss

    enum ErrorCategory: String, CaseIterable, Identifiable {
        case miscut = "Miscut (Décalage > 70/30 + Alignment Dot)"
        case crimp = "Crimp (Marque crantée de scellage booster)"
        case inkShift = "Ink Shift / Holobleed / Texture Shift"
        case squareCut = "Square Cut (Coin carré non arrondi)"
        case misc = "Obstruction / Tache d'encre usine"
        var id: String { rawValue }

        var multiplierLabel: String {
            switch self {
            case .miscut: return "×1.5 à ×4.0 (si point d'alignement visible)"
            case .crimp: return "×1.3 à ×2.5 (recherché par collectionneurs)"
            case .inkShift: return "×1.8 à ×5.0 (très rare sur Full Art / SIR)"
            case .squareCut: return "×2.0 à ×3.5 (gradable CGC Error)"
            case .misc: return "×1.2 à ×2.0 (selon visibilité)"
            }
        }
    }

    @State private var pickedPhoto: PhotosPickerItem?
    @State private var previewImage: UIImage?
    @State private var detectedType: ErrorCategory = .miscut
    @State private var baseCardPriceEUR: Double = 25.0
    @State private var centeringAsymmetryPct: Double?
    @State private var topBottomCrimpScore: Double?
    @State private var summaryNote: String?

    private var estimatedErrorValueLow: Double {
        switch detectedType {
        case .miscut: return baseCardPriceEUR * 1.5
        case .crimp: return baseCardPriceEUR * 1.3
        case .inkShift: return baseCardPriceEUR * 1.8
        case .squareCut: return baseCardPriceEUR * 2.0
        case .misc: return baseCardPriceEUR * 1.2
        }
    }

    private var estimatedErrorValueHigh: Double {
        switch detectedType {
        case .miscut: return baseCardPriceEUR * 3.5
        case .crimp: return baseCardPriceEUR * 2.5
        case .inkShift: return baseCardPriceEUR * 4.5
        case .squareCut: return baseCardPriceEUR * 3.2
        case .misc: return baseCardPriceEUR * 2.0
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section("Analyse Optique de Défaut d'Usine") {
                    PhotosPicker(selection: $pickedPhoto, matching: .images) {
                        Label("Analyser une photo (Miscut / Crimp / Décalage)", systemImage: "wand.and.stars")
                            .font(KardsFont.cardTitle)
                            .foregroundStyle(KardsTokens.accent())
                    }

                    if let img = previewImage {
                        HStack(spacing: 12) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 68, height: 92)
                                .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous))
                            VStack(alignment: .leading, spacing: 4) {
                                if let asym = centeringAsymmetryPct {
                                    Text("Asymétrie bordures : \(Int(asym)) %")
                                        .font(KardsFont.cardTitle)
                                        .foregroundStyle(asym >= 22 ? KardsTokens.gain : KardsTokens.text)
                                }
                                if let crimp = topBottomCrimpScore {
                                    Text("Indice crantage haut/bas : \(Int(crimp)) / 100")
                                        .font(KardsFont.caption)
                                        .foregroundStyle(crimp >= 60 ? KardsTokens.warning : KardsTokens.textSecondary)
                                }
                                if let note = summaryNote {
                                    Text(note)
                                        .font(KardsFont.caption)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                }
                            }
                        }
                    }
                }

                Section("Classification & Prime d'Erreur (CGC Error)") {
                    Picker("Type d'erreur", selection: $detectedType) {
                        ForEach(ErrorCategory.allCases) { cat in
                            Text(cat.rawValue).tag(cat)
                        }
                    }
                    HStack {
                        Text("Cote carte normale (€)")
                        Spacer()
                        TextField("25", value: $baseCardPriceEUR, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 85)
                    }
                    LabeledContent("Multiplicateur marché") {
                        Text(detectedType.multiplierLabel)
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                    }
                    LabeledContent("Fourchette estimée Erreur") {
                        Text("\(estimatedErrorValueLow.formattedEUR()) – \(estimatedErrorValueHigh.formattedEUR())")
                            .font(KardsFont.cardTitle)
                            .foregroundStyle(KardsTokens.gain)
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Erreurs d'impression")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .onChange(of: pickedPhoto) { _, item in
                guard let item else { return }
                Task { await analyzeMisprint(item) }
            }
        }
    }

    private func analyzeMisprint(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self),
              let ui = UIImage(data: data),
              let cg = ui.cgImage else { return }
        previewImage = ui

        let report = AIPreGradingEngine.analyze(frontImage: cg)
        let lrParts = report.leftRightRatio.split(separator: "/").compactMap { Double($0) }
        let tbParts = report.topBottomRatio.split(separator: "/").compactMap { Double($0) }
        let lrDev = lrParts.count == 2 ? abs(lrParts[0] - lrParts[1]) : 0
        let tbDev = tbParts.count == 2 ? abs(tbParts[0] - tbParts[1]) : 0
        let maxAsym = max(lrDev, tbDev)

        // Heuristic crimp energy along top/bottom 6% strips
        let w = 128
        let h = 176
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        var crimpIdx = 15.0
        if let ctx = CGContext(data: &bytes, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            var transitions = 0
            for y in [4, 8, h - 9, h - 5] {
                for x in 4..<(w - 4) {
                    let i1 = (y * w + x) * 4
                    let i2 = (y * w + (x + 1)) * 4
                    let d = abs(Int(bytes[i1]) - Int(bytes[i2]))
                    if d > 36 { transitions += 1 }
                }
            }
            crimpIdx = min(100, Double(transitions) / 2.2)
        }

        centeringAsymmetryPct = maxAsym
        topBottomCrimpScore = crimpIdx
        if maxAsym >= 24 {
            detectedType = .miscut
            summaryNote = "Forte asymétrie détectée (\(report.leftRightRatio) · \(report.topBottomRatio)) — vérifie la présence d'un point d'alignement noir/blanc dans un coin."
        } else if crimpIdx >= 62 {
            detectedType = .crimp
            summaryNote = "Motif périodique fort sur bord haut/bas — compatible avec un Crimp d'usine."
        } else {
            summaryNote = "Centrage normal (\(report.leftRightRatio)) — sélectionne manuellement si Ink Shift ou Holobleed."
        }
        Haptics.notification(.success)
    }
}
