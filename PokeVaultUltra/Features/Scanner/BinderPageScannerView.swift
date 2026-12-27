import SwiftUI
import PhotosUI
import SwiftData
import os

/// SOTA Binder Page Scanner (3×3 = 9 cards or 4×3 = 12 cards) — batch identifies an entire binder page in 1 photo
struct BinderPageScannerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container

    private static let logger = Logger(subsystem: "com.pokevault.ultra", category: "binder-scan")

    enum GridLayout: String, CaseIterable, Identifiable {
        case grid3x3 = "3×3 (9 cartes)"
        case grid4x3 = "4×3 (12 cartes)"
        var id: String { rawValue }
        var cols: Int { self == .grid3x3 ? 3 : 4 }
        var rows: Int { 3 }
    }

    struct DetectedSlot: Identifiable {
        let id: Int
        let row: Int
        let col: Int
        let thumbnail: UIImage
        var candidate: MatchedCardCandidate?
        var selected: Bool = true
    }

    @State private var layout: GridLayout = .grid3x3
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var isScanning = false
    @State private var slots: [DetectedSlot] = []
    @State private var binderLocation: String = "Classeur A1"
    @State private var addedMessage: String?

    private var totalValueEUR: Double {
        slots.filter(\.selected).compactMap { $0.candidate?.estimatedEUR }.reduce(0, +)
    }

    private var matchedCount: Int {
        slots.filter { $0.selected && $0.candidate != nil }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Layout & Photo Picker Card
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Scanner une page complète de classeur")
                            .font(KardsFont.cardTitle)
                            .foregroundStyle(KardsTokens.text)

                        Picker("Grille", selection: $layout) {
                            ForEach(GridLayout.allCases) { g in
                                Text(g.rawValue).tag(g)
                            }
                        }
                        .pickerStyle(.segmented)

                        TextField("Emplacement (ex: Classeur B1 · Page 4)", text: $binderLocation)
                            .textFieldStyle(.roundedBorder)

                        PhotosPicker(selection: $pickedPhoto, matching: .images) {
                            Label(
                                isScanning ? "Analyse IA des \(layout.cols * layout.rows) cases…" : "Choisir la photo de la page",
                                systemImage: "square.grid.3x3.fill"
                            )
                            .font(KardsFont.cardTitle)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                            .foregroundStyle(KardsTokens.onAccent)
                        }
                        .disabled(isScanning)
                    }
                    .padding(14)
                    .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))

                    if isScanning {
                        ProgressView("OCR + Neural Engine sur chaque case…")
                            .padding(.vertical, 24)
                    }

                    if !slots.isEmpty {
                        // Summary Banner
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(matchedCount)/\(slots.count) Ultra Rares reconnues")
                                    .font(KardsFont.cardTitle)
                                    .foregroundStyle(KardsTokens.text)
                                Text("Total estimé : \(totalValueEUR.formattedEUR()) · Rachat à 65 % : \((totalValueEUR * 0.65).formattedEUR())")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .font(KardsFont.caption)
                                    .foregroundStyle(KardsTokens.gain)
                            }
                            Spacer()
                        }
                        .padding(12)
                        .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))

                        // Grid Results
                        LazyVGrid(
                            columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: layout.cols),
                            spacing: 8
                        ) {
                            ForEach($slots) { $slot in
                                Button {
                                    slot.selected.toggle()
                                    Haptics.selection()
                                } label: {
                                    VStack(spacing: 4) {
                                        ZStack(alignment: .topTrailing) {
                                            Image(uiImage: slot.thumbnail)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(height: 92)
                                                .clipped()
                                                .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous))
                                            Image(systemName: slot.selected && slot.candidate != nil ? "checkmark.circle.fill" : "circle")
                                                .font(.footnote)
                                                .foregroundStyle(slot.selected && slot.candidate != nil ? KardsTokens.gain : .white.opacity(0.6))
                                                .padding(4)
                                        }
                                        if let c = slot.candidate {
                                            Text(c.name)
                                                .kardsFont(10, weight: .bold)
                                                .foregroundStyle(KardsTokens.text)
                                                .lineLimit(1)
                                            Text(c.estimatedEUR > 0 ? c.estimatedEUR.formattedEUR() : c.setName)
                                                .kardsFont(9)
                                                .foregroundStyle(KardsTokens.gain)
                                                .lineLimit(1)
                                        } else {
                                            Text("Non reconnue")
                                                .kardsFont(9)
                                                .foregroundStyle(KardsTokens.textSecondary)
                                        }
                                    }
                                    .padding(6)
                                    .background(
                                        slot.selected && slot.candidate != nil ? KardsTokens.surfaceElevated : KardsTokens.surface.opacity(0.6),
                                        in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if matchedCount > 0 {
                            Button {
                                addAllSelectedToStock()
                            } label: {
                                Label("Ajouter les \(matchedCount) cartes au stock", systemImage: "tray.and.arrow.down.fill")
                                    .font(KardsFont.cardTitle)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(KardsTokens.gain, in: RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                                    .foregroundStyle(.white)
                            }
                        }
                    }

                    if let msg = addedMessage {
                        Text(msg)
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.gain)
                    }
                }
                .padding(16)
            }
            .background(KardsTokens.canvas.ignoresSafeArea())
            .navigationTitle("Page de classeur")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .onChange(of: pickedPhoto) { _, item in
                guard let item else { return }
                Task { await scanBinderPage(item: item) }
            }
        }
    }

    private func scanBinderPage(item: PhotosPickerItem) async {
        isScanning = true
        slots = []
        addedMessage = nil
        defer { isScanning = false }

        let data: Data
        do {
            guard let loaded = try await item.loadTransferable(type: Data.self) else { return }
            data = loaded
        } catch {
            Self.logger.error("Chargement de la photo de classeur impossible : \(error.localizedDescription, privacy: .public)")
            return
        }

        let cols = layout.cols
        let rows = layout.rows
        let cells = await Task.detached(priority: .userInitiated) {
            BinderPageImageDecoder.cells(from: data, cols: cols, rows: rows)
        }.value
        guard !cells.isEmpty else { return }
        let matcher = CardMatcherService(tcgdex: container.tcgdexService)

        var built: [DetectedSlot] = []
        for (idx, cell) in cells.enumerated() {
            let smart = await VisionOCRService.recognizeCardSmart(in: cell.crop, fastMode: false)
            var best = await matcher.matchTop5(
                extraction: smart.extraction,
                rectifiedCard: smart.rectifiedCard ?? cell.crop,
                language: smart.extraction.detectedLanguage
            ).first
            if let b = best {
                best = await matcher.enrichWithLivePrice(b, language: smart.extraction.detectedLanguage)
            }
            built.append(DetectedSlot(
                id: idx,
                row: cell.row,
                col: cell.col,
                thumbnail: cell.thumbnail,
                candidate: best,
                selected: best != nil
            ))
        }
        slots = built
        Haptics.notification(.success)
    }

    private func addAllSelectedToStock() {
        var count = 0
        for slot in slots where slot.selected {
            guard let card = slot.candidate else { continue }
            let item = StockItem(
                stockBucket: .binderFR,
                itemType: .singleCard,
                apiCardId: card.id,
                name: card.name,
                setId: card.setId,
                setName: card.setName,
                cardNumber: card.cardNumber,
                rarity: card.rarity,
                imageURLString: card.imageURL,
                language: .fr,
                condition: .nearMint,
                variant: .holo,
                storageLocation: "\(binderLocation) · R\(slot.row + 1)C\(slot.col + 1)",
                quantity: 1,
                purchasePriceUnit: 0,
                targetSalePriceUnit: card.estimatedEUR,
                marketQuoteUnit: card.estimatedEUR
            )
            item.isPersonal = (container.activeWorkspace == .perso)
            modelContext.insert(item)
            count += 1
        }
        KardsPersistence.save(modelContext)
        Haptics.notification(.success)
        addedMessage = "\(count) cartes ajoutées dans \(binderLocation) (\(container.activeWorkspace.shortLabel))."
    }
}
