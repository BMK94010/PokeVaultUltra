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

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                AsyncCachedImage(
                    urlString: item.imageURLString,
                    localFilename: item.localImageFilename,
                    fallbackText: item.name
                )
                .aspectRatio(PVTheme.cardAspectRatio, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: PVTheme.cornerSmall, style: .continuous))

                HStack {
                    Button(action: onToggleLabel) {
                        Image(systemName: isSelectedForLabel ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 18))
                            .foregroundStyle(isSelectedForLabel ? PVTheme.accentPrimary : .white)
                            .shadow(radius: 2)
                    }
                    Spacer()
                    StatusBadge(text: item.condition.code, color: item.condition.badgeColor)
                }
                .padding(6)

                if item.discountPercent > 0 {
                    VStack {
                        Spacer()
                        HStack {
                            StatusBadge(text: "-\(Int(item.discountPercent))%", color: PVTheme.warning)
                            Spacer()
                        }
                        .padding(6)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(PVTypography.cardTitle)
                    .foregroundStyle(PVTheme.textPrimary)
                    .lineLimit(1)

                HStack(spacing: 4) {
                    Text(item.setName)
                        .lineLimit(1)
                    if let num = item.cardNumber, !num.isEmpty {
                        Text("• #\(num)")
                    }
                }
                .font(PVTypography.micro)
                .foregroundStyle(PVTheme.textSecondary)

                HStack(spacing: 4) {
                    if !item.storageLocation.isEmpty {
                        StatusBadge(text: item.storageLocation, color: PVTheme.accentPrimary)
                    }
                    StatusBadge(text: item.language.shortCode, color: PVTheme.textSecondary)
                    if item.isListedOnVinted {
                        StatusBadge(text: "V", color: .teal)
                    }
                }
            }

            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Achat \(item.purchasePriceUnit.formattedEUR())")
                        .font(PVTypography.micro)
                        .foregroundStyle(PVTheme.textSecondary)
                        .currencyStyle()
                    Text(item.effectiveSalePriceUnit.formattedEUR())
                        .font(.subheadline.bold())
                        .foregroundStyle(PVTheme.textPrimary)
                        .currencyStyle()
                }
                Spacer()
                HStack(spacing: 6) {
                    Button(action: onDecrement) {
                        Image(systemName: "minus.circle.fill")
                            .foregroundStyle(PVTheme.textSecondary)
                    }
                    Text("×\(item.quantity)")
                        .font(.caption.bold())
                        .monospacedDigit()
                    Button(action: onIncrement) {
                        Image(systemName: "plus.circle.fill")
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
                        .padding(.vertical, 6)
                        .foregroundStyle(.white)
                        .background(PVTheme.holoGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)

                Menu {
                    Button("Assistant Vinted", systemImage: "bag.fill", action: onVinted)
                    Button("Aligner sur cote CM", systemImage: "equal.circle", action: onAlignQuote)
                    Button("Modifier", systemImage: "pencil", action: onEdit)
                    Button("Dupliquer", systemImage: "plus.square.on.square", action: onDuplicate)
                    Divider()
                    Button("Supprimer", systemImage: "trash", role: .destructive, action: onDelete)
                } label: {
                    Image(systemName: "ellipsis.circle.fill")
                        .font(.title3)
                        .foregroundStyle(PVTheme.textSecondary)
                }
            }
        }
        .pvCardSurface(padding: 10)
    }
}
