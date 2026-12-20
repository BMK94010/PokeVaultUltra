import SwiftUI
import PhotosUI

struct PreGradingOverlayView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var selectedPhoto: PhotosPickerItem?
    @State private var originalImage: UIImage?
    @State private var backContrastEnabled = false
    @State private var leftBorder: Double = 2.6
    @State private var rightBorder: Double = 2.5
    @State private var topBorder: Double = 2.6
    @State private var bottomBorder: Double = 2.5
    @State private var overlayOpacity: Double = 0.35

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    let metrics = PreGradingAnalyzer.evaluateCentering(
                        left: leftBorder, right: rightBorder,
                        top: topBorder, bottom: bottomBorder
                    )

                    ZStack {
                        if let originalImage {
                            let displayed = backContrastEnabled
                                ? PreGradingAnalyzer.applyBackContrastFilter(to: originalImage)
                                : originalImage
                            Image(uiImage: displayed)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxHeight: 300)
                                .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rS))
                        } else {
                            RoundedRectangle(cornerRadius: KardsMetrics.rS)
                                .fill(KardsTokens.surface)
                                .frame(height: 240)
                                .overlay(
                                    Text("Importez une photo de carte (recto ou verso)")
                                        .font(KardsFont.caption)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                )
                        }

                        // Millimeter centering overlay
                        RoundedRectangle(cornerRadius: KardsMetrics.rS)
                            .stroke(metrics.isPSA10CenteringEligible ? KardsTokens.gain : KardsTokens.warning, lineWidth: 2)
                            .opacity(overlayOpacity + 0.35)
                            .padding(18)
                    }

                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        Label("Importer photo de la carte", systemImage: "photo")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(KardsProminentStyle())
                    .tint(KardsTokens.accent())

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(metrics.summaryText)
                                .font(.subheadline.bold())
                                .foregroundStyle(metrics.isPSA10CenteringEligible ? KardsTokens.gain : KardsTokens.warning)
                            Spacer()
                        }

                        Toggle("Filtre Contraste Dos (Whitening & Rayures)", isOn: $backContrastEnabled)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Bord Gauche : \(String(format: "%.1f", leftBorder)) mm").font(KardsFont.micro)
                            Slider(value: $leftBorder, in: 1.0...5.0, step: 0.1)
                            Text("Bord Droit : \(String(format: "%.1f", rightBorder)) mm").font(KardsFont.micro)
                            Slider(value: $rightBorder, in: 1.0...5.0, step: 0.1)
                            Text("Bord Haut : \(String(format: "%.1f", topBorder)) mm").font(KardsFont.micro)
                            Slider(value: $topBorder, in: 1.0...5.0, step: 0.1)
                            Text("Bord Bas : \(String(format: "%.1f", bottomBorder)) mm").font(KardsFont.micro)
                            Slider(value: $bottomBorder, in: 1.0...5.0, step: 0.1)
                            Text("Opacité grille : \(Int(overlayOpacity * 100)) %").font(KardsFont.micro)
                            Slider(value: $overlayOpacity, in: 0...1)
                        }
                    }
                    .kardsCard()
                }
                .padding()
            }
            .background(KardsTokens.canvas)
            .navigationTitle("Pré-grading")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .onChange(of: selectedPhoto) { _, item in
                Task {
                    if let data = try? await item?.loadTransferable(type: Data.self) {
                        originalImage = UIImage(data: data)
                    }
                }
            }
        }
    }
}
