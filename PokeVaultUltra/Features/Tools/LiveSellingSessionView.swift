import SwiftUI
import SwiftData

/// Live Selling Session (Whatnot / TikTok / Instagram): 1-tap sales, auction timer, auto buyer grouping & batch parcel export.
struct LiveSellingSessionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var existingSales: [SaleRecord]

    struct LiveEntry: Identifiable {
        let id = UUID()
        let buyer: String
        let itemLabel: String
        let priceEUR: Double
        let timestamp = Date()
    }

    @State private var buyerName = ""
    @State private var itemLabel = ""
    @State private var priceText = ""
    @State private var entries: [LiveEntry] = []
    @State private var timerSeconds: Int = 30
    @State private var isTimerRunning = false
    @State private var banner: String?

    private var totalLiveCA: Double {
        entries.reduce(0) { $0 + $1.priceEUR }
    }

    private var groupedByBuyer: [(buyer: String, total: Double, items: [LiveEntry])] {
        let dict = Dictionary(grouping: entries) { $0.buyer }
        return dict.map { (buyer: $0.key, total: $0.value.reduce(0) { $0 + $1.priceEUR }, items: $0.value) }
            .sorted { $0.total > $1.total }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // Header KPI + Auction Timer
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("CA DU LIVE (PRO)")
                                .kardsFont(10, weight: .bold)
                                .foregroundStyle(KardsTokens.textSecondary)
                            Text(totalLiveCA.formattedEUR())
                                .font(.title2.bold())
                                .monospacedDigit()
                                .foregroundStyle(KardsTokens.gain)
                            Text("\(entries.count) ventes · \(groupedByBuyer.count) acheteurs")
                                .font(.caption)
                                .foregroundStyle(KardsTokens.textSecondary)
                        }
                        Spacer()
                        VStack(spacing: 4) {
                            Text("\(timerSeconds)s")
                                .font(.title3.bold())
                                .monospacedDigit()
                                .foregroundStyle(timerSeconds <= 5 ? KardsTokens.loss : KardsTokens.accent())
                            HStack(spacing: 6) {
                                Button(isTimerRunning ? "Stop" : "30s") {
                                    if isTimerRunning {
                                        isTimerRunning = false
                                    } else {
                                        timerSeconds = 30
                                        isTimerRunning = true
                                    }
                                    Haptics.selection()
                                }
                                .buttonStyle(KardsQuietStyle())
                                .controlSize(.mini)
                            }
                        }
                    }
                    .kardsCard()

                    // Quick 1-tap sale entry
                    VStack(spacing: 8) {
                        TextField("Pseudo acheteur (ex: @lucas_tcg)", text: $buyerName)
                            .textFieldStyle(.roundedBorder)
                        HStack(spacing: 8) {
                            TextField("Carte / Lot (ex: Dracaufeu ex)", text: $itemLabel)
                                .textFieldStyle(.roundedBorder)
                            TextField("€", text: $priceText)
                                .keyboardType(.decimalPad)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 78)
                        }
                        Button {
                            let price = Double(priceText.replacingOccurrences(of: ",", with: ".")) ?? 0
                            let cleanBuyer = buyerName.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !cleanBuyer.isEmpty, price > 0 else { return }
                            entries.insert(LiveEntry(
                                buyer: cleanBuyer,
                                itemLabel: itemLabel.isEmpty ? "Lot Live" : itemLabel,
                                priceEUR: price
                            ), at: 0)
                            itemLabel = ""
                            priceText = ""
                            Haptics.notification(.success)
                        } label: {
                            Label("Enregistrer la vente Live", systemImage: "bolt.fill")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(KardsProminentStyle())
                    }
                    .kardsCard()

                    // Grouped by buyer
                    if !groupedByBuyer.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Regroupement par acheteur")
                                .font(KardsFont.sectionTitle)

                            ForEach(groupedByBuyer, id: \.buyer) { group in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(group.buyer).font(.subheadline.bold())
                                        Spacer()
                                        Text(group.total.formattedEUR())
                                            .font(.subheadline.bold())
                                            .foregroundStyle(KardsTokens.gain)
                                        Button {
                                            let list = group.items.map { "• \($0.itemLabel) : \($0.priceEUR.formattedEUR())" }.joined(separator: "\n")
                                            UIPasteboard.general.string = "Récap Live pour \(group.buyer) :\n\(list)\nTotal : \(group.total.formattedEUR())"
                                            banner = "Récap copié pour \(group.buyer) !"
                                            Haptics.notification(.success)
                                        } label: {
                                            Image(systemName: "doc.on.doc")
                                        }
                                        .accessibilityLabel("Copier")
                                        .buttonStyle(KardsQuietStyle())
                                        .controlSize(.mini)
                                    }
                                    Text(group.items.map(\.itemLabel).joined(separator: " · "))
                                        .font(.caption)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                }
                                Divider().overlay(KardsTokens.hairline)
                            }

                            Button {
                                finalizeLiveIntoProAccounting()
                            } label: {
                                Label("Clôturer le Live → Créer ventes Pro & colis", systemImage: "checkmark.circle.fill")
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(KardsProminentStyle())
                            .tint(KardsTokens.gain)

                            if let banner {
                                Text(banner)
                                    .font(KardsFont.caption)
                                    .foregroundStyle(KardsTokens.gain)
                            }
                        }
                        .kardsCard()
                    }
                }
                .padding()
            }
            .background(KardsTokens.canvas)
            .navigationTitle("Vente en live")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .task(id: isTimerRunning) {
                while isTimerRunning && timerSeconds > 0 {
                    try? await Task.sleep(for: .seconds(1))
                    if isTimerRunning && timerSeconds > 0 {
                        timerSeconds -= 1
                        if timerSeconds == 0 {
                            isTimerRunning = false
                            Haptics.notification(.warning)
                        }
                    }
                }
            }
        }
    }

    private func finalizeLiveIntoProAccounting() {
        let year = Calendar.current.component(.year, from: Date())
        var idx = existingSales.count + 1
        for group in groupedByBuyer {
            let summary = group.items.map(\.itemLabel).joined(separator: ", ")
            let parcel = Parcel(
                trackingNumber: "",
                carrier: "Mondial Relay",
                status: .toPrepare,
                recipientName: group.buyer,
                saleSummary: summary
            )
            modelContext.insert(parcel)

            let sale = SaleRecord(
                receiptNumber: String(format: "REC-%d-%04d", year, idx),
                date: Date(),
                itemName: "Live (\(group.items.count) articles) : \(summary)",
                quantitySold: group.items.count,
                grossAmountEUR: group.total,
                channel: .autre,
                buyerName: group.buyer,
                parcelId: parcel.id
            )
            sale.isPersonal = false
            modelContext.insert(sale)
            idx += 1
        }
        KardsPersistence.save(modelContext)
        banner = "\(groupedByBuyer.count) ventes Pro + colis générés !"
        entries.removeAll()
        Haptics.notification(.success)
    }
}
