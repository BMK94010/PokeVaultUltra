import SwiftUI
import SwiftData

// MARK: - Market Pulse Interactive OLED Treemap (Idea #11 · v8.0)

struct MarketPulseSegment: Identifiable, Equatable {
    let id: String
    let title: String
    let itemsCount: Int
    let investedEUR: Double
    let valueEUR: Double

    var roiPercent: Double {
        guard investedEUR > 0 else { return 0 }
        return ((valueEUR - investedEUR) / investedEUR) * 100.0
    }
}

enum MarketPulseCalculator {
    nonisolated static func computeSegments(from items: [StockItem]) -> [MarketPulseSegment] {
        let active = items.filter { $0.quantity > 0 }
        func build(_ id: String, _ title: String, _ subset: [StockItem]) -> MarketPulseSegment {
            MarketPulseSegment(
                id: id,
                title: title,
                itemsCount: subset.count,
                investedEUR: subset.reduce(0) { $0 + $1.totalPurchaseCost },
                valueEUR: subset.reduce(0) { $0 + $1.totalMarketValue }
            )
        }
        return [
            build("cards_fr", "Cartes FR", active.filter { $0.language == .fr && $0.sealedCategory == nil }),
            build("cards_kr", "Cartes KR", active.filter { $0.language == .kr && $0.sealedCategory == nil }),
            build("sealed_fr", "Scellé FR", active.filter { $0.language == .fr && $0.sealedCategory != nil }),
            build("sealed_kr", "Scellé KR", active.filter { $0.language == .kr && $0.sealedCategory != nil })
        ]
    }
}

struct MarketPulseTreemapView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var items: [StockItem]
    @State private var selectedSegmentID: String? = nil

    private var segments: [MarketPulseSegment] {
        MarketPulseCalculator.computeSegments(from: items)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(segments) { seg in
                            let tint: Color = seg.roiPercent >= 15 ? PVTheme.positive : (seg.roiPercent >= 0 ? PVLiquidTokens.proAccent : PVTheme.negative)
                            Button {
                                withAnimation(PVLiquidTokens.spatialSpring) {
                                    selectedSegmentID = (selectedSegmentID == seg.id) ? nil : seg.id
                                }
                                Haptics.selection()
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(seg.title).font(.subheadline.bold()).foregroundStyle(PVTheme.textPrimary)
                                        Spacer()
                                        PVProPill(text: String(format: "%+.0f%%", seg.roiPercent), tint: tint, showDot: false)
                                    }
                                    PVNumericText(
                                        value: String(format: "%.0f €", seg.valueEUR),
                                        font: .title3.bold(),
                                        color: tint
                                    )
                                    Text("\(seg.itemsCount) articles · Coût \(String(format: "%.0f €", seg.investedEUR))")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(PVTheme.textSecondary)
                                }
                                .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
                                .pvLiquidSurface(cornerRadius: 16, padding: 13, accentGlow: selectedSegmentID == seg.id ? tint : nil)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if let sel = selectedSegmentID, let seg = segments.first(where: { $0.id == sel }) {
                        VStack(alignment: .leading, spacing: 8) {
                            PVProSectionHeader("Focus : \(seg.title)", subtitle: "Capital investi \(String(format: "%.2f €", seg.investedEUR)) → Valeur \(String(format: "%.2f €", seg.valueEUR))")
                            Text(seg.roiPercent >= 15
                                 ? "Segment très rentable : pense à relever tes prix Vinted / pokepoka.com sur les cartes en hausse."
                                 : (seg.roiPercent < 0 ? "Segment sous PRU : crée un lot déstockage -10 % ou attends le rebond." : "Segment équilibré : surveille la liquidité."))
                                .font(.caption)
                                .foregroundStyle(PVTheme.textSecondary)
                        }
                        .pvLiquidSurface(cornerRadius: 16, padding: 14)
                    }
                }
                .padding(16)
            }
            .background(PVLiquidTokens.bgLayer0.ignoresSafeArea())
            .navigationTitle("Pulsations Marché (Treemap)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}
