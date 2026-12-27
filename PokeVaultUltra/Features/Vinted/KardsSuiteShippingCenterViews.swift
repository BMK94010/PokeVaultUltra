import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import Photos
import UIKit

// MARK: - 7. Shipping Center (Multi-PDF 10x15 + Pick-List + 4-Step Post-Sale)

struct VintedShippingCenterView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.kards) private var k
    @Environment(AppContainer.self) private var container

    let items: [StockItem]
    let parcels: [Parcel]

    @State private var showPDFImporter = false
    @State private var detectedLabels: [DetectedLabelInfo] = []
    @State private var combinedPDFURL: URL? = nil
    @State private var pickedIds: Set<UUID> = []

    private var pendingParcels: [Parcel] {
        parcels.filter { $0.status != .delivered }
            .sorted { ($0.shipByDate ?? .distantFuture) < ($1.shipByDate ?? .distantFuture) }
    }

    var body: some View {
        NavigationStack {
            KardsScreen("Centre d'Expédition", spacing: KardsMetrics.s4) {
                VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                    KardsSection("Bordereaux thermiques 10×15 en lot")
                    KardsButton("Choisir des PDF (jusqu'à 20)", icon: "doc.badge.plus", kind: .primary) {
                        showPDFImporter = true
                    }
                    if !detectedLabels.isEmpty {
                        ForEach(detectedLabels) { info in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(info.sourceURL.lastPathComponent).kardsText(.bodyStrong).lineLimit(1)
                                    Text("\(info.carrier) · \(info.pageCount) p.\(info.trackingCandidate.map { " · Suivi \($0)" } ?? "")")
                                        .kardsText(.caption).foregroundStyle(k.textMuted)
                                }
                                Spacer()
                            }
                        }
                        if let outURL = combinedPDFURL {
                            ShareLink(item: outURL) {
                                Label("Imprimer ou partager le PDF 100×150", systemImage: "printer.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(KardsProminentStyle())
                        }
                    }
                }
                .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)

                VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                    KardsSection("Pick-List & Parcours Post-Vente (\(pendingParcels.count))")
                    if pendingParcels.isEmpty {
                        KardsEmptyState(title: "Aucun colis à préparer", message: "Tes prochaines ventes Vinted et Cardmarket apparaîtront ici.")
                    } else {
                        ForEach(pendingParcels) { parcel in
                            VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                                HStack {
                                    Button {
                                        if pickedIds.contains(parcel.id) { pickedIds.remove(parcel.id) } else { pickedIds.insert(parcel.id) }
                                    } label: {
                                        Image(systemName: pickedIds.contains(parcel.id) ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(pickedIds.contains(parcel.id) ? k.gain : k.textMuted)
                                    }
                                    .accessibilityLabel("Pointer le colis")
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(parcel.saleSummary.isEmpty ? "Colis" : parcel.saleSummary).kardsText(.bodyStrong)
                                        Text("\(parcel.carrier) · \(parcel.recipientName) · \(parcel.status.label)")
                                            .kardsText(.caption).foregroundStyle(k.textMuted)
                                    }
                                    Spacer()
                                }
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        postSaleStep(parcel, stage: "thanked", title: "1. Merci",
                                                     msg: "Bonjour \(parcel.recipientName) ! Merci beaucoup pour votre achat. Je prépare votre commande avec soin sous sleeve + toploader !")
                                        postSaleStep(parcel, stage: "packedSent", title: "2. Emballé",
                                                     msg: "Votre colis est bien emballé et protégé (sleeve + toploader + carton rigide). Je le dépose au point relais très vite !")
                                        postSaleStep(parcel, stage: "shippedSent", title: "3. Déposé",
                                                     msg: "C'est déposé chez \(parcel.carrier) ! Bonne réception et n'hésitez pas à me prévenir dès l'arrivée.")
                                        postSaleStep(parcel, stage: "reviewAsked", title: "4. Avis 5★",
                                                     msg: "Bonjour ! Votre colis semble bien arrivé. Si tout est parfait, un petit avis 5★ m'aide énormément. Merci encore !")
                                    }
                                }
                            }
                            .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
                        }
                    }
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
            .fileImporter(isPresented: $showPDFImporter, allowedContentTypes: [.pdf], allowsMultipleSelection: true) { result in
                guard case .success(let picked) = result else { return }
                let urls = Array(picked.prefix(20))
                detectedLabels = urls.compactMap { BatchLabelService.inspect(url: $0) }
                combinedPDFURL = BatchLabelService.buildCombinedThermal10x15PDF(from: urls)
                if combinedPDFURL != nil {
                    container.showKardsToast("\(detectedLabels.count) bordereau\(detectedLabels.count > 1 ? "x recadrés" : " recadré") en 10×15")
                }
            }
        }
    }

    private func postSaleStep(_ parcel: Parcel, stage: String, title: String, msg: String) -> some View {
        let done = parcel.postSaleStageRaw == stage
        return KardsChip(title, isSelected: done) {
            parcel.postSaleStageRaw = stage
            if stage == "packedSent" && parcel.status == .toPrepare { parcel.status = .packed }
            if stage == "shippedSent" { parcel.status = .shipped; parcel.shippedAt = Date() }
            if stage == "reviewAsked" { parcel.status = .delivered; parcel.deliveredAt = Date() }
            KardsPersistence.save(modelContext)
            UIPasteboard.general.string = msg
            Haptics.success()
            container.showKardsToast("Message « \(title) » copié")
        }
    }
}

