import SwiftUI
import SwiftData
import PhotosUI

struct MultiCardLotScanView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container

    @State private var selectedPhoto: PhotosPickerItem?
    @State private var detectedCards: [MatchedCardCandidate] = []
    @State private var isAnalyzing = false
    @State private var lotCostEUR: Double = 0
    @State private var showLotSplit = false

    private var totalValueEUR: Double {
        detectedCards.reduce(0) { $0 + $1.estimatedEUR }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    Label("Choisir une photo de tapis (4 à 9 cartes)", systemImage: "photo.stack.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .foregroundStyle(KardsTokens.onAccent)
                        .background(KardsTokens.accent())
                        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM))
                }
                .padding(.horizontal)

                if isAnalyzing {
                    ProgressView("Détection des rectangles & OCR en parallèle…")
                }

                if !detectedCards.isEmpty {
                    MetricCard(
                        title: "Valeur totale estimée (\(detectedCards.count) cartes)",
                        value: totalValueEUR.formattedEUR(),
                        icon: "sparkles"
                    )
                    .padding(.horizontal)

                    List(detectedCards) { card in
                        Group {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(card.name).font(KardsFont.cardTitle)
                                Text(card.setName).font(KardsFont.caption).foregroundStyle(KardsTokens.textSecondary)
                            }
                            Spacer()
                            Text(card.estimatedEUR.formattedEUR())
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .font(KardsFont.caption)
                                .foregroundStyle(KardsTokens.gain)
                                .currencyStyle()
                        }
                    }
                        .listRowBackground(KardsListRowBackground())
                    }
                    .kardsListStyle()

                    HStack(spacing: 10) {
                        Button("Tout ajouter") { addAllToStock() }
                            .buttonStyle(KardsProminentStyle())
                            .tint(KardsTokens.gain)
                        Button("Dégrouper ce lot") { showLotSplit = true }
                            .buttonStyle(KardsQuietStyle())
                    }
                    .padding(.bottom)
                } else {
                    EmptyStateView(
                        title: "Scan de lot multi-cartes",
                        message: "Photographiez 4 à 9 cartes posées à plat pour calculer la valeur du lot en quelques secondes.",
                        systemImage: "square.grid.3x3.fill"
                    )
                }
            }
            .background(KardsBackdrop())
            .navigationTitle("Scan de lot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .onChange(of: selectedPhoto) { _, item in
                guard let item else { return }
                Task { await analyzePhoto(item) }
            }
            .sheet(isPresented: $showLotSplit) {
                LotSplitView()
            }
        }
    }

    private func analyzePhoto(_ item: PhotosPickerItem) async {
        isAnalyzing = true
        defer { isAnalyzing = false }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let uiImg = UIImage(data: data),
              let cg = uiImg.cgImage else { return }

        let rects = await VisionOCRService.detectCardRectangles(in: cg, maxCount: 9)
        let matcher = CardMatcherService(tcgdex: container.tcgdexService)
        let w = CGFloat(cg.width)
        let h = CGFloat(cg.height)

        var found: [MatchedCardCandidate] = []
        for rect in rects {
            let box = rect.boundingBox
            let cropRect = CGRect(
                x: box.minX * w,
                y: (1 - box.maxY) * h,
                width: box.width * w,
                height: box.height * h
            )
            if let cropped = cg.cropping(to: cropRect) {
                let extraction = await VisionOCRService.recognizeCard(in: cropped)
                if let best = await matcher.match(extraction: extraction).first {
                    found.append(best)
                }
            }
        }
        detectedCards = found
        Haptics.notification(.success)
    }

    private func addAllToStock() {
        for card in detectedCards {
            modelContext.insert(StockItem(
                stockBucket: .binderFR,
                itemType: .singleCard,
                apiCardId: card.id,
                name: card.name,
                setId: card.setId,
                setName: card.setName,
                cardNumber: card.cardNumber,
                rarity: card.rarity,
                imageURLString: card.imageURL,
                targetSalePriceUnit: card.estimatedEUR,
                marketQuoteUnit: card.estimatedEUR
            ))
        }
        KardsPersistence.save(modelContext)
        Haptics.notification(.success)
        dismiss()
    }
}
