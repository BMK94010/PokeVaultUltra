import SwiftUI
import SwiftData

/// SOTA Grading Submission Manager & ROI Calculator (CollectAura / PCA / PSA / CGC / BGS)
struct GradingSubmissionManagerView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var stockItems: [StockItem]

    enum GradingProvider: String, CaseIterable, Identifiable {
        case collectAura = "CollectAura (FR)"
        case pca = "PCA (FR)"
        case psa = "PSA (US)"
        case cgc = "CGC (Error / US)"
        case bgs = "BGS (Black Label)"
        var id: String { rawValue }

        var defaultFeePerCardEUR: Double {
            switch self {
            case .collectAura: return 14.0
            case .pca: return 16.0
            case .psa: return 24.0
            case .cgc: return 19.0
            case .bgs: return 28.0
            }
        }

        var grade10Multiplier: Double {
            switch self {
            case .collectAura: return 2.1
            case .pca: return 2.3
            case .psa: return 3.2
            case .cgc: return 2.5
            case .bgs: return 3.6
            }
        }

        var grade9Multiplier: Double {
            switch self {
            case .collectAura: return 1.25
            case .pca: return 1.35
            case .psa: return 1.45
            case .cgc: return 1.30
            case .bgs: return 1.40
            }
        }
    }

    @State private var provider: GradingProvider = .collectAura
    @State private var feePerCardEUR: Double = 14.0
    @State private var shippingAndInsuranceEUR: Double = 22.0
    @State private var selectedIds: Set<UUID> = []
    @State private var copiedSummary = false

    private var eligibleCards: [StockItem] {
        stockItems
            .filter { $0.itemType == .singleCard && $0.quantity > 0 }
            .sorted { $0.marketQuoteUnit > $1.marketQuoteUnit }
    }

    private var selectedCards: [StockItem] {
        eligibleCards.filter { selectedIds.contains($0.id) }
    }

    private var totalRawValueEUR: Double {
        selectedCards.reduce(0) { $0 + max($1.marketQuoteUnit, $1.targetSalePriceUnit) }
    }

    private var totalGradingCostEUR: Double {
        Double(selectedCards.count) * feePerCardEUR + (selectedCards.isEmpty ? 0 : shippingAndInsuranceEUR)
    }

    private var expectedValueIfAll9: Double {
        totalRawValueEUR * provider.grade9Multiplier
    }

    private var expectedValueIfAll10: Double {
        totalRawValueEUR * provider.grade10Multiplier
    }

    private var netProfitIf10: Double {
        expectedValueIfAll10 - totalRawValueEUR - totalGradingCostEUR
    }

    private var netProfitIf9: Double {
        expectedValueIfAll9 - totalRawValueEUR - totalGradingCostEUR
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                Section("Société & Tarifs d'Envoi") {
                    Picker("Gradateur", selection: $provider) {
                        ForEach(GradingProvider.allCases) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                    .onChange(of: provider) { _, newVal in
                        feePerCardEUR = newVal.defaultFeePerCardEUR
                    }

                    HStack {
                        Text("Tarif / carte (€)")
                        Spacer()
                        TextField("14", value: $feePerCardEUR, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                    HStack {
                        Text("Port + Assurance A/R (€)")
                        Spacer()
                        TextField("22", value: $shippingAndInsuranceEUR, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                }

                Section("Projection ROI du Lot (\(selectedCards.count) cartes)") {
                    LabeledContent("Valeur Raw actuelle", value: totalRawValueEUR.formattedEUR())
                    LabeledContent("Coût total gradation", value: totalGradingCostEUR.formattedEUR())
                    LabeledContent("Gain net si Grade 9") {
                        Text(netProfitIf9.formattedEUR())
                            .foregroundStyle(netProfitIf9 >= 0 ? KardsTokens.gain : KardsTokens.loss)
                    }
                    LabeledContent("Gain net si Grade 10") {
                        Text(netProfitIf10.formattedEUR())
                            .font(KardsFont.cardTitle)
                            .foregroundStyle(netProfitIf10 >= 0 ? KardsTokens.gain : KardsTokens.loss)
                    }
                    if !selectedCards.isEmpty {
                        Button {
                            let lines = selectedCards.enumerated().map { idx, c in
                                "\(idx + 1). \(c.name) — \(c.setName) \(c.cardNumber.map { "#\($0)" } ?? "") (Raw \(max(c.marketQuoteUnit, c.targetSalePriceUnit).formattedEUR()))"
                            }.joined(separator: "\n")
                            UIPasteboard.general.string = "ENVOI \(provider.rawValue) — \(selectedCards.count) cartes\nCoût: \(totalGradingCostEUR.formattedEUR())\n\n\(lines)"
                            copiedSummary = true
                            Haptics.notification(.success)
                        } label: {
                            Label(copiedSummary ? "Bordereau d'envoi copié !" : "Copier la liste d'envoi gradation", systemImage: "doc.on.doc")
                        }
                    }
                }

                Section("Sélectionner les cartes du stock (\(eligibleCards.count))") {
                    ForEach(eligibleCards.prefix(60)) { item in
                        let isSelected = selectedIds.contains(item.id)
                        Button {
                            if isSelected { selectedIds.remove(item.id) } else { selectedIds.insert(item.id) }
                            copiedSummary = false
                            Haptics.selection()
                        } label: {
                            HStack {
                                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(isSelected ? KardsTokens.gain : KardsTokens.textSecondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(KardsFont.cardTitle).foregroundStyle(KardsTokens.text)
                                    Text("\(item.setName) \(item.cardNumber.map { "#\($0)" } ?? "")")
                                        .font(KardsFont.caption).foregroundStyle(KardsTokens.textSecondary)
                                }
                                Spacer()
                                Text(max(item.marketQuoteUnit, item.targetSalePriceUnit).formattedEUR())
                                    .font(KardsFont.caption.monospacedDigit())
                                    .foregroundStyle(KardsTokens.accent())
                            }
                        }
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Envois en grading")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}
