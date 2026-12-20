import SwiftUI
import SwiftData
import UIKit

// MARK: - Écran Visuel Sourcing Corée (KR) & Import Stock PRO (v7.1)

struct KRSourcingHubView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var jsonInput: String = ""
    @State private var records: [KRMarketCardRecord] = []
    @State private var report: KRMarketImportReport? = nil
    @State private var onlyBuyDecisions: Bool = false
    @State private var errorMessage: String? = nil
    @State private var importedIDs: Set<String> = []
    @State private var toastMessage: String? = nil

    private var displayedRecords: [KRMarketCardRecord] {
        onlyBuyDecisions
            ? records.filter { $0.buyDecision.uppercased() == "ACHETER" }
            : records
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    // Input Card
                    VStack(alignment: .leading, spacing: 10) {
                        KardsSection("Importer Base Coréenne (KR)", subtitle: "Colle le JSON généré par ton analyse photos Bunjang KR")
                        HStack(spacing: 8) {
                            Button {
                                if let clip = UIPasteboard.general.string {
                                    jsonInput = clip
                                    parseJSON()
                                }
                            } label: {
                                Label("Coller JSON", systemImage: "doc.on.clipboard")
                                    .font(.footnote.bold())
                                    .foregroundStyle(KardsTokens.onAccent)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                            }
                            Button {
                                loadDemoKRBatch()
                            } label: {
                                Label("Exemple KR", systemImage: "sparkles")
                                    .font(.footnote.bold())
                                    .foregroundStyle(KardsTokens.text)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 10)
                                    .background(KardsTokens.surfaceElevated, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                            }
                        }

                        TextEditor(text: $jsonInput)
                            .frame(height: 90)
                            .font(.footnote.monospacedDigit())
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .background(KardsTokens.canvas.opacity(0.6), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))

                        Button {
                            parseJSON()
                        } label: {
                            Label("Analyser & Filtrer 100 % KR", systemImage: "checkmark.shield.fill")
                                .font(.subheadline.bold())
                                .foregroundStyle(KardsTokens.onAccent)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(KardsTokens.gain, in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                        }
                        .disabled(jsonInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        if let err = errorMessage {
                            Text(err)
                                .font(.footnote)
                                .foregroundStyle(KardsTokens.loss)
                        }
                    }
                    .kardsCard()

                    // KPI Summary
                    if let rep = report {
                        HStack(spacing: 10) {
                            KardsStatTile(label: "Cartes KR", value: "\(rep.validKRCount)", delta: "\(rep.skippedNonKR) non-KR rejetées", tint: KardsTokens.accent())
                            KardsStatTile(
                                label: "À Acheter",
                                value: "\(rep.buyRecommendedCount)",
                                delta: String(format: "+%.2f € profit", rep.totalEstimatedProfitEUR).replacingOccurrences(of: ".", with: ","),
                                tint: KardsTokens.gain
                            )
                        }

                        Toggle("Afficher uniquement les cartes ACHETER", isOn: $onlyBuyDecisions)
                            .font(.footnote.bold())
                            .padding(.horizontal, 4)
                    }

                    // Cards List
                    ForEach(displayedRecords) { card in
                        krCardRow(card)
                    }
                }
                .padding(16)
            }
            .background(KardsBackdrop(accent: KardsTokens.warning))
            .navigationTitle("Sourcing Corée")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .overlay(alignment: .top) {
                if let toast = toastMessage {
                    Text(toast)
                        .font(.footnote.bold())
                        .foregroundStyle(KardsTokens.onAccent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(KardsTokens.gain.opacity(0.95), in: Capsule())
                        .padding(.top, 8)
                }
            }
        }
    }

    private func krCardRow(_ card: KRMarketCardRecord) -> some View {
        let isBuy = card.buyDecision.uppercased() == "ACHETER"
        let isImported = importedIDs.contains(card.listingId)
        let decisionColor: Color = isBuy ? KardsTokens.gain : (card.buyDecision.uppercased().contains("NEGOCIER") ? KardsTokens.warning : KardsTokens.loss)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                if let urlStr = card.photoFrontUrl, let url = URL(string: urlStr) {
                    AsyncImage(url: url) { img in
                        img.resizable().scaledToFill()
                    } placeholder: {
                        KardsTokens.surfaceElevated
                    }
                    .frame(width: 54, height: 74)
                    .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(card.cardNameFr ?? card.cardNameEn ?? card.cardNameKr)
                            .font(.subheadline.bold())
                            .foregroundStyle(KardsTokens.text)
                            .lineLimit(1)
                        Spacer()
                        KardsPill(text: card.buyDecision, tint: decisionColor, showDot: false)
                    }
                    Text("\(card.cardNameKr) · \(card.setCode ?? "KR") \(card.cardNumber ?? "") · \(card.rarity ?? "")")
                        .font(.caption)
                        .foregroundStyle(KardsTokens.textSecondary)

                    HStack(spacing: 8) {
                        KardsPill(text: "État \(card.conditionGrade)", tint: KardsTokens.warning, showDot: false)
                        Text("Rendu : \(formatEUR(card.landedCostEur))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(KardsTokens.textSecondary)
                        Text("Cote : \(formatEUR(card.adjustedQuoteEur))")
                            .font(.caption.bold().monospacedDigit())
                            .foregroundStyle(KardsTokens.text)
                    }

                    Text("Profit : \(formatSignedEUR(card.netProfitEur)) (\(String(format: "%+.0f%%", card.roiPercent))) · Vendeur \(card.sellerName)")
                        .font(.footnote.bold().monospacedDigit())
                        .foregroundStyle(card.netProfitEur >= 0 ? KardsTokens.gain : KardsTokens.loss)
                }
            }

            if let notes = card.conditionNotes, !notes.isEmpty {
                Text(notes)
                    .font(.caption)
                    .foregroundStyle(KardsTokens.textSecondary)
            }

            Button {
                importIntoProStock(card)
            } label: {
                Label(isImported ? "Déjà importé en Stock PRO ✓" : "Importer en Stock PRO (Coréen)", systemImage: isImported ? "checkmark.circle.fill" : "plus.circle.fill")
                    .font(.footnote.bold())
                    .foregroundStyle(KardsTokens.onAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(isImported ? KardsTokens.textSecondary : KardsTokens.accent(), in: RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
            }
            .disabled(isImported)
        }
        .kardsCard(padding: 13, radius: 16)
    }

    private func parseJSON() {
        errorMessage = nil
        guard let data = jsonInput.data(using: .utf8) else { return }
        do {
            let (valid, rep) = try KRMarketImportService.decodeAndValidate(from: data)
            records = valid
            report = rep
            Haptics.success()
        } catch {
            errorMessage = "JSON invalide : \(error.localizedDescription)"
            Haptics.error()
        }
    }

    private func importIntoProStock(_ card: KRMarketCardRecord) {
        let condition: CardCondition = switch card.conditionGrade.uppercased() {
        case "MT", "M": .mint
        case "NM": .nearMint
        case "EX": .excellent
        case "GD": .good
        case "LP": .lightPlayed
        case "PL": .played
        case "PO": .poor
        default: .nearMint
        }

        let item = StockItem(
            stockBucket: .binderKR,
            itemType: .singleCard,
            name: card.cardNameFr ?? card.cardNameEn ?? card.cardNameKr,
            setName: card.setCode ?? "Coréen KR",
            cardNumber: card.cardNumber,
            rarity: card.rarity,
            imageURLString: card.photoFrontUrl,
            language: .kr,
            condition: condition,
            quantity: 1,
            purchasePriceUnit: max(0, card.landedCostEur),
            purchaseSource: "Bunjang KR · \(card.sellerName)",
            targetSalePriceUnit: max(0, card.adjustedQuoteEur),
            marketQuoteUnit: max(0, card.adjustedQuoteEur),
            notes: "ID \(card.listingId) · \(card.cardNameKr) · \(card.conditionNotes ?? "")"
        )
        item.isPersonal = false // Strict PRO stock separation!
        modelContext.insert(item)
        try? modelContext.save()
        importedIDs.insert(card.listingId)
        Haptics.success()
        showToast("Ajouté au Stock PRO (Coréen) !")
    }

    private func loadDemoKRBatch() {
        jsonInput = """
        [
          {
            "listing_id": "462231437",
            "listing_url": "https://globalbunjang.com/product/462231437",
            "seller_name": "mrkevinsfm",
            "language": "KR",
            "authenticity_flag": "OK",
            "card_name_kr": "카푸브루루 GX",
            "card_name_fr": "Tokotoro GX",
            "set_code": "SMC",
            "card_number": "005/021",
            "rarity": "RR",
            "condition_grade": "GD",
            "condition_confidence": "HIGH",
            "condition_notes": "Blanchiment sur le bord droit et coins bas au dos.",
            "price_krw": 2000,
            "landed_cost_eur": 2.33,
            "base_nm_quote_eur": 3.00,
            "adjusted_quote_eur": 1.86,
            "net_profit_eur": -0.82,
            "roi_percent": -35.2,
            "buy_decision": "EVITER",
            "photo_front_url": "https://media.bunjang.co.kr/product/462231437_1_1797593948_w1200.jpg"
          }
        ]
        """
        parseJSON()
    }

    private func showToast(_ msg: String) {
        toastMessage = msg
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            await MainActor.run { if toastMessage == msg { toastMessage = nil } }
        }
    }

    private func formatEUR(_ val: Double) -> String {
        String(format: "%.2f €", val).replacingOccurrences(of: ".", with: ",")
    }

    private func formatSignedEUR(_ val: Double) -> String {
        String(format: "%+.2f €", val).replacingOccurrences(of: ".", with: ",")
    }
}
