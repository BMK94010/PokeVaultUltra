import SwiftUI
import SwiftData
import Charts

/// A card in the hand: holo front, flip to read its quote, history and act on it.
struct NexusCardSheet: View {
    let item: StockItem
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flipped = false
    @State private var showSale = false
    @State private var showDetail = false

    private var privacy: PrivacyManager { container.privacyManager }

    var body: some View {
        ScrollView {
        VStack(spacing: KardsMetrics.s5) {
            HStack {
                KardsPill(text: item.stockBucket.label, tint: KardsTokens.accent(container.activeWorkspace))
                Spacer()
                KardsIconButton("xmark", label: "Fermer") { dismiss() }
            }
            ZStack {
                NexusHoloCard(item: item, intensity: 1.2)
                    .opacity(flipped ? 0 : 1)
                back
                    .opacity(flipped ? 1 : 0)
                    .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
            }
            .frame(maxWidth: 300)
            .rotation3DEffect(.degrees(flipped ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .onTapGesture { flip() }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(flipped ? "Cote de \(item.name)" : item.name)
            .accessibilityHint("Toucher pour retourner la carte")
            .accessibilityAction(named: "Retourner") { flip() }

            Text(flipped ? "Touche la carte pour revoir le recto" : "Touche la carte pour voir sa cote")
                .kardsText(.caption)
                .foregroundStyle(KardsTokens.textSecondary)

            HStack(spacing: KardsMetrics.s3) {
                KardsButton("Vendre", icon: "eurosign", kind: .primary) { showSale = true }
                KardsButton("Fiche", icon: "doc.text.magnifyingglass", kind: .secondary) { showDetail = true }
            }
        }
        .padding(KardsMetrics.s5)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.large])
        .presentationBackground(KardsTokens.canvas)
        .sheet(isPresented: $showSale) { QuickSaleSheet(item: item) }
        .sheet(isPresented: $showDetail) { NavigationStack { ItemDetailView(item: item) } }
    }

    private func flip() {
        Haptics.impact(.light)
        if reduceMotion { flipped.toggle() } else { withAnimation(.spring(response: 0.55, dampingFraction: 0.78)) { flipped.toggle() } }
    }

    private var back: some View {
        let history = (item.priceHistory ?? []).sorted { $0.date < $1.date }
        return VStack(alignment: .leading, spacing: KardsMetrics.s3) {
            Text(item.name).kardsText(.title3).foregroundStyle(KardsTokens.text).lineLimit(2)
            Text([item.setName, item.cardNumber ?? "", item.language.rawValue.uppercased()].filter { !$0.isEmpty }.joined(separator: " · "))
                .kardsText(.caption)
                .foregroundStyle(KardsTokens.textSecondary)
            Text(item.effectiveValuationUnit.formattedEUR())
                .kardsText(.amountL)
                .foregroundStyle(KardsTokens.text)
                .blur(radius: privacy.isBlurred ? 10 : 0)
            if history.count >= 2 {
                Chart(history) { point in
                    LineMark(x: .value("Date", point.date), y: .value("Cote", point.valueEUR))
                        .foregroundStyle(KardsTokens.accent(container.activeWorkspace))
                        .interpolationMethod(.monotone)
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 70)
            } else {
                Text("L'historique de cote apparaît après deux actualisations.")
                    .kardsText(.caption)
                    .foregroundStyle(KardsTokens.textTertiary)
            }
            Spacer(minLength: 0)
            row("Prix d'achat", item.purchasePriceUnit > 0 ? item.purchasePriceUnit.formattedEUR() : "—")
            row("Plus-value", item.purchasePriceUnit > 0 ? NexusFormat.signedEUR(item.unrealizedProfitTotal) : "—")
            row("Quantité", "×\(item.quantity)")
            row("Cote mise à jour", item.lastQuoteUpdate.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "jamais")
        }
        .padding(KardsMetrics.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .aspectRatio(KardsMetrics.cardRatio, contentMode: .fit)
        .background(KardsTokens.surfaceRaised, in: RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous).strokeBorder(KardsTokens.hairline, lineWidth: 1))
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).kardsText(.caption).foregroundStyle(KardsTokens.textSecondary)
            Spacer()
            Text(value).kardsText(.amountS).foregroundStyle(KardsTokens.text).blur(radius: privacy.isBlurred ? 6 : 0)
        }
    }
}
