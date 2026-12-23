import SwiftUI

struct StockTableView: View {
    let items: [StockItem]
    let onSelect: (StockItem) -> Void
    let onSell: (StockItem) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: true) {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    Text("Nom").frame(width: 150, alignment: .leading)
                    Text("Extension").frame(width: 110, alignment: .leading)
                    Text("Empl.").frame(width: 65, alignment: .leading)
                    Text("État").frame(width: 44, alignment: .center)
                    Text("Qté").frame(width: 40, alignment: .trailing)
                    Text("PRU").frame(width: 72, alignment: .trailing)
                    Text("Cote CM").frame(width: 76, alignment: .trailing)
                    Text("Cible").frame(width: 76, alignment: .trailing)
                    Text("Action").frame(width: 70, alignment: .center)
                }
                .font(KardsFont.micro)
                .foregroundStyle(KardsTokens.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(KardsTokens.surfaceElevated)

                ForEach(items) { item in
                    HStack(spacing: 12) {
                        Text(item.name)
                            .font(KardsFont.caption)
                            .lineLimit(1)
                            .frame(width: 150, alignment: .leading)
                        Text(item.setName)
                            .font(KardsFont.micro)
                            .foregroundStyle(KardsTokens.textSecondary)
                            .lineLimit(1)
                            .frame(width: 110, alignment: .leading)
                        Text(item.storageLocation.isEmpty ? "—" : item.storageLocation)
                            .font(KardsFont.micro)
                            .frame(width: 65, alignment: .leading)
                        StatusBadge(text: item.condition.code, color: item.condition.badgeColor)
                            .frame(width: 44, alignment: .center)
                        Text("\(item.quantity)")
                            .font(KardsFont.caption)
                            .monospacedDigit()
                            .frame(width: 40, alignment: .trailing)
                        Text(item.purchasePriceUnit.formattedEUR())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .font(KardsFont.micro)
                            .currencyStyle()
                            .frame(width: 72, alignment: .trailing)
                        Text(item.marketQuoteUnit.formattedEUR())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .font(KardsFont.micro)
                            .foregroundStyle(KardsTokens.accent())
                            .currencyStyle()
                            .frame(width: 76, alignment: .trailing)
                        Text(item.effectiveSalePriceUnit.formattedEUR())
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .font(KardsFont.caption)
                            .currencyStyle()
                            .frame(width: 76, alignment: .trailing)
                        Button("Vendre") { onSell(item) }
                            .font(KardsFont.micro)
                            .buttonStyle(KardsProminentStyle())
                            .tint(KardsTokens.accent())
                            .frame(width: 70)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                    .onTapGesture { onSelect(item) }

                    Divider().overlay(KardsTokens.hairline)
                }
            }
        }
        .background(KardsTokens.surface)
        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
    }
}
