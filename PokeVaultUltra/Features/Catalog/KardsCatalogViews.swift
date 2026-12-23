import SwiftUI
import SwiftData

struct KardsConfidenceBadge: View {
    let confidence: KardsQuoteConfidence

    private var color: Color {
        switch confidence {
        case .a: return KardsTokens.gain
        case .b: return KardsTokens.info
        case .c: return KardsTokens.warning
        }
    }

    var body: some View {
        Text(confidence.rawValue)
            .font(.footnote.weight(.heavy))
            .monospacedDigit()
            .foregroundStyle(color)
            .frame(width: 26, height: 26)
            .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: KardsMetrics.rXS, style: .continuous))
            .accessibilityLabel("Confiance \(confidence.rawValue). \(confidence.explanation)")
    }
}

/// Quick sale · market · mint, with the confidence grade, the source and the refresh date.
struct KardsPriceBar: View {
    let quote: KardsQuote
    let theme: KardsSurfaceTheme
    var footnote: String? = nil

    private func euro(_ value: Double) -> String {
        value.formatted(.currency(code: "EUR").precision(.fractionLength(value >= 100 ? 0 : 2)))
    }

    private var sourceLine: String {
        var parts: [String] = []
        if quote.isManual {
            parts.append("Tes relevés (Bunjang)")
        } else if quote.source.hasPrefix("estimate") {
            parts.append("Estimation d'après la cote japonaise")
        } else {
            parts.append("Cardmarket")
        }
        if let updatedAt = quote.updatedAt {
            parts.append("mis à jour \(updatedAt.formatted(.relative(presentation: .named)))")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                cell("Vente rapide", euro(quote.quickSaleEUR), emphasized: false)
                Divider().frame(height: 34)
                cell(quote.isEstimate ? "Estimation" : "Marché", euro(quote.marketEUR), emphasized: true)
                Divider().frame(height: 34)
                cell("Mint", euro(quote.mintEUR), emphasized: false)
            }
            HStack(alignment: .top, spacing: 8) {
                KardsConfidenceBadge(confidence: quote.confidence)
                VStack(alignment: .leading, spacing: 2) {
                    Text(quote.explanation)
                        .kardsText(.callout)
                        .foregroundStyle(theme.textPrimary)
                    Text(sourceLine)
                        .kardsText(.caption)
                        .foregroundStyle(theme.textSecondary)
                    if let reverse = quote.reverseMarketEUR {
                        Text("Reverse : \(euro(reverse))")
                            .font(.caption)
                            .foregroundStyle(theme.textSecondary)
                    }
                    if let footnote {
                        Text(footnote)
                            .font(.caption)
                            .foregroundStyle(theme.textSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .kardsCard(theme: theme, padding: 14)
    }

    private func cell(_ title: String, _ value: String, emphasized: Bool) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .kardsText(.caption)
                .foregroundStyle(theme.textSecondary)
            Text(value)
                .kardsText(emphasized ? .amountL : .amountS)
                .foregroundStyle(theme.textPrimary)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Live quote block for a stock item (card detail screen).
struct KardsItemQuotePanel: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.modelContext) private var modelContext
    let item: StockItem

    @State private var quote: KardsQuote?
    @State private var isLoading = true
    @State private var reloadToken = 0

    var body: some View {
        VStack(spacing: 12) {
            quoteBlock
            if item.language == .kr {
                KardsKoreanPriceHistoryView(
                    priceKey: KardsKoreanPriceBook.key(cardId: item.apiCardId, name: item.name, number: item.cardNumber),
                    onChange: { reloadToken += 1 }
                )
            }
        }
    }

    private var quoteBlock: some View {
        let theme = container.surfaceTheme
        return Group {
            if let quote {
                KardsPriceBar(
                    quote: quote,
                    theme: theme,
                    footnote: quote.isManual ? nil : "Ajusté à l'état \(item.condition.code)" + (item.variant == .reverse ? " et à la version Reverse" : "")
                )
            } else if isLoading {
                ProgressView().frame(maxWidth: .infinity, minHeight: 60)
            } else {
                Text(item.language == .kr
                     ? "Aucune estimation pour cette carte coréenne. Saisis ta cote à la main."
                     : "Aucune cote trouvée pour cette carte.")
                    .font(.footnote)
                    .foregroundStyle(theme.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .kardsCard(theme: theme, padding: 14)
            }
        }
        .task(id: "\(item.id)|\(reloadToken)") {
            isLoading = true
            quote = await PricingService.fetchDetailedQuote(
                apiCardId: item.apiCardId,
                name: item.name,
                cardNumber: item.cardNumber,
                language: item.language,
                condition: item.condition,
                variant: item.variant,
                tcgdex: container.tcgdexService
            )
            isLoading = false
            // A price the user just recorded becomes the item's quote right away.
            if let quote, quote.isManual, !item.isManualPriceOverride, item.marketQuoteUnit != quote.marketEUR {
                item.marketQuoteUnit = quote.marketEUR
                item.lastQuoteUpdate = Date()
                try? modelContext.save()
            }
        }
    }
}
