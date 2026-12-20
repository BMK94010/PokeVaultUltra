import SwiftUI

struct StockGridCell: View {
    let item: StockItem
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

    private var unitMargin: Double {
        item.effectiveSalePriceUnit - item.purchasePriceUnit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ZStack(alignment: .topLeading) {
                AsyncCachedImage(
                    urlString: item.imageURLString,
                    localFilename: item.localImageFilename,
                    fallbackText: item.name
                )
                .aspectRatio(KardsMetrics.cardRatio, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous)
                        .strokeBorder(.white.opacity(0.10), lineWidth: 0.75)
                )

                HStack {
                    Button(action: onToggleLabel) {
                        Image(systemName: isSelectedForLabel ? "checkmark.circle.fill" : "circle")
                            .kardsFont(18, weight: .semibold)
                            .foregroundStyle(isSelectedForLabel ? KardsTokens.accent() : .white.opacity(0.9))
                            .padding(3)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    StatusBadge(text: item.condition.code, color: item.condition.badgeColor)
                }
                .padding(6)

                VStack {
                    Spacer()
                    HStack {
                        if item.discountPercent > 0 {
                            StatusBadge(text: "-\(Int(item.discountPercent))%", color: KardsTokens.warning)
                        }
                        Spacer()
                        if item.isListedOnVinted {
                            Text("Vinted")
                                .kardsFont(9, weight: .bold)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .foregroundStyle(.white)
                                .background(Color.teal.opacity(0.9))
                                .clipShape(Capsule())
                        }
                    }
                    .padding(6)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(KardsFont.cardTitle)
                    .foregroundStyle(KardsTokens.text)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    Text(item.setName)
                        .lineLimit(1)
                    if let num = item.cardNumber, !num.isEmpty {
                        Text("· #\(num)")
                    }
                }
                .font(KardsFont.micro)
                .foregroundStyle(KardsTokens.textSecondary)

                HStack(spacing: 4) {
                    if !item.storageLocation.isEmpty {
                        StatusBadge(text: item.storageLocation, color: KardsTokens.accent())
                    }
                    StatusBadge(text: item.language.shortCode, color: KardsTokens.textSecondary)
                }
            }

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.effectiveSalePriceUnit.formattedEUR())
                        .kardsFont(15, weight: .bold, design: .rounded)
                        .foregroundStyle(KardsTokens.text)
                        .contentTransition(.numericText())
                        .currencyStyle()

                    if item.purchasePriceUnit > 0 {
                        Text(unitMargin.formattedSignedEUR())
                            .kardsFont(10, weight: .semibold, design: .rounded)
                            .foregroundStyle(unitMargin >= 0 ? KardsTokens.gain : KardsTokens.loss)
                            .currencyStyle()
                    } else {
                        Text("Achat \(item.purchasePriceUnit.formattedEUR())")
                            .font(KardsFont.micro)
                            .foregroundStyle(KardsTokens.textSecondary)
                            .currencyStyle()
                    }
                }

                Spacer(minLength: 4)

                HStack(spacing: 5) {
                    Button(action: onDecrement) {
                        Image(systemName: "minus.circle.fill")
                            .kardsFont(16)
                            .foregroundStyle(KardsTokens.textSecondary)
                    }
                    Text("×\(item.quantity)")
                        .font(.caption.bold())
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Button(action: onIncrement) {
                        Image(systemName: "plus.circle.fill")
                            .kardsFont(16)
                            .foregroundStyle(KardsTokens.accent())
                    }
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 6) {
                Button(action: onSell) {
                    Text("Vendre")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .foregroundStyle(KardsTokens.onAccent)
                        .background(KardsTokens.accent())
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(KardsPressStyle(scale: 0.96))

                Menu {
                    Button("Assistant Vinted", systemImage: "bag.fill", action: onVinted)
                    Button("Aligner sur cote CM", systemImage: "equal.circle", action: onAlignQuote)
                    Button("Modifier", systemImage: "pencil", action: onEdit)
                    Button("Dupliquer", systemImage: "plus.square.on.square", action: onDuplicate)
                    Divider()
                    Button("Supprimer", systemImage: "trash", role: .destructive, action: onDelete)
                } label: {
                    Image(systemName: "ellipsis")
                        .kardsFont(13, weight: .bold)
                        .foregroundStyle(KardsTokens.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(KardsTokens.surfaceElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
            }
        }
        .kardsCard(padding: 10, radius: 15)
    }
}