// MARK: - 8. Photo Order + Export to "KARDS Vinted" iOS Album

struct VintedPhotoOrderView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.kards) private var k
    @Environment(AppContainer.self) private var container

    let items: [StockItem]
    @State private var selectedItemId: UUID? = nil
    @State private var orderedSlots: [String] = ["Recto", "Verso", "Coin haut gauche", "Coin haut droit", "Coin bas gauche", "Coin bas droit", "Effet holo"]

    var body: some View {
        let active = items.first(where: { $0.id == selectedItemId }) ?? items.first
        NavigationStack {
            KardsScreen("Ordre des Photos", spacing: KardsMetrics.s4) {
                if let item = active {
                    VStack(alignment: .leading, spacing: KardsMetrics.s3) {
                        Picker("Article", selection: itemPickerBinding(defaultId: item.id)) {
                            ForEach(items.prefix(30)) { it in Text(it.name).tag(it.id) }
                        }.pickerStyle(.menu)

                        HStack(spacing: KardsMetrics.s2) {
                            KardsChip("Preset Carte", isSelected: false) {
                                orderedSlots = ["Recto", "Verso", "Coin HG", "Coin HD", "Coin BG", "Coin BD", "Brillance"]
                            }
                            KardsChip("Preset Scellé (à plat)", isSelected: false) {
                                orderedSlots = ["Face avant", "Face arrière", "Scellage plastique", "Angles", "Code-barres"]
                            }
                        }

                        ForEach(Array(orderedSlots.enumerated()), id: \.offset) { idx, label in
                            HStack {
                                Text("\(idx + 1). \(label)").kardsText(.bodyStrong).foregroundStyle(k.text)
                                Spacer()
                                if idx > 0 {
                                    Button {
                                        orderedSlots.swapAt(idx, idx - 1)
                                    } label: { Image(systemName: "arrow.up") }
                                    .accessibilityLabel("Monter")
                                }
                                if idx < orderedSlots.count - 1 {
                                    Button {
                                        orderedSlots.swapAt(idx, idx + 1)
                                    } label: { Image(systemName: "arrow.down") }
                                    .accessibilityLabel("Descendre")
                                }
                            }
                            .kardsCard(padding: KardsMetrics.s2, radius: KardsMetrics.rS)
                        }

                        KardsButton("Enregistrer et exporter vers l'album KARDS Vinted", icon: "photo.on.rectangle.angled", kind: .primary) {
                            item.vintedPhotoOrderRaw = orderedSlots.joined(separator: "|")
                            KardsPersistence.save(modelContext)
                            exportPhotoToKardsAlbum(item: item)
                        }
                    }
                    .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
                } else {
                    KardsEmptyState(title: "Aucun article", message: "Ajoute une carte ou un scellé pour organiser ses photos Vinted.")
                }
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
        }
    }

    private func itemPickerBinding(defaultId: UUID) -> Binding<UUID> {
        Binding(
            get: { selectedItemId ?? defaultId },
            set: { newId in
                selectedItemId = newId
                if let found = items.first(where: { $0.id == newId }), !found.vintedPhotoOrderRaw.isEmpty {
                    orderedSlots = found.vintedPhotoOrderRaw.split(separator: "|").map(String.init)
                }
            }
        )
    }

    private func exportPhotoToKardsAlbum(item: StockItem) {
        guard let filename = item.localImageFilename else {
            container.showKardsToast("Ordre sauvegardé (ajoute une photo locale pour l'exporter)")
            return
        }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let url = docs.appendingPathComponent("PokeVaultLocalPhotos").appendingPathComponent(filename)
        guard let image = UIImage(contentsOfFile: url.path) else {
            container.showKardsToast("Ordre sauvegardé")
            return
        }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }) { ok, _ in
                Task { @MainActor in
                    container.showKardsToast(ok ? "Photo exportée dans Photos (ordre sauvegardé)" : "Ordre sauvegardé")
                }
            }
        }
    }
}

