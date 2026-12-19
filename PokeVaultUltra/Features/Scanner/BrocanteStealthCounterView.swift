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
                            .font(.caption.bold())
                            .foregroundStyle(PVTheme.textSecondary)
                        PVNumericText(
                            value: formatEUR(cashOfferEUR),
                            font: .system(size: 44, weight: .black),
                            color: PVLiquidTokens.proAccent
                        )
                        if revealSecretMargin {
                            Text("Profit net estimé (après URSSAF) : \(formatSignedEUR(projectedNetProfitEUR)) · Cote \(formatEUR(totalMarketEUR))")
                                .font(.caption.bold().monospacedDigit())
                                .foregroundStyle(projectedNetProfitEUR >= 0 ? PVTheme.positive : PVTheme.negative)
                        } else {
                            Text("Maintiens le doigt sur le montant pour révéler ta marge secrète")
                                .font(.caption2)
                                .foregroundStyle(PVTheme.textSecondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .pvLiquidSurface(cornerRadius: 20, padding: 18, accentGlow: PVLiquidTokens.proAccent)
                    .onLongPressGesture(minimumDuration: 0.2, pressing: { isPressing in
                        withAnimation(PVLiquidTokens.microSpring) { revealSecretMargin = isPressing }
                        if isPressing { Haptics.impact(.soft) }
                    }, perform: {})

                    // Discrete Buyout Percentage Slider
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Barème rachat")
                                .font(.caption.bold())
                            Spacer()
                            PVNumericText(value: "\(Int(buyoutPercent)) %", font: .caption.bold(), color: PVTheme.textPrimary)
                        }
                        Slider(value: $buyoutPercent, in: 45...75, step: 1)
                            .tint(PVLiquidTokens.proAccent)
                    }
                    .pvLiquidSurface(cornerRadius: 14, padding: 12)

                    // Integrated OLED FinTech Keypad
                    VStack(spacing: 10) {
                        HStack {
                            PVGlassInput(placeholder: "Nom carte (optionnel)", text: $labelInput, icon: "tag.fill")
                            PVNumericText(
                                value: amountInput.isEmpty ? "0,00 €" : "\(amountInput) €",
                                font: .title3.bold(),
                                color: PVTheme.textPrimary
                            )
                            .frame(minWidth: 92, alignment: .trailing)
                        }
                        PVFintechKeypad(amountText: $amountInput, confirmTitle: "Ajouter au lot (\(entries.count))") {
                            let val = Double(amountInput.replacingOccurrences(of: ",", with: ".")) ?? 0
                            guard val > 0 else { return }
                            let title = labelInput.trimmingCharacters(in: .whitespaces).isEmpty ? "Carte #\(entries.count + 1)" : labelInput
                            entries.insert(BrocanteStealthCardEntry(label: title, marketEUR: val), at: 0)
                            amountInput = ""
                            labelInput = ""
                        }
                    }
                    .pvLiquidSurface(cornerRadius: 16, padding: 12)

                    if !entries.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("LOT EN COURS (\(entries.count) CARTES)")
                                    .font(.caption2.bold())
                                    .foregroundStyle(PVTheme.textSecondary)
                                Spacer()
                                Button("Vider") {
                                    entries.removeAll()
                                    Haptics.selection()
                                }
                                .font(.caption2.bold())
                                .foregroundStyle(PVTheme.negative)
                            }
                            ForEach(entries) { entry in
                                HStack {
                                    Text(entry.label).font(.caption.bold())
                                    Spacer()
                                    Text("Cote \(formatEUR(entry.marketEUR))")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(PVTheme.textSecondary)
                                }
                            }
                        }
                        .pvLiquidSurface(cornerRadius: 14, padding: 12)
                    }
                }
                .padding(16)
            }
            .background(PVLiquidTokens.bgLayer0.ignoresSafeArea())
            .navigationTitle("Comptoir Brocante Discret")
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
