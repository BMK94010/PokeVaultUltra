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
                .aspectRatio(PVTheme.cardAspectRatio, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: PVTheme.cornerSmall, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: PVTheme.cornerSmall, style: .continuous)
                        .strokeBorder(.white.opacity(0.10), lineWidth: 0.75)
                )

                HStack {
                    Button(action: onToggleLabel) {
                        Image(systemName: isSelectedForLabel ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(isSelectedForLabel ? PVTheme.accentPrimary : .white.opacity(0.9))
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
                            StatusBadge(text: "-\(Int(item.discountPercent))%", color: PVTheme.warning)
                        }
                        Spacer()
                        if item.isListedOnVinted {
                            Text("Vinted")
                                .font(.system(size: 9, weight: .bold))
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
                    .font(PVTypography.cardTitle)
                    .foregroundStyle(PVTheme.textPrimary)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    Text(item.setName)
                        .lineLimit(1)
                    if let num = item.cardNumber, !num.isEmpty {
                        Text("· #\(num)")
                    }
                }
                .font(PVTypography.micro)
                .foregroundStyle(PVTheme.textSecondary)

                HStack(spacing: 4) {
                    if !item.storageLocation.isEmpty {
                        StatusBadge(text: item.storageLocation, color: PVTheme.accentPrimary)
                    }
                    StatusBadge(text: item.language.shortCode, color: PVTheme.textSecondary)
                }
            }

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.effectiveSalePriceUnit.formattedEUR())
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(PVTheme.textPrimary)
                        .contentTransition(.numericText())
                        .currencyStyle()

                    if item.purchasePriceUnit > 0 {
                        Text(unitMargin.formattedSignedEUR())
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(unitMargin >= 0 ? PVTheme.positive : PVTheme.negative)
                            .currencyStyle()
                    } else {
                        Text("Achat \(item.purchasePriceUnit.formattedEUR())")
                            .font(PVTypography.micro)
                            .foregroundStyle(PVTheme.textSecondary)
                            .currencyStyle()
                    }
                }

                Spacer(minLength: 4)

                HStack(spacing: 5) {
                    Button(action: onDecrement) {
                        Image(systemName: "minus.circle.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(PVTheme.textSecondary)
                    }
                    Text("×\(item.quantity)")
                        .font(.caption.bold())
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Button(action: onIncrement) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(PVTheme.accentPrimary)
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
                        .foregroundStyle(.white)
                        .background(PVTheme.holoGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
                .buttonStyle(PVScaleButtonStyle(scale: 0.96))

                Menu {
                    Button("Assistant Vinted", systemImage: "bag.fill", action: onVinted)
                    Button("Aligner sur cote CM", systemImage: "equal.circle", action: onAlignQuote)
                    Button("Modifier", systemImage: "pencil", action: onEdit)
                    Button("Dupliquer", systemImage: "plus.square.on.square", action: onDuplicate)
                    Divider()
                    Button("Supprimer", systemImage: "trash", role: .destructive, action: onDelete)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(PVTheme.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(PVTheme.bgElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
            }
        }
        .pvCardSurface(padding: 10, cornerRadius: 15)
    }
}
