import SwiftUI
import SwiftData
import UIKit
import UniformTypeIdentifiers
import os

private let carouselLogger = Logger(subsystem: "com.pokevault.ultra", category: "carousel")

struct KardsCarouselAndMysteryPackView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    @State private var selectedTab: Int = 0
    @State private var selectedCardId: UUID? = nil
    @State private var isRenderingCarousel = false
    @State private var generatedSlideURLs: [URL] = []

    // Mystery Pack builder
    @State private var packCount: Double = 20
    @State private var packPriceEUR: Double = 15
    @State private var chaseValueEUR: Double = 90
    @State private var avgFloorEUR: Double = 6.5

    var body: some View {
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)

        NavigationStack {
            ZStack {
                KardsBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        Picker("Outil", selection: $selectedTab) {
                            Text("Carrousel TikTok").tag(0)
                            Text("Mystery Packs Pro").tag(1)
                        }
                        .pickerStyle(.segmented)

                        if selectedTab == 0 {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("CARROUSEL TIKTOK 5 IMAGES 9:16")
                                    .kardsFont(11, weight: .bold)
                                    .foregroundStyle(accent)

                                KardsCarouselCandidateList(workspace: container.activeWorkspace) { card in
                                    Button {
                                        guard !isRenderingCarousel else { return }
                                        selectedCardId = card.id
                                        generatedSlideURLs = []
                                        isRenderingCarousel = true
                                        Task {
                                            generatedSlideURLs = await renderCarousel(for: card)
                                            isRenderingCarousel = false
                                            KardsSoundHaptics.bigHitCrescendo()
                                        }
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(card.name).font(.subheadline.weight(.semibold)).foregroundStyle(theme.textPrimary).lineLimit(1)
                                                Text("\(card.setName) · \(String(format: "%.0f €", card.marketQuoteUnit))").font(.footnote).foregroundStyle(theme.textSecondary)
                                            }
                                            Spacer()
                                            if isRenderingCarousel && selectedCardId == card.id {
                                                ProgressView()
                                            } else {
                                                Image(systemName: selectedCardId == card.id ? "checkmark.circle.fill" : "photo.badge.plus")
                                                    .foregroundStyle(accent)
                                            }
                                        }
                                        .padding(10)
                                        .frame(minHeight: 44)
                                        .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(isRenderingCarousel)
                                    .accessibilityLabel("\(card.name), \(card.setName), \(String(format: "%.0f €", card.marketQuoteUnit))")
                                    .accessibilityHint("Génère le carrousel TikTok de 5 images")
                                }

                                if !generatedSlideURLs.isEmpty {
                                    ShareLink(items: generatedSlideURLs) {
                                        Label("Exporter les \(generatedSlideURLs.count) images du carrousel", systemImage: "square.and.arrow.up")
                                            .font(.subheadline.weight(.semibold))
                                            .frame(maxWidth: .infinity, minHeight: 48)
                                            .background(accent, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                                            .foregroundStyle(KardsTokens.onAccent)
                                    }
                                }
                            }
                            .kardsCard(theme: theme)
                        } else {
                            let revenue = packCount * packPriceEUR
                            let totalCost = chaseValueEUR + max(0, packCount - 1) * avgFloorEUR + packCount * 0.65
                            let urssaf = revenue * (container.effectiveTaxRatePercent / 100.0)
                            let net = revenue - totalCost - urssaf
                            let evPerPack = (chaseValueEUR + max(0, packCount - 1) * avgFloorEUR) / max(1, packCount)

                            VStack(alignment: .leading, spacing: 12) {
                                Text("CALCULATEUR MYSTERY PACKS ÉQUILIBRÉS")
                                    .kardsFont(11, weight: .bold)
                                    .foregroundStyle(accent)

                                Stepper("Nombre de packs : \(Int(packCount))", value: $packCount, in: 5...100, step: 5)
                                Stepper("Prix de vente : \(Int(packPriceEUR)) €", value: $packPriceEUR, in: 5...100, step: 1)
                                Stepper("Gros Hit (Chase) : \(Int(chaseValueEUR)) €", value: $chaseValueEUR, in: 20...500, step: 10)
                                Stepper("Valeur moyenne autres : \(String(format: "%.1f €", avgFloorEUR))", value: $avgFloorEUR, in: 2...50, step: 0.5)

                                KardsOpticalDivider(theme: theme)

                                HStack {
                                    Text("Espérance moyenne / pack (EV)")
                                    Spacer()
                                    Text(String(format: "%.2f €", evPerPack)).bold().monospacedDigit()
                                }
                                HStack {
                                    Text("CA Total (\(Int(packCount)) packs)")
                                    Spacer()
                                    Text(String(format: "%.0f €", revenue)).bold().monospacedDigit()
                                }
                                HStack {
                                    Text("Bénéfice Net après URSSAF + sleeves")
                                    Spacer()
                                    Text(String(format: "%+.2f €", net))
                                        .bold().monospacedDigit()
                                        .foregroundStyle(net >= 0 ? KardsTokens.gain : KardsTokens.loss)
                                }
                            }
                            .font(.subheadline)
                            .foregroundStyle(theme.textPrimary)
                            .kardsCard(theme: theme)
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Carrousel et mystery")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Fermer") { dismiss() } } }
        }
    }

    /// Renders the 5 slides of a TikTok photo carousel: hook, card, details, quote, call to action.
    private func renderCarousel(for item: StockItem) async -> [URL] {
        var photo: UIImage?
        if let local = item.localImageFilename, !local.isEmpty {
            photo = await ImageCacheManager.shared.loadLocalImage(filename: local)
        }
        if photo == nil, let remote = item.imageURLString, !remote.isEmpty {
            photo = await ImageCacheManager.shared.image(for: remote)
        }
        let number = item.cardNumber.map { " · \($0)" } ?? ""
        let details = [
            "Extension : \(item.setName)\(number)",
            "Langue : \(item.language.label)",
            "État : \(item.condition.code)",
            item.rarity.map { "Rareté : \($0)" }
        ].compactMap { $0 }
        let name = item.name
        let quote = item.marketQuoteUnit
        return await Task.detached(priority: .userInitiated) {
            Self.writeSlides(name: name, quote: quote, details: details, photo: photo)
        }.value
    }

    /// Draws and PNG-encodes the slides off the main actor; 5 × 1080×1920 would otherwise freeze the UI.
    nonisolated private static func writeSlides(name: String, quote: Double, details: [String], photo: UIImage?) -> [URL] {
        let stamp = Int(Date().timeIntervalSince1970)
        var urls: [URL] = []
        for index in 1...5 {
            let image = slide(index: index, name: name, quote: quote, details: details, photo: photo)
            guard let data = image.pngData() else { continue }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("KARDS_Carrousel_\(stamp)_\(index).png")
            do {
                try data.write(to: url, options: .atomic)
                urls.append(url)
            } catch {
                carouselLogger.error("Écriture de la slide \(index) impossible : \(error.localizedDescription, privacy: .public)")
            }
        }
        return urls
    }

    nonisolated private static func slide(index: Int, name: String, quote: Double, details: [String], photo: UIImage?) -> UIImage {
        let size = CGSize(width: 1080, height: 1920)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor(red: 0.02, green: 0.025, blue: 0.04, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))

            func text(_ string: String, _ rect: CGRect, size: CGFloat, weight: UIFont.Weight,
                      color: UIColor = .white, mono: Bool = false) {
                let style = NSMutableParagraphStyle()
                style.lineBreakMode = .byWordWrapping
                let font = mono ? UIFont.monospacedSystemFont(ofSize: size, weight: weight)
                                : UIFont.systemFont(ofSize: size, weight: weight)
                (string as NSString).draw(in: rect, withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
            }

            // Kept inside the TikTok safe area: clear of the top bar, the right action column and the caption.
            let x: CGFloat = 90
            let width: CGFloat = 780
            text("KARDS", CGRect(x: x, y: 190, width: width, height: 60), size: 44, weight: .black, color: .systemBlue, mono: true)
            text("\(index)/5", CGRect(x: x + 560, y: 190, width: 220, height: 60), size: 40, weight: .semibold, color: .lightGray, mono: true)

            switch index {
            case 1:
                text("HIT DU JOUR", CGRect(x: x, y: 520, width: width, height: 120), size: 96, weight: .black, color: .systemBlue)
                text(name, CGRect(x: x, y: 680, width: width, height: 520), size: 84, weight: .heavy)
            case 2:
                if let photo {
                    let box = CGRect(x: x, y: 330, width: width, height: 1090)
                    let scale = min(box.width / photo.size.width, box.height / photo.size.height)
                    let drawn = CGSize(width: photo.size.width * scale, height: photo.size.height * scale)
                    photo.draw(in: CGRect(x: box.midX - drawn.width / 2, y: box.midY - drawn.height / 2,
                                          width: drawn.width, height: drawn.height))
                } else {
                    text(name, CGRect(x: x, y: 700, width: width, height: 400), size: 84, weight: .heavy)
                }
            case 3:
                text("LA CARTE", CGRect(x: x, y: 380, width: width, height: 90), size: 64, weight: .black, color: .systemBlue)
                for (row, line) in details.enumerated() {
                    text(line, CGRect(x: x, y: 520 + CGFloat(row) * 170, width: width, height: 160), size: 52, weight: .semibold)
                }
            case 4:
                text("COTE MARCHÉ", CGRect(x: x, y: 560, width: width, height: 90), size: 64, weight: .black, color: .systemBlue)
                text(String(format: "%.0f €", quote), CGRect(x: x, y: 700, width: width, height: 240), size: 200, weight: .black, color: .systemGreen, mono: true)
                text(name, CGRect(x: x, y: 980, width: width, height: 300), size: 52, weight: .semibold, color: .lightGray)
            default:
                text("DISPONIBLE SUR", CGRect(x: x, y: 640, width: width, height: 90), size: 60, weight: .black, color: .systemBlue)
                text("pokepoka.com", CGRect(x: x, y: 760, width: width, height: 160), size: 110, weight: .heavy)
                text("Lien en bio", CGRect(x: x, y: 960, width: width, height: 90), size: 56, weight: .semibold, color: .lightGray)
            }
        }
    }
}

/// Fetches only the 12 in-stock cards with the highest quote for the active workspace.
private struct KardsCarouselCandidateList<Row: View>: View {
    private var candidates: Query<StockItem, [StockItem]>
    private let row: (StockItem) -> Row

    init(workspace: WorkspaceScope, @ViewBuilder row: @escaping (StockItem) -> Row) {
        candidates = Query(Self.descriptor(for: workspace))
        self.row = row
    }

    var body: some View {
        ForEach(candidates.wrappedValue) { row($0) }
    }

    static func descriptor(for workspace: WorkspaceScope) -> FetchDescriptor<StockItem> {
        let predicate: Predicate<StockItem>
        switch workspace {
        case .all: predicate = #Predicate { $0.quantity > 0 }
        case .pro: predicate = #Predicate { $0.quantity > 0 && $0.isPersonal == false }
        case .perso: predicate = #Predicate { $0.quantity > 0 && $0.isPersonal == true }
        }
        var descriptor = FetchDescriptor(predicate: predicate, sortBy: [SortDescriptor(\.marketQuoteUnit, order: .reverse)])
        descriptor.fetchLimit = 12
        return descriptor
    }
}
