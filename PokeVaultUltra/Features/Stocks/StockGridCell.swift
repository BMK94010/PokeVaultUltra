import SwiftUI

/// Stock cell: the card picture is the cell. Name and price sit under it; every action lives in the long-press menu.
struct StockGridCell: View {
    let item: StockItem
    var isCompact = false
    let isSelectedForLabel: Bool
    let onToggleLabel: () -> Void
    let onIncrement: () -> Void
    let onDecrement: () -> Void
    let onSell: () -> Void
    let onEdit: () -> Void
    let onVinted: () -> Void
    let onAlignQuote: () -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void
    @Environment(\.kards) private var k

    private var unitMargin: Double { item.effectiveSalePriceUnit - item.purchasePriceUnit }

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            KardsCardImage(urlString: item.imageURLString, localFilename: item.localImageFilename,
                           name: item.name, size: isCompact ? .thumb : .medium)
                .overlay(alignment: .topTrailing) {
                    if item.quantity > 1 { badge("×\(item.quantity)") }
                }
                .overlay(alignment: .topLeading) {
                    if isSelectedForLabel {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(KardsTokens.accent(), k.canvas)
                            .padding(KardsMetrics.s2)
                            .accessibilityLabel("Sélectionné pour étiquette")
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if !isCompact, !item.activeListedPlatforms.isEmpty { badge("En ligne") }
                }

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .kardsText(isCompact ? .caption : .callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(k.text)
                    .lineLimit(1)
                if !isCompact {
                    Text("\(item.setName) · \(item.condition.code) · \(item.language.shortCode)")
                        .kardsText(.caption)
                        .foregroundStyle(k.textMuted)
                        .lineLimit(1)
                }
                HStack(alignment: .firstTextBaseline, spacing: KardsMetrics.s2) {
                    Text(item.effectiveSalePriceUnit.formattedEUR())
                        .kardsText(.amountS)
                        .foregroundStyle(k.text)
                        .contentTransition(.numericText())
                        .currencyStyle()
                    if !isCompact, item.purchasePriceUnit > 0 {
                        Text(unitMargin.formattedSignedEUR())
                            .font(.footnote.weight(.semibold).monospacedDigit())
                            .foregroundStyle(unitMargin >= 0 ? k.gain : k.loss)
                            .currencyStyle()
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .contextMenu {
            Button("Vendre", systemImage: "eurosign", action: onSell)
            Button("Modifier", systemImage: "pencil", action: onEdit)
            Button("Ajouter 1", systemImage: "plus", action: onIncrement)
            Button("Retirer 1", systemImage: "minus", action: onDecrement)
            Button(isSelectedForLabel ? "Retirer des étiquettes" : "Sélectionner pour étiquette", systemImage: "qrcode", action: onToggleLabel)
            Button("Assistant Vinted", systemImage: "bag", action: onVinted)
            Button("Aligner le prix sur la cote", systemImage: "equal.circle", action: onAlignQuote)
            Button("Dupliquer", systemImage: "plus.square.on.square", action: onDuplicate)
            Divider()
            Button("Supprimer", systemImage: "trash", role: .destructive, action: onDelete)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.name), \(item.setName), \(item.effectiveSalePriceUnit.formattedEUR()), quantité \(item.quantity)")
        .accessibilityHint("Ouvre la fiche. Appui long pour les actions.")
        .accessibilityAction(named: "Vendre", onSell)
        .accessibilityAction(named: "Modifier", onEdit)
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.bold).monospacedDigit())
            .foregroundStyle(k.text)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(KardsMetrics.s2)
    }
}
