import SwiftUI
import SwiftData
import UIKit
import UniformTypeIdentifiers

// MARK: - KARDS v12.0 Commercial Feature Pack
// 1. Dépôt-Vente  2. Export Bilan Mensuel PDF  3. Carrousel TikTok 5 Slides  4. Backup .kards 1-Tap  5. Mystery Packs & Consommables

struct ConsignmentEntry: Identifiable, Codable {
    var id: UUID = UUID()
    var ownerName: String
    var cardName: String
    var targetPriceEUR: Double
    var commissionPercent: Double
    var isSold: Bool = false
    var createdAt: Date = Date()

    var ownerPayoutEUR: Double {
        targetPriceEUR * (1.0 - commissionPercent / 100.0)
    }

    var myCommissionEUR: Double {
        targetPriceEUR * (commissionPercent / 100.0)
    }
}

struct KardsConsignmentManagerView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    @State private var entries: [ConsignmentEntry] = []
    @State private var ownerName: String = ""
    @State private var cardName: String = ""
    @State private var priceText: String = "40"
    @State private var commPercent: Double = 20

    private let storeKey = "kards.consignments.v1"

    var body: some View {
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)

        NavigationStack {
            ZStack {
                theme.canvas.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        // Add new consignment
                        VStack(alignment: .leading, spacing: 10) {
                            Text("NOUVEAU DÉPÔT-VENTE")
                                .kardsFont(11, weight: .bold, design: .monospaced)
                                .foregroundStyle(accent)

                            TextField("Propriétaire (client / ami)", text: $ownerName)
                                .textFieldStyle(.plain)
                                .padding(11)
                                .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
                            TextField("Carte ou scellé confié", text: $cardName)
                                .textFieldStyle(.plain)
                                .padding(11)
                                .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))

                            HStack(spacing: 10) {
                                TextField("Prix €", text: $priceText)
                                    .keyboardType(.decimalPad)
                                    .textFieldStyle(.plain)
                                    .padding(11)
                                    .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))

                                Stepper("Com. \(Int(commPercent))%", value: $commPercent, in: 5...50, step: 5)
                                    .font(.caption.bold())
                            }

                            Button {
                                addEntry()
                            } label: {
                                Label("Ajouter au registre", systemImage: "plus.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(accent, in: RoundedRectangle(cornerRadius: 12))
                                    .foregroundStyle(KardsTokens.onAccent)
                            }
                            .buttonStyle(.plain)
                            .disabled(ownerName.trimmingCharacters(in: .whitespaces).isEmpty || cardName.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        .foregroundStyle(theme.textPrimary)
                        .kardsCard(theme: theme)

                        // Summary KPI
                        let active = entries.filter { !$0.isSold }
                        let totalComm = entries.filter(\.isSold).reduce(0) { $0 + $1.myCommissionEUR }
                        HStack(spacing: 12) {
                            kpiTile("EN COURS", value: "\(active.count)", accent: accent, theme: theme)
                            kpiTile("COMMISSIONS ENCAISSÉES", value: String(format: "%.2f €", totalComm), accent: KardsTokens.gain, theme: theme)
                        }

                        // List
                        ForEach(entries) { entry in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(entry.cardName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(theme.textPrimary)
                                    Text("\(entry.ownerName) · Com. \(Int(entry.commissionPercent))% · Reversement \(String(format: "%.2f €", entry.ownerPayoutEUR))")
                                        .font(.caption)
                                        .foregroundStyle(theme.textSecondary)
                                }
                                Spacer()
                                Button(entry.isSold ? "Vendu ✓" : "Marquer vendu") {
                                    toggleSold(entry.id)
                                }
                                .font(.caption.bold())
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(entry.isSold ? KardsTokens.gain.opacity(0.18) : accent.opacity(0.15), in: Capsule())
                                .foregroundStyle(entry.isSold ? KardsTokens.gain : accent)
                            }
                            .kardsCard(theme: theme, radius: 16, padding: 13)
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Dépôt-vente")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Fermer") { dismiss() } } }
            .onAppear(perform: load)
        }
    }

    private func addEntry() {
        let price = Double(priceText.replacingOccurrences(of: ",", with: ".")) ?? 0
        entries.insert(ConsignmentEntry(ownerName: ownerName, cardName: cardName, targetPriceEUR: price, commissionPercent: commPercent), at: 0)
        ownerName = ""
        cardName = ""
        save()
        KardsSoundHaptics.saleDouble()
    }

    private func toggleSold(_ id: UUID) {
        if let idx = entries.firstIndex(where: { $0.id == id }) {
            entries[idx].isSold.toggle()
            save()
            Haptics.selection()
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storeKey),
              let decoded = try? JSONDecoder().decode([ConsignmentEntry].self, from: data) else { return }
        entries = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: storeKey)
        }
    }

    private func kpiTile(_ label: String, value: String, accent: Color, theme: KardsSurfaceTheme) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).kardsFont(10, weight: .bold, design: .monospaced).foregroundStyle(theme.textSecondary)
            Text(value).font(.headline.bold().monospaced()).foregroundStyle(accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kardsCard(theme: theme, radius: 16, padding: 13)
    }
}

