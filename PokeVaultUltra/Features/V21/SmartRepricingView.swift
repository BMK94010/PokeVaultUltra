import SwiftData
import SwiftUI

/// Ajout #2 — suggestions only. The new price is saved in KARDS; the user updates Vinted himself.
struct SmartRepricingView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: #Predicate<StockItem> { $0.quantity > 0 }) private var items: [StockItem]
    @AppStorage(RepricingRule.storageKey) private var ruleData = Data()
    @State private var appliedIDs: Set<UUID> = []
    @State private var errorMessage: String?

    private var rule: RepricingRule { RepricingRule.decode(ruleData) }

    var body: some View {
        let suggestions = SmartRepricingEngine.suggestions(items: items, rule: rule)
        let lots = SmartRepricingEngine.dormantLots(items: items, rule: rule)
        KardsScreen("Smart Repricing") {
            ruleEditor
            if let errorMessage {
                Text(errorMessage).kardsText(.callout).foregroundStyle(KardsTokens.loss)
            }
            KardsSection("Baisses suggérées", subtitle: "\(suggestions.count) annonce\(suggestions.count > 1 ? "s" : "") Vinted en ligne")
            if suggestions.isEmpty {
                Text("Aucune annonce à baisser pour l'instant.")
                    .kardsText(.callout)
                    .foregroundStyle(KardsTokens.textSecondary)
            }
            ForEach(suggestions) { suggestion in
                suggestionRow(suggestion)
            }
            KardsSection("Lots automatiques", subtitle: "Cartes < 8 € en ligne depuis 21 jours, même langue et même série")
            if lots.isEmpty {
                Text("Pas assez de cartes dormantes pour composer un lot.")
                    .kardsText(.callout)
                    .foregroundStyle(KardsTokens.textSecondary)
            }
            ForEach(lots) { lot in
                VStack(alignment: .leading, spacing: KardsMetrics.s1) {
                    Text(lot.title).kardsText(.bodyStrong).foregroundStyle(KardsTokens.text)
                    Text("\(euro(lot.sumUnitPricesEUR)) à l'unité → lot à \(euro(lot.lotPriceEUR)) · net \(euro(lot.expectedNetEUR))")
                        .kardsText(.caption)
                        .foregroundStyle(KardsTokens.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .kardsCard(padding: KardsMetrics.s3)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var ruleEditor: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            Stepper("1re baisse après \(rule.firstDropAfterDays) j : -\(Int(rule.firstDropPercent)) %", value: binding(\.firstDropAfterDays), in: 3...60)
            Stepper("2e baisse après \(rule.secondDropAfterDays) j : -\(Int(rule.secondDropPercent)) %", value: binding(\.secondDropAfterDays), in: 7...120)
            Stepper("Marge nette minimum : \(Int(rule.minNetMarginPercent)) %", value: binding(\.minNetMarginPercent), in: 0...100, step: 5)
            Toggle("Arrondi psychologique (x,50 / x,90)", isOn: binding(\.psychologicalRounding))
        }
        .kardsText(.callout)
        .kardsCard(padding: KardsMetrics.s3)
    }

    private func suggestionRow(_ suggestion: RepricingSuggestion) -> some View {
        let applied = appliedIDs.contains(suggestion.id)
        return VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            HStack {
                Text(suggestion.item.name).kardsText(.bodyStrong).foregroundStyle(KardsTokens.text).lineLimit(2)
                Spacer()
                Text(suggestion.item.language.shortCode).kardsText(.caption).foregroundStyle(KardsTokens.textSecondary)
            }
            Text("En ligne depuis \(suggestion.daysOnline) j · \(euro(suggestion.currentPriceEUR)) → \(euro(suggestion.suggestedPriceEUR))")
                .kardsText(.callout)
                .foregroundStyle(KardsTokens.text)
            Text("Plancher \(euro(suggestion.floorPriceEUR)) · net estimé \(euro(suggestion.expectedNetEUR))" + (suggestion.hitFloor ? " · bloqué au plancher" : ""))
                .kardsText(.caption)
                .foregroundStyle(suggestion.hitFloor ? KardsTokens.warning : KardsTokens.textSecondary)
            Button {
                apply(suggestion)
            } label: {
                Label(applied ? "Prix enregistré, à reporter sur Vinted" : "Appliquer \(euro(suggestion.suggestedPriceEUR))",
                      systemImage: applied ? "checkmark.circle.fill" : "arrow.down.circle")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(applied ? KardsTokens.gain : KardsTokens.accent())
            .disabled(applied)
            .accessibilityLabel(Text(applied ? "Prix enregistré" : "Appliquer le prix suggéré de \(euro(suggestion.suggestedPriceEUR))"))
        }
        .kardsCard(padding: KardsMetrics.s3)
    }

    private func apply(_ suggestion: RepricingSuggestion) {
        let item = suggestion.item
        item.vintedPriceEUR = suggestion.suggestedPriceEUR
        item.targetSalePriceUnit = suggestion.suggestedPriceEUR
        item.updatedAt = Date()
        do {
            try modelContext.save()
            appliedIDs.insert(suggestion.id)
            errorMessage = nil
            Haptics.success()
            KardsAnnouncer.announce("Nouveau prix enregistré pour \(item.name)")
        } catch {
            errorMessage = "Enregistrement impossible : \(error.localizedDescription)"
            Haptics.error()
        }
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<RepricingRule, Value>) -> Binding<Value> {
        Binding(
            get: { rule[keyPath: keyPath] },
            set: { newValue in
                var updated = rule
                updated[keyPath: keyPath] = newValue
                ruleData = updated.encoded()
            }
        )
    }

    private func euro(_ value: Double) -> String {
        value.formatted(.currency(code: "EUR"))
    }
}
