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

// MARK: - Own Korean prices

/// Lists the prices the user recorded for a Korean card and lets him add one (in won or in euros).
struct KardsKoreanPriceHistoryView: View {
    @Environment(AppContainer.self) private var container
    let priceKey: String
    var onChange: () -> Void = {}

    @State private var observations: [KoreanPriceObservation] = []
    @State private var amountText = ""
    @State private var inWon = true
    @State private var note = ""
    @State private var errorText: String?
    @FocusState private var amountFocused: Bool

    var body: some View {
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)
        VStack(alignment: .leading, spacing: 10) {
            Text("Tes prix coréens")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(theme.textPrimary)
            Text("Note ici les prix vus sur Bunjang. Dès qu'il y en a un, il remplace l'estimation calculée.")
                .font(.caption)
                .foregroundStyle(theme.textSecondary)

            HStack(spacing: 8) {
                TextField(inWon ? "Prix en ₩" : "Prix en €", text: $amountText)
                    .keyboardType(.decimalPad)
                    .focused($amountFocused)
                    .padding(.horizontal, 12)
                    .frame(minHeight: KardsTokens.minTouch)
                    .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                Picker("Devise", selection: $inWon) {
                    Text("₩").tag(true)
                    Text("€").tag(false)
                }
                .pickerStyle(.segmented)
                .frame(width: 96)
            }
            TextField("Note (état, vendeur…)", text: $note)
                .padding(.horizontal, 12)
                .frame(minHeight: KardsTokens.minTouch)
                .background(theme.surfaceElevated, in: RoundedRectangle(cornerRadius: KardsMetrics.rS))

            Button("Ajouter ce prix") { Task { await add() } }
                .buttonStyle(KardsButtonStyle(kind: .secondary, workspace: container.activeWorkspace))
                .disabled(parsedAmount == nil)

            if let errorText {
                Text(errorText).font(.footnote).foregroundStyle(KardsTokens.loss)
            }

            ForEach(observations) { observation in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(observation.priceEUR.formatted(.currency(code: "EUR")))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(theme.textPrimary)
                        Text(detail(for: observation))
                            .font(.caption)
                            .foregroundStyle(theme.textSecondary)
                    }
                    Spacer()
                    Button {
                        Task { await remove(observation) }
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(KardsTokens.loss)
                            .frame(width: KardsTokens.minTouch, height: KardsTokens.minTouch)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Supprimer ce prix")
                }
            }
            .tint(accent)
        }
        .kardsCard(theme: theme, padding: 14)
        .task(id: priceKey) { await reload() }
    }

    private var parsedAmount: Double? {
        let value = Double(amountText.replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: " ", with: ""))
        return (value ?? 0) > 0 ? value : nil
    }

    private func detail(for observation: KoreanPriceObservation) -> String {
        var parts = [observation.date.formatted(date: .abbreviated, time: .omitted), observation.source]
        if let won = observation.priceKRW {
            parts.append("\(won.formatted(.number.precision(.fractionLength(0)))) ₩")
        }
        if !observation.note.isEmpty { parts.append(observation.note) }
        return parts.joined(separator: " · ")
    }

    private func reload() async {
        observations = await KardsKoreanPriceBook.shared.observations(for: priceKey)
    }

    private func add() async {
        guard let amount = parsedAmount else { return }
        errorText = nil
        var observation = KoreanPriceObservation(priceEUR: amount, note: note.trimmingCharacters(in: .whitespaces))
        if inWon {
            _ = await container.currencyService.convertToEUR(amount: 1, from: "KRW")
            guard let rate = await container.currencyService.currentRates()["KRW"], rate > 0 else {
                errorText = "Taux won/euro indisponible pour l'instant. Saisis le prix en euros."
                return
            }
            observation.priceKRW = amount
            observation.priceEUR = (amount / rate * 100).rounded() / 100
        }
        await KardsKoreanPriceBook.shared.add(observation, for: priceKey)
        amountText = ""
        note = ""
        amountFocused = false
        Haptics.success()
        await reload()
        onChange()
    }

    private func remove(_ observation: KoreanPriceObservation) async {
        await KardsKoreanPriceBook.shared.remove(id: observation.id, for: priceKey)
        await reload()
        onChange()
    }
}

// MARK: - Catalog explorer (FR cards · KR cards · sealed)