// MARK: - 2. Export Bilan Mensuel PDF + Backup .kards 1-Tap

struct KardsFinancialPDFAndBackupView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @Query private var items: [StockItem]
    @Query(sort: \SaleRecord.date, order: .reverse) private var sales: [SaleRecord]

    @State private var generatedPDFURL: URL? = nil
    @State private var generatedBackupURL: URL? = nil
    @State private var isWorking = false
    @State private var showRestorePicker = false
    @Environment(\.modelContext) private var modelContext
    @State private var statusMsg: String = ""

    var body: some View {
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)
        let proSales = sales.filter { !$0.isPersonal }
        let totalCA = proSales.reduce(0) { $0 + $1.grossAmountEUR }
        let totalURSSAF = totalCA * (container.urssafRatePercent / 100.0)
        let stockVal = items.filter { !$0.isPersonal && $0.quantity > 0 }.reduce(0) { $0 + $1.totalMarketValue }

        NavigationStack {
            ZStack {
                theme.canvas.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        // Bilan PDF Card
                        VStack(alignment: .leading, spacing: 12) {
                            Text("BILAN COMPTABLE PDF (BANQUE / URSSAF)")
                                .kardsFont(11, weight: .bold, design: .monospaced)
                                .foregroundStyle(accent)
                            Text("CA Brut Pro : \(String(format: "%.2f €", totalCA)) · URSSAF : \(String(format: "%.2f €", totalURSSAF)) · Stock Pro : \(String(format: "%.2f €", stockVal))")
                                .font(.subheadline)
                                .foregroundStyle(theme.textSecondary)

                            Button {
                                generatedPDFURL = renderBilanPDF(ca: totalCA, urssaf: totalURSSAF, stockVal: stockVal, salesCount: proSales.count)
                                statusMsg = generatedPDFURL != nil ? "Bilan PDF généré ✓" : "Erreur génération PDF"
                                KardsSoundHaptics.saleDouble()
                            } label: {
                                Label("Générer le Bilan PDF 1 page", systemImage: "doc.richtext.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 46)
                                    .background(accent, in: RoundedRectangle(cornerRadius: 12))
                                    .foregroundStyle(KardsTokens.onAccent)
                            }
                            .buttonStyle(.plain)

                            if let pdfURL = generatedPDFURL {
                                ShareLink(item: pdfURL) {
                                    Label("Partager / Enregistrer le PDF", systemImage: "square.and.arrow.up")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity, minHeight: 42)
                                        .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
                                        .foregroundStyle(theme.textPrimary)
                                }
                            }
                        }
                        .kardsCard(theme: theme)

                        // Backup .kards 1-Tap
                        VStack(alignment: .leading, spacing: 12) {
                            Text("SAUVEGARDE PORTABLE .KARDS (1-TAP)")
                                .kardsFont(11, weight: .bold, design: .monospaced)
                                .foregroundStyle(KardsTokens.gain)
                            Text("Exporte \(items.count) articles, \(sales.count) ventes et toutes les photos dans un fichier .kards. La restauration ajoute ce qui manque sans rien effacer. L'historique des prix et les classeurs ne sont pas inclus.")
                                .font(.subheadline)
                                .foregroundStyle(theme.textSecondary)

                            Button {
                                Task { await createBackup() }
                            } label: {
                                Label("Créer la sauvegarde .kards", systemImage: "externaldrive.badge.checkmark")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .background(KardsTokens.gain.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
                                    .foregroundStyle(KardsTokens.gain)
                            }
                            .buttonStyle(.plain)
                            .disabled(isWorking)

                            Button {
                                showRestorePicker = true
                            } label: {
                                Label("Restaurer depuis un fichier .kards", systemImage: "arrow.down.doc")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 48)
                                    .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
                                    .foregroundStyle(theme.textPrimary)
                            }
                            .buttonStyle(.plain)
                            .disabled(isWorking)

                            if isWorking { ProgressView().frame(maxWidth: .infinity) }

                            if let bURL = generatedBackupURL {
                                ShareLink(item: bURL) {
                                    Label("Exporter le fichier .kards", systemImage: "square.and.arrow.up")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity, minHeight: 42)
                                        .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
                                        .foregroundStyle(theme.textPrimary)
                                }
                            }
                        }
                        .kardsCard(theme: theme)

                        if !statusMsg.isEmpty {
                            Text(statusMsg)
                                .font(.caption.monospaced())
                                .foregroundStyle(accent)
                        }
                    }
                    .padding(16)
                }
            }
            .fileImporter(isPresented: $showRestorePicker, allowedContentTypes: [.data]) { result in
                if case .success(let url) = result {
                    Task { await restoreBackup(from: url) }
                }
            }
            .navigationTitle("Bilan et sauvegarde")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Fermer") { dismiss() } } }
        }
    }

    private func renderBilanPDF(ca: Double, urssaf: Double, stockVal: Double, salesCount: Int) -> URL? {
        let pageRect = CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("KARDS_Bilan_Pro_\(Int(Date().timeIntervalSince1970)).pdf")
        do {
            try renderer.writePDF(to: url) { ctx in
                ctx.beginPage()
                let titleAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.monospacedSystemFont(ofSize: 22, weight: .bold),
                    .foregroundColor: UIColor.black
                ]
                let subAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 12, weight: .regular),
                    .foregroundColor: UIColor.darkGray
                ]
                let bodyAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.monospacedSystemFont(ofSize: 14, weight: .medium),
                    .foregroundColor: UIColor.black
                ]
                "KARDS // BILAN COMPTABLE PRO".draw(at: CGPoint(x: 42, y: 44), withAttributes: titleAttrs)
                "Édité le \(Date().formatted(date: .long, time: .shortened))".draw(at: CGPoint(x: 42, y: 76), withAttributes: subAttrs)
                let lines = [
                    "Nombre de ventes Pro      : \(salesCount)",
                    String(format: "Chiffre d'affaires brut   : %.2f EUR", ca),
                    String(format: "Cotisations URSSAF (%.1f%%) : %.2f EUR", container.urssafRatePercent, urssaf),
                    String(format: "Résultat net après URSSAF : %.2f EUR", ca - urssaf),
                    String(format: "Valorisation Stock Pro    : %.2f EUR", stockVal)
                ]
                for (i, line) in lines.enumerated() {
                    line.draw(at: CGPoint(x: 42, y: 132 + CGFloat(i * 30)), withAttributes: bodyAttrs)
                }
            }
            return url
        } catch {
            return nil
        }
    }

    private func createBackup() async {
        isWorking = true
        defer { isWorking = false }
        do {
            let result = try await KardsBackupService.export(items: items, sales: sales)
            generatedBackupURL = result.url
            let size = ByteCountFormatter.string(fromByteCount: Int64(result.bytes), countStyle: .file)
            statusMsg = "Sauvegarde prête : \(result.itemCount) articles, \(result.saleCount) ventes, \(result.photoCount) photos (\(size))."
            Haptics.success()
        } catch {
            statusMsg = "Sauvegarde impossible : \(error.localizedDescription)"
            Haptics.error()
        }
    }

    private func restoreBackup(from url: URL) async {
        isWorking = true
        defer { isWorking = false }
        do {
            let result = try await KardsBackupService.restore(from: url, context: modelContext)
            statusMsg = "Restauration terminée : \(result.itemsAdded) articles ajoutés, \(result.itemsSkipped) déjà présents, \(result.salesAdded) ventes, \(result.photosAdded) photos."
            Haptics.success()
        } catch {
            statusMsg = "Restauration impossible : \(error.localizedDescription)"
            Haptics.error()
        }
    }
}

