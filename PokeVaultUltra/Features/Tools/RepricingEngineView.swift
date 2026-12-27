import SwiftUI
import SwiftData

/// SOTA Dynamic Repricing Engine — detects stale or mispriced Pro stock items and applies 1-tap smart price updates
struct RepricingEngineView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var allItems: [StockItem]

    @State private var staleDaysThreshold: Int = 21
    @State private var discountPercent: Double = 10
    @State private var roundTo90Cents: Bool = true
    @State private var appliedBanner: String?

    private var proInStock: [StockItem] {
        allItems.filter { !$0.isPersonal && $0.quantity > 0 }
    }

    private var staleItems: [StockItem] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -staleDaysThreshold, to: Date()) ?? Date()
        return proInStock.filter { $0.updatedAt < cutoff && $0.targetSalePriceUnit > 0 }
    }

    private var underpricedVsMarket: [StockItem] {
        proInStock.filter { $0.marketQuoteUnit > 0 && $0.targetSalePriceUnit > 0 && $0.targetSalePriceUnit < $0.marketQuoteUnit * 0.85 }
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                Section("Paramètres de Repricing") {
                    Stepper("Seuil stock dormant : > \(staleDaysThreshold) jours", value: $staleDaysThreshold, in: 7...90, step: 7)
                    VStack(alignment: .leading) {
                        Text("Baisse sur stock dormant : -\(Int(discountPercent)) %")
                            .font(KardsFont.caption)
                        Slider(value: $discountPercent, in: 5...25, step: 5)
                            .tint(KardsTokens.accent())
                    }
                    Toggle("Arrondi psychologique .90 €", isOn: $roundTo90Cents)
                        .tint(KardsTokens.gain)
                }

                Section("Stock Dormant (\(staleItems.count) articles)") {
                    if staleItems.isEmpty {
                        Text("Aucun article Pro bloqué depuis plus de \(staleDaysThreshold) jours.")
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                    } else {
                        Button {
                            applyStaleDiscount()
                        } label: {
                            Label("Appliquer -\(Int(discountPercent)) % sur les \(staleItems.count) articles", systemImage: "arrow.down.right.circle.fill")
                                .font(KardsFont.cardTitle)
                                .foregroundStyle(KardsTokens.warning)
                        }

                        ForEach(staleItems.prefix(15)) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name).font(KardsFont.cardTitle)
                                    Text(item.setName).font(KardsFont.caption).foregroundStyle(KardsTokens.textSecondary)
                                }
                                Spacer()
                                Text("\(item.targetSalePriceUnit.formattedEUR()) → \(discountedPrice(item.targetSalePriceUnit).formattedEUR())")
                                    .font(KardsFont.caption.monospacedDigit())
                                    .foregroundStyle(KardsTokens.warning)
                            }
                        }
                    }
                }

                Section("Sous-cotés vs Marché (\(underpricedVsMarket.count) articles)") {
                    if underpricedVsMarket.isEmpty {
                        Text("Tous tes prix Pro sont bien alignés sur la cote marché.")
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                    } else {
                        Button {
                            alignUnderpricedToMarket()
                        } label: {
                            Label("Réaligner les \(underpricedVsMarket.count) articles sur la cote marché", systemImage: "arrow.up.right.circle.fill")
                                .font(KardsFont.cardTitle)
                                .foregroundStyle(KardsTokens.gain)
                        }

                        ForEach(underpricedVsMarket.prefix(15)) { item in
                            HStack {
                                Text(item.name).font(KardsFont.cardTitle)
                                Spacer()
                                Text("\(item.targetSalePriceUnit.formattedEUR()) → \(formatPrice(item.marketQuoteUnit).formattedEUR())")
                                    .font(KardsFont.caption.monospacedDigit())
                                    .foregroundStyle(KardsTokens.gain)
                            }
                        }
                    }
                }

                if let msg = appliedBanner {
                    Section {
                        Text(msg)
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.gain)
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Ajustement des prix")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }

    private func discountedPrice(_ price: Double) -> Double {
        formatPrice(max(1.0, price * (1.0 - discountPercent / 100.0)))
    }

    private func formatPrice(_ raw: Double) -> Double {
        guard roundTo90Cents else { return (raw * 100).rounded() / 100 }
        let floorInt = floor(raw)
        return max(0.90, floorInt + 0.90)
    }

    private func applyStaleDiscount() {
        let count = staleItems.count
        for item in staleItems {
            item.targetSalePriceUnit = discountedPrice(item.targetSalePriceUnit)
            item.updatedAt = Date()
        }
        KardsPersistence.save(modelContext)
        Haptics.notification(.success)
        appliedBanner = "\(count) prix dormants ajustés (-\(Int(discountPercent))%)."
    }

    private func alignUnderpricedToMarket() {
        let count = underpricedVsMarket.count
        for item in underpricedVsMarket {
            item.targetSalePriceUnit = formatPrice(item.marketQuoteUnit)
            item.updatedAt = Date()
        }
        KardsPersistence.save(modelContext)
        Haptics.notification(.success)
        appliedBanner = "\(count) articles réalignés sur la cote marché."
    }
}