// MARK: - 9. Pro Accounting Suite (Sequential Invoices + 3 Legal Ledgers + Export Analyzer)

struct AccountingSuiteView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.kards) private var k
    @Environment(AppContainer.self) private var container

    let items: [StockItem]
    let sales: [SaleRecord]

    @State private var store = KardsSuiteStore.shared
    @State private var exportText = ""
    @State private var analysis: ExportAnalysisSummary? = nil
    @State private var shareURL: URL? = nil

    private var proSales: [SaleRecord] { sales.filter { !$0.isPersonal } }
    private var proProfile: VintedShopProfile {
        store.state.shopProfiles.first(where: { !$0.isPersonal }) ?? store.state.shopProfiles[0]
    }

    var body: some View {
        NavigationStack {
            KardsScreen("Factures et registres", spacing: KardsMetrics.s4) {
                // 3 Legal Ledgers
                VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                    KardsSection("3 Registres Pro (CSV)", subtitle: "Outil d'aide à la gestion — ne remplace pas un expert-comptable.")
                    HStack(spacing: KardsMetrics.s2) {
                        KardsButton("Recettes", icon: "list.bullet.rectangle", kind: .secondary) {
                            shareURL = LegalInvoiceAndLedgerService.exportReceiptsBookCSV(sales: sales)
                        }
                        KardsButton("Achats", icon: "cart", kind: .secondary) {
                            shareURL = LegalInvoiceAndLedgerService.exportPurchasesBookCSV(items: items)
                        }
                        KardsButton("Police (\(store.state.policeLedger.count))", icon: "book.closed", kind: .secondary) {
                            shareURL = LegalInvoiceAndLedgerService.exportPoliceLedgerCSV(entries: store.state.policeLedger)
                        }
                    }
                    if let shareURL {
                        ShareLink(item: shareURL) {
                            Label("Partager \(shareURL.lastPathComponent)", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(KardsProminentStyle())
                    }
                }
                .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)

                // Sequential Invoices
                VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                    KardsSection("Factures Pro séquentielles (\(proSales.count))")
                    ForEach(proSales.prefix(20)) { sale in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(sale.itemName).kardsText(.bodyStrong).lineLimit(1)
                                Text("\(sale.invoiceNumber ?? "Non facturée") · \(sale.grossAmountEUR.formattedEUR()) · \(sale.channel.rawValue)")
                                    .kardsText(.caption).foregroundStyle(k.textMuted)
                            }
                            Spacer()
                            Button(sale.invoiceNumber == nil ? "Émettre PDF" : "PDF") {
                                let num: String
                                if let existing = sale.invoiceNumber {
                                    num = existing
                                } else {
                                    num = store.nextInvoiceNumber(prefix: proProfile.invoicePrefix, date: sale.date)
                                    sale.invoiceNumber = num
                                    sale.invoiceIssuedAt = Date()
                                    KardsPersistence.save(modelContext)
                                }
                                shareURL = LegalInvoiceAndLedgerService.generateInvoicePDF(sale: sale, profile: proProfile, invoiceNumber: num)
                                container.showKardsToast("Facture \(num) prête")
                            }
                            .buttonStyle(KardsQuietStyle()).controlSize(.small)
                        }
                        .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
                    }
                }

                // Vinted / Cardmarket Export Analyzer
                VStack(alignment: .leading, spacing: KardsMetrics.s2) {
                    KardsSection("Analyseur d'export Vinted / Cardmarket")
                    TextEditor(text: $exportText)
                        .frame(minHeight: 90)
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(k.line))
                    KardsButton("Analyser le relevé", icon: "waveform.path.ecg", kind: .primary) {
                        let existingRefs = Set(sales.compactMap { $0.vintedOrderRef?.uppercased() })
                        analysis = VintedExportAnalyzer.parse(rawText: exportText, existingOrderRefs: existingRefs)
                    }
                    if let analysis {
                        Text("\(analysis.newSalesCount) nouvelle(s) vente(s) · \(analysis.duplicateCount) doublon(s) · Total \(analysis.totalGrossEUR.formattedEUR())")
                            .kardsText(.bodyStrong).foregroundStyle(k.gain)
                    }
                }
                .kardsCard(padding: KardsMetrics.s3, radius: KardsMetrics.rM)
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } } }
        }
    }
}
