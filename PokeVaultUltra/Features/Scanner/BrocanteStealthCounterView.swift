import SwiftUI

// MARK: - Mode Salon / Brocante Discret (Stealth Cash Counter · Idea #12 · v8.0)

struct BrocanteStealthCardEntry: Identifiable, Equatable {
    let id = UUID()
    var label: String
    var marketEUR: Double
}

struct BrocanteStealthCounterView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var entries: [BrocanteStealthCardEntry] = []
    @State private var amountInput: String = ""
    @State private var labelInput: String = ""
    @State private var buyoutPercent: Double = 60.0
    @State private var revealSecretMargin: Bool = false

    private var totalMarketEUR: Double {
        entries.reduce(0) { $0 + $1.marketEUR }
    }

    private var cashOfferEUR: Double {
        totalMarketEUR * (buyoutPercent / 100.0)
    }

    private var projectedNetProfitEUR: Double {
        (totalMarketEUR * 0.877) - cashOfferEUR
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // Big Seller-Facing Cash Offer (Hold to peek hidden net profit!)
                    VStack(spacing: 6) {
                        Text("OFFRE CASH RACHAT")
                            .font(.footnote.bold())
                            .foregroundStyle(KardsTokens.textSecondary)
                        KardsNumericText(
                            value: formatEUR(cashOfferEUR),
                            font: .system(.largeTitle, weight: .black),
                            color: KardsTokens.accent(.pro)
                        )
                        if revealSecretMargin {
                            Text("Profit net estimé (après URSSAF) : \(formatSignedEUR(projectedNetProfitEUR)) · Cote \(formatEUR(totalMarketEUR))")
                                .font(.footnote.bold().monospacedDigit())
                                .foregroundStyle(projectedNetProfitEUR >= 0 ? KardsTokens.gain : KardsTokens.loss)
                        } else {
                            Text("Maintiens le doigt sur le montant pour révéler ta marge secrète")
                                .font(.caption)
                                .foregroundStyle(KardsTokens.textSecondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .kardsCard(padding: 18, radius: 20, tint: KardsTokens.accent(.pro))
                    .onLongPressGesture(minimumDuration: 0.2, pressing: { isPressing in
                        KardsMotion.animate(KardsMotion.snappy) { revealSecretMargin = isPressing }
                        if isPressing { Haptics.impact(.soft) }
                    }, perform: {})

                    // Discrete Buyout Percentage Slider
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Barème rachat")
                                .font(.footnote.bold())
                            Spacer()
                            KardsNumericText(value: "\(Int(buyoutPercent)) %", font: .caption.bold(), color: KardsTokens.text)
                        }
                        Slider(value: $buyoutPercent, in: 45...75, step: 1)
                            .tint(KardsTokens.accent(.pro))
                    }
                    .kardsCard(padding: 12, radius: 14)

                    // Integrated OLED FinTech Keypad
                    VStack(spacing: 10) {
                        HStack {
                            KardsField(placeholder: "Nom carte (optionnel)", text: $labelInput, icon: "tag.fill")
                            KardsNumericText(
                                value: amountInput.isEmpty ? "0,00 €" : "\(amountInput) €",
                                font: .title3.bold(),
                                color: KardsTokens.text
                            )
                            .frame(minWidth: 92, alignment: .trailing)
                        }
                        KardsAmountPad(amountText: $amountInput, confirmTitle: "Ajouter au lot (\(entries.count))") {
                            let val = Double(amountInput.replacingOccurrences(of: ",", with: ".")) ?? 0
                            guard val > 0 else { return }
                            let title = labelInput.trimmingCharacters(in: .whitespaces).isEmpty ? "Carte #\(entries.count + 1)" : labelInput
                            entries.insert(BrocanteStealthCardEntry(label: title, marketEUR: val), at: 0)
                            amountInput = ""
                            labelInput = ""
                        }
                    }
                    .kardsCard(padding: 12, radius: 16)

                    if !entries.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("LOT EN COURS (\(entries.count) CARTES)")
                                    .font(.caption.bold())
                                    .foregroundStyle(KardsTokens.textSecondary)
                                Spacer()
                                Button("Vider") {
                                    entries.removeAll()
                                    Haptics.selection()
                                }
                                .font(.caption.bold())
                                .foregroundStyle(KardsTokens.loss)
                            }
                            ForEach(entries) { entry in
                                HStack {
                                    Text(entry.label).font(.footnote.bold())
                                    Spacer()
                                    Text("Cote \(formatEUR(entry.marketEUR))")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(KardsTokens.textSecondary)
                                }
                            }
                        }
                        .kardsCard(padding: 12, radius: 14)
                    }
                }
                .padding(16)
            }
            .background(KardsTokens.canvas.ignoresSafeArea())
            .navigationTitle("Comptoir brocante")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }

    private func formatEUR(_ v: Double) -> String {
        String(format: "%.2f €", v).replacingOccurrences(of: ".", with: ",")
    }

    private func formatSignedEUR(_ v: Double) -> String {
        String(format: "%+.2f €", v).replacingOccurrences(of: ".", with: ",")
    }
}
