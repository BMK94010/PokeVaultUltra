import SwiftUI
import SwiftData

/// SOTA Dynamic Repricing Engine — detects stale or mispriced Pro stock items and applies 1-tap smart price updates
struct RepricingEngineView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<StockItem> { !$0.isPersonal && $0.quantity > 0 && $0.targetSalePriceUnit > 0 })
    private var eligible: [StockItem]

    @State private var staleDaysThreshold: Int = 21
    @State private var discountPercent: Double = 10
    @State private var roundTo90Cents: Bool = true
    @State private var appliedBanner: String?
    private enum Change { case discount, align }
    @State private var pending: Change?

    var body: some View {
        let cutoff = Calendar.current.date(byAdding: .day, value: -staleDaysThreshold, to: Date()) ?? Date()
        let (staleItems, underpricedVsMarket) = Self.suggestions(eligible, before: cutoff)
        NavigationStack {
            List {
                Group {
                Section("Réglages des prix") {
                    Stepper("Inactif depuis \(staleDaysThreshold) jours", value: $staleDaysThreshold, in: 7...90, step: 7)
                    VStack(alignment: .leading) {
                        Text("Baisse sur stock dormant : -\(Int(discountPercent)) %")
                            .font(KardsFont.caption)
                        Slider(value: $discountPercent, in: 5...25, step: 5)
                            .tint(KardsTokens.accent())
                            .accessibilityLabel("Remise sur le stock dormant")
                            .accessibilityValue("\(Int(discountPercent)) pour cent")
                    }
                    Toggle("Prix terminés par 0,90 €", isOn: $roundTo90Cents)
                        .tint(KardsTokens.gain)
                }

                Section("Stock dormant · \(staleItems.count)") {
                    if staleItems.isEmpty {
                        Text("Aucun article Pro bloqué depuis plus de \(staleDaysThreshold) jours.")
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                    } else {
                        Button {
                            pending = .discount
                        } label: {
                            Label("Appliquer la remise de \(Int(discountPercent)) %", systemImage: "arrow.down.right.circle.fill")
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

                Section("Sous la cote · \(underpricedVsMarket.count)") {
                    if underpricedVsMarket.isEmpty {
                        Text("Tous tes prix Pro sont bien alignés sur la cote marché.")
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                    } else {
                        Button {
                            pending = .align
                        } label: {
                            Label("Aligner sur la cote du marché", systemImage: "arrow.up.right.circle.fill")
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
            .navigationTitle("Révision des prix")
            .confirmationDialog("Modifier les prix du stock Pro ?", isPresented: Binding(
                get: { pending != nil }, set: { if !$0 { pending = nil } }
            ), titleVisibility: .visible, presenting: pending) { change in
                Button("Confirmer") {
                    switch change {
                    case .discount: applyStaleDiscount(staleItems)
                    case .align: alignUnderpricedToMarket(underpricedVsMarket)
                    }
                }
                Button("Annuler", role: .cancel) {}
            } message: { change in
                let count = change == .discount ? staleItems.count : underpricedVsMarket.count
                Text("Articles concernés : \(count). Seuls les prix dans KARDS seront modifiés.")
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }

    static func suggestions(_ items: [StockItem], before cutoff: Date) -> ([StockItem], [StockItem]) {
        var stale: [StockItem] = []
        var low: [StockItem] = []
        for item in items {
            if item.updatedAt < cutoff { stale.append(item) }
            if item.marketQuoteUnit > 0 && item.targetSalePriceUnit < item.marketQuoteUnit * 0.85 { low.append(item) }
        }
        return (stale, low)
    }

    private func discountedPrice(_ price: Double) -> Double {
        Self.discountedPrice(price, percent: discountPercent, endingIn90: roundTo90Cents)
    }

    static func discountedPrice(_ price: Double, percent: Double, endingIn90: Bool) -> Double {
        guard let cents = Int(exactly: (price * 100).rounded()), (0...100).contains(percent) else { return price }
        guard cents > 100, cents <= Int.max - 100 else { return price }
        let target = max(100, Int(exactly: (Double(cents) * (1 - percent / 100)).rounded()) ?? cents)
        let rounded = target - target % 100 + 90
        return Double(endingIn90 && rounded < cents ? rounded : target) / 100
    }

    private func formatPrice(_ raw: Double) -> Double {
        guard roundTo90Cents else { return (raw * 100).rounded() / 100 }
        let floorInt = floor(raw)
        return max(0.90, floorInt + 0.90)
    }

    private func applyStaleDiscount(_ staleItems: [StockItem]) {
        let count = staleItems.count
        for item in staleItems {
            item.targetSalePriceUnit = discountedPrice(item.targetSalePriceUnit)
            item.updatedAt = Date()
        }
        guard KardsPersistence.save(modelContext, onError: { appliedBanner = $0 }) else { return }
        Haptics.notification(.success)
        appliedBanner = "Prix révisés : \(count)."
    }

    private func alignUnderpricedToMarket(_ underpricedVsMarket: [StockItem]) {
        let count = underpricedVsMarket.count
        for item in underpricedVsMarket {
            item.targetSalePriceUnit = formatPrice(item.marketQuoteUnit)
            item.updatedAt = Date()
        }
        guard KardsPersistence.save(modelContext, onError: { appliedBanner = $0 }) else { return }
        Haptics.notification(.success)
        appliedBanner = "Prix alignés sur la cote : \(count)."
    }
}