// MARK: - 3. Générateur Carrousel TikTok 5 Slides + Mystery Packs Pro

struct KardsCarouselAndMysteryPackView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \StockItem.marketQuoteUnit, order: .reverse) private var items: [StockItem]

    @State private var selectedTab: Int = 0
    @State private var selectedCardId: UUID? = nil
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
                theme.canvas.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        Picker("Outil", selection: $selectedTab) {
                            Text("Carrousel TikTok").tag(0)
                            Text("Mystery Packs Pro").tag(1)
                        }
                        .pickerStyle(.segmented)

                        if selectedTab == 0 {
                            let candidates = items.filter { $0.quantity > 0 }.prefix(12)
                            VStack(alignment: .leading, spacing: 12) {
                                Text("CARROUSEL TIKTOK 5 IMAGES 9:16")
                                    .kardsFont(11, weight: .bold, design: .monospaced)
                                    .foregroundStyle(accent)

                                ForEach(Array(candidates)) { card in
                                    Button {
                                        selectedCardId = card.id
                                        Task {
                                            generatedSlideURLs = await renderCarousel(for: card)
                                            KardsSoundHaptics.bigHitCrescendo()
                                        }
                                    } label: {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(card.name).font(.subheadline.weight(.semibold)).foregroundStyle(theme.textPrimary).lineLimit(1)
                                                Text("\(card.setName) · \(String(format: "%.0f €", card.marketQuoteUnit))").font(.caption).foregroundStyle(theme.textSecondary)
                                            }
                                            Spacer()
                                            Image(systemName: selectedCardId == card.id ? "checkmark.circle.fill" : "photo.badge.plus")
                                                .foregroundStyle(accent)
                                        }
                                        .padding(10)
                                        .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
                                    }
                                    .buttonStyle(.plain)
                                }

                                if !generatedSlideURLs.isEmpty {
                                    ShareLink(items: generatedSlideURLs) {
                                        Label("Exporter les \(generatedSlideURLs.count) images du carrousel", systemImage: "square.and.arrow.up")
                                            .font(.subheadline.weight(.semibold))
                                            .frame(maxWidth: .infinity, minHeight: 48)
                                            .background(accent, in: RoundedRectangle(cornerRadius: 12))
                                            .foregroundStyle(KardsTokens.onAccent)
                                    }
                                }
                            }
                            .kardsCard(theme: theme)
                        } else {
                            let revenue = packCount * packPriceEUR
                            let totalCost = chaseValueEUR + max(0, packCount - 1) * avgFloorEUR + packCount * 0.65
                            let urssaf = revenue * (container.urssafRatePercent / 100.0)
                            let net = revenue - totalCost - urssaf
                            let evPerPack = (chaseValueEUR + max(0, packCount - 1) * avgFloorEUR) / max(1, packCount)

                            VStack(alignment: .leading, spacing: 12) {
                                Text("CALCULATEUR MYSTERY PACKS ÉQUILIBRÉS")
                                    .kardsFont(11, weight: .bold, design: .monospaced)
                                    .foregroundStyle(accent)

                                Stepper("Nombre de packs : \(Int(packCount))", value: $packCount, in: 5...100, step: 5)
                                Stepper("Prix de vente : \(Int(packPriceEUR)) €", value: $packPriceEUR, in: 5...100, step: 1)
                                Stepper("Gros Hit (Chase) : \(Int(chaseValueEUR)) €", value: $chaseValueEUR, in: 20...500, step: 10)
                                Stepper("Valeur moyenne autres : \(String(format: "%.1f €", avgFloorEUR))", value: $avgFloorEUR, in: 2...50, step: 0.5)

                                KardsOpticalDivider(theme: theme)

                                HStack {
                                    Text("Espérance moyenne / pack (EV)")
                                    Spacer()
                                    Text(String(format: "%.2f €", evPerPack)).bold().monospaced()
                                }
                                HStack {
                                    Text("CA Total (\(Int(packCount)) packs)")
                                    Spacer()
                                    Text(String(format: "%.0f €", revenue)).bold().monospaced()
                                }
                                HStack {
                                    Text("Bénéfice Net après URSSAF + sleeves")
                                    Spacer()
                                    Text(String(format: "%+.2f €", net))
                                        .bold().monospaced()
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
        let stamp = Int(Date().timeIntervalSince1970)
        var urls: [URL] = []
        for index in 1...5 {
            let image = Self.slide(index: index, name: item.name, quote: item.marketQuoteUnit, details: details, photo: photo)
            guard let data = image.pngData() else { continue }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("KARDS_Carrousel_\(stamp)_\(index).png")
            if (try? data.write(to: url)) != nil { urls.append(url) }
        }
        return urls
    }

    private static func slide(index: Int, name: String, quote: Double, details: [String], photo: UIImage?) -> UIImage {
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
