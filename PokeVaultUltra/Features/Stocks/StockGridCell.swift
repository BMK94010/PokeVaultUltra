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
        let vintedTeal = KardsTokens.vinted
        let isJP = item.language == .jp
        VStack(alignment: .leading, spacing: isCompact ? 6 : 8) {
            Group {
                if isCompact {
                    KardsCardImage(urlString: item.imageURLString, localFilename: item.localImageFilename,
                                   name: item.name, size: .thumb)
                } else {
                    NexusHoloCard(item: item, intensity: 0.6)
                }
            }
                .overlay(alignment: .topTrailing) {
                    if item.quantity > 1 { badge("×\(item.quantity)") }
                }
                .overlay(alignment: .topLeading) {
                    if isSelectedForLabel {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(KardsTokens.accent(), k.canvas)
                            .padding(6)
                            .accessibilityLabel("Sélectionné pour étiquette")
                    } else if !isCompact {
                        Text(item.language.shortCode)
                            .kardsFont(9.5, weight: .bold, design: .rounded)
                            .foregroundStyle(isJP ? KardsTokens.info : .white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(Color.black.opacity(0.62), in: Capsule())
                            .padding(6)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if !isCompact, item.isListedOnVinted {
                        Text("Vinted")
                            .kardsFont(9.5, weight: .bold, design: .rounded)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(vintedTeal, in: Capsule())
                            .padding(6)
                    } else if !isCompact, !item.activeListedPlatforms.isEmpty {
                        badge("En ligne")
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if !isCompact, item.localImageFilename == nil, !item.isPersonal {
                        Image(systemName: "camera.badge.ellipsis")
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                            .padding(5)
                            .background(KardsTokens.warning, in: Circle())
                            .padding(6)
                            .accessibilityLabel("Photo manquante pour Vinted")
                    }
                }

            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font((isCompact ? Font.caption2 : Font.footnote).weight(.semibold))
                    .foregroundStyle(k.text)
                    .lineLimit(1)
                if !isCompact {
                    Text("\(item.setName) · \(item.condition.code)")
                        .kardsFont(11)
                        .foregroundStyle(k.textMuted)
                        .lineLimit(1)
                }
                HStack(alignment: .center, spacing: 6) {
                    Text(item.effectiveSalePriceUnit.formattedEUR())
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .font(.system(isCompact ? .caption : .subheadline, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(k.text)
                        .contentTransition(.numericText())
                    Spacer(minLength: 2)
                    if !isCompact, item.purchasePriceUnit > 0 {
                        Text(unitMargin.formattedSignedEUR())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .font(.system(.caption2, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(unitMargin >= 0 ? k.gain : k.loss)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background((unitMargin >= 0 ? k.gain : k.loss).opacity(0.12), in: Capsule())
                    }
                }
            }
        }
        .kardsCard(padding: isCompact ? 6 : 9, radius: isCompact ? 14 : 18)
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
