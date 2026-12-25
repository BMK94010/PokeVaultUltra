import SwiftUI
import SwiftData
import UIKit
import UniformTypeIdentifiers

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
                                .kardsFont(11, weight: .bold)
                                .foregroundStyle(accent)

                            TextField("Propriétaire (client / ami)", text: $ownerName)
                                .textFieldStyle(.plain)
                                .padding(11)
                                .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                            TextField("Carte ou scellé confié", text: $cardName)
                                .textFieldStyle(.plain)
                                .padding(11)
                                .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))

                            HStack(spacing: 10) {
                                TextField("Prix €", text: $priceText)
                                    .keyboardType(.decimalPad)
                                    .textFieldStyle(.plain)
                                    .padding(11)
                                    .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))

                                Stepper("Com. \(Int(commPercent))%", value: $commPercent, in: 5...50, step: 5)
                                    .font(.footnote.bold())
                            }

                            Button {
                                addEntry()
                            } label: {
                                Label("Ajouter au registre", systemImage: "plus.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(accent, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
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
                                        .font(.footnote)
                                        .foregroundStyle(theme.textSecondary)
                                }
                                Spacer()
                                Button(entry.isSold ? "Vendu ✓" : "Marquer vendu") {
                                    toggleSold(entry.id)
                                }
                                .font(.footnote.bold())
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
            Text(label).kardsFont(10, weight: .bold).foregroundStyle(theme.textSecondary)
            Text(value).font(.headline.bold().monospacedDigit()).foregroundStyle(accent)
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
        let totalURSSAF = totalCA * (container.effectiveTaxRatePercent / 100.0)
        let stockVal = items.filter { !$0.isPersonal && $0.quantity > 0 }.reduce(0) { $0 + $1.totalMarketValue }

        NavigationStack {
            ZStack {
                theme.canvas.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        // Bilan PDF Card
                        VStack(alignment: .leading, spacing: 12) {
                            Text("BILAN COMPTABLE PDF (BANQUE / URSSAF)")
                                .kardsFont(11, weight: .bold)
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
                                    .background(accent, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                                    .foregroundStyle(KardsTokens.onAccent)
                            }
                            .buttonStyle(.plain)

                            if let pdfURL = generatedPDFURL {
                                ShareLink(item: pdfURL) {
                                    Label("Partager / Enregistrer le PDF", systemImage: "square.and.arrow.up")
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity, minHeight: 42)
                                        .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                                        .foregroundStyle(theme.textPrimary)
                                }
                            }
                        }
                        .kardsCard(theme: theme)

                        // Backup .kards 1-Tap
                        VStack(alignment: .leading, spacing: 12) {
                            Text("SAUVEGARDE PORTABLE .KARDS (1-TAP)")
                                .kardsFont(11, weight: .bold)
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
                                    .background(KardsTokens.gain.opacity(0.18), in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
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
                                    .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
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
                                        .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                                        .foregroundStyle(theme.textPrimary)
                                }
                            }
                        }
                        .kardsCard(theme: theme)

                        if !statusMsg.isEmpty {
                            Text(statusMsg)
                                .font(.footnote.monospacedDigit())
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
                    String(format: "Cotisations URSSAF (%.1f%%) : %.2f EUR", container.effectiveTaxRatePercent, urssaf),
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
