import SwiftUI
import SwiftData
import CoreImage.CIFilterBuiltins
import CryptoKit

/// SOTA Digital Twin QR Identity + Universal CSV Migration (Cardmarket / Collectr / PokéCardex) + AES-256-GCM Backup
struct DigitalTwinAndMigrationView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(
        filter: #Predicate<StockItem> { $0.quantity > 0 },
        sort: \StockItem.marketQuoteUnit,
        order: .reverse
    ) private var activeStock: [StockItem]

    private static let ciContext = CIContext()

    private struct DigitalTwinKey: Hashable {
        let id: UUID
        let name: String
        let setName: String
        let cardNumber: String?
        let condition: String
        let language: String
        let quote: Double

        init(_ item: StockItem) {
            id = item.id
            name = item.name
            setName = item.setName
            cardNumber = item.cardNumber
            condition = item.condition.rawValue
            language = item.language.rawValue
            quote = item.marketQuoteUnit
        }
    }

    private struct DigitalTwinRender {
        let key: DigitalTwinKey
        let hash: String
        let qr: UIImage?
    }

    enum ExportFormat: String, CaseIterable, Identifiable {
        case cardmarket = "Cardmarket CSV"
        case collectr = "Collectr / PokéCardex CSV"
        case excelFull = "Excel Complet (PRU + Cote + Emplacement)"
        var id: String { rawValue }
    }

    @State private var selectedItemId: UUID?
    @State private var exportFormat: ExportFormat = .excelFull
    @State private var backupPassword: String = ""
    @State private var shareFileURL: URL?
    @State private var statusMessage: String?
    @State private var twinRender: DigitalTwinRender?

    var body: some View {
        let active = activeStock
        let selectedCard = active.first { $0.id == selectedItemId } ?? active.first
        let twinKey = selectedCard.map(DigitalTwinKey.init)
        NavigationStack {
            List {
                Group {
                // 1. Digital Twin QR
                Section("Carte d'Identité Numérique (Digital Twin QR)") {
                    if let card = selectedCard {
                        Picker("Carte du coffre", selection: Binding(
                            get: { card.id },
                            set: { selectedItemId = $0 }
                        )) {
                            ForEach(active.prefix(50)) { item in
                                Text("\(item.name) (\(item.setName))").tag(item.id)
                            }
                        }

                        if let render = twinRender, render.key == twinKey, let qr = render.qr {
                            HStack(spacing: 14) {
                                Image(uiImage: qr)
                                    .interpolation(.none)
                                    .resizable()
                                    .frame(width: 112, height: 112)
                                    .background(Color.white)
                                    .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(card.name).font(KardsFont.cardTitle)
                                    Text("\(card.setName) \(card.cardNumber.map { "#\($0)" } ?? "")")
                                        .font(KardsFont.caption).foregroundStyle(KardsTokens.textSecondary)
                                    Text("Cote : \(card.marketQuoteUnit.formattedEUR())")
                                        .font(KardsFont.caption).foregroundStyle(KardsTokens.gain)
                                    Text("ID : \(render.hash.prefix(12))")
                                        .font(.system(.caption2))
                                        .foregroundStyle(KardsTokens.textSecondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    } else {
                        Text("Ajoute au moins une carte au stock pour générer son Digital Twin QR.")
                            .font(KardsFont.caption).foregroundStyle(KardsTokens.textSecondary)
                    }
                }

                // 2. Universal Migration CSV
                Section("Migration & Export Universel (Cardmarket / Collectr / Excel)") {
                    Picker("Format CSV", selection: $exportFormat) {
                        ForEach(ExportFormat.allCases) { f in
                            Text(f.rawValue).tag(f)
                        }
                    }
                    Button {
                        exportCSV()
                    } label: {
                        Label("Exporter les \(active.count) articles (\(exportFormat.rawValue))", systemImage: "square.and.arrow.up")
                            .font(KardsFont.cardTitle)
                            .foregroundStyle(KardsTokens.accent())
                    }
                }

                // 3. AES-256-GCM Encrypted Backup
                Section("Sauvegarde Chiffrée AES-256-GCM (CryptoKit)") {
                    SecureField("Mot de passe de chiffrement du coffre", text: $backupPassword)
                    Button {
                        exportEncryptedVault()
                    } label: {
                        Label("Générer Backup Chiffré (.pvault)", systemImage: "lock.shield.fill")
                            .font(KardsFont.cardTitle)
                            .foregroundStyle(KardsTokens.gain)
                    }
                    .disabled(backupPassword.count < 4)
                }

                if let msg = statusMessage {
                    Section {
                        Text(msg).font(KardsFont.caption).foregroundStyle(KardsTokens.gain)
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Export et migration")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .sheet(item: Binding(
                get: { shareFileURL.map { ShareableURL(url: $0) } },
                set: { if $0 == nil { shareFileURL = nil } }
            )) { ShareSheet(activityItems: [$0.url]) }
            .onChange(of: twinKey, initial: true) {
                refreshDigitalTwin(for: selectedCard)
            }
        }
    }

    private func refreshDigitalTwin(for card: StockItem?) {
        guard let card else {
            twinRender = nil
            return
        }
        let hash = digitalTwinHash(for: card)
        twinRender = DigitalTwinRender(key: DigitalTwinKey(card), hash: hash, qr: generateDigitalTwinQR(for: card, hash: hash))
    }

    private func digitalTwinHash(for item: StockItem) -> String {
        let payload = "\(item.id.uuidString)|\(item.name)|\(item.setName)|\(item.cardNumber ?? "")"
        let digest = SHA256.hash(data: Data(payload.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func generateDigitalTwinQR(for item: StockItem, hash: String) -> UIImage? {
        let payload = """
        POKEVAULT-TWIN
        Card: \(item.name)
        Set: \(item.setName) #\(item.cardNumber ?? "-")
        Cond: \(item.condition.rawValue) | Lang: \(item.language.rawValue.uppercased())
        Quote: \(String(format: "%.2f EUR", item.marketQuoteUnit))
        SHA256: \(hash.prefix(16))
        """
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let cg = Self.ciContext.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    private func exportCSV() {
        let active = activeStock
        var lines: [String] = []
        switch exportFormat {
        case .cardmarket:
            lines.append("Name,Set,Number,Language,Condition,Quantity,Price_EUR")
            for i in active {
                lines.append("\"\(i.name)\",\"\(i.setName)\",\"\(i.cardNumber ?? "")\",\(i.language.rawValue),\(i.condition.rawValue),\(i.quantity),\(String(format: "%.2f", i.targetSalePriceUnit))")
            }
        case .collectr:
            lines.append("Product Name,Set,Card Number,Variance,Grade,Quantity,Market Price")
            for i in active {
                lines.append("\"\(i.name)\",\"\(i.setName)\",\"\(i.cardNumber ?? "")\",\(i.variant.rawValue),Ungraded,\(i.quantity),\(String(format: "%.2f", i.marketQuoteUnit))")
            }
        case .excelFull:
            lines.append("Workspace;Nom;Extension;Numero;Langue;Etat;Qte;PRU_EUR;Cote_EUR;PrixVente_EUR;Emplacement")
            for i in active {
                lines.append("\(i.isPersonal ? "Perso" : "Pro");\(i.name);\(i.setName);\(i.cardNumber ?? "");\(i.language.rawValue);\(i.condition.rawValue);\(i.quantity);\(String(format: "%.2f", i.purchasePriceUnit));\(String(format: "%.2f", i.marketQuoteUnit));\(String(format: "%.2f", i.targetSalePriceUnit));\(i.storageLocation)")
            }
        }
        let filename = "PokeVault_Export_\(Int(Date().timeIntervalSince1970)).csv"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        try? lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        shareFileURL = url
        statusMessage = "Export CSV généré (\(active.count) lignes)."
        Haptics.notification(.success)
    }

    private func exportEncryptedVault() {
        let rows = activeStock.map { item -> [String: String] in
            [
                "id": item.id.uuidString,
                "name": item.name,
                "set": item.setName,
                "number": item.cardNumber ?? "",
                "qty": "\(item.quantity)",
                "pru": String(format: "%.2f", item.purchasePriceUnit),
                "quote": String(format: "%.2f", item.marketQuoteUnit),
                "workspace": item.isPersonal ? "perso" : "pro"
            ]
        }
        guard let json = try? JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted]) else { return }
        do {
            let encrypted = try EncryptedBackupService.encrypt(plaintext: json, password: backupPassword)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("PokeVault_Encrypted_AES256.pvault")
            try encrypted.write(to: url, options: .atomic)
            shareFileURL = url
            statusMessage = "Backup chiffré AES-256-GCM prêt (\(max(1, encrypted.count / 1024)) Ko)."
            Haptics.notification(.success)
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}
