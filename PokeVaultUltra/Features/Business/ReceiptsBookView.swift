import SwiftUI
import SwiftData

struct ReceiptsBookView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Query(sort: \SaleRecord.date, order: .reverse) private var sales: [SaleRecord]

    @State private var selectedChannel: SaleChannel? = nil
    @State private var exportURL: URL?

    private var filtered: [SaleRecord] {
        sales.filter {
            container.activeWorkspace.matches(isPersonal: $0.isPersonal)
            && (selectedChannel == nil || $0.channel == selectedChannel)
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Menu {
                    Button("Tous canaux") { selectedChannel = nil }
                    ForEach(SaleChannel.allCases) { ch in
                        Button(ch.label) { selectedChannel = ch }
                    }
                } label: {
                    Label(selectedChannel?.label ?? "Tous canaux", systemImage: "line.3.horizontal.decrease.circle")
                        .font(.footnote.weight(.semibold))
                }
                Spacer()
                Button {
                    let csv = CSVExportManager.exportReceiptsBookCSV(sales: filtered, urssafRatePercent: container.urssafRatePercent)
                    exportURL = try? CSVExportManager.writeTemporaryFile(content: csv, filename: "Livre_Recettes_PokeVault.csv")
                } label: {
                    Label("Export CSV", systemImage: "square.and.arrow.up")
                        .font(.footnote.weight(.semibold))
                }
            }
            .padding(.horizontal)

            if filtered.isEmpty {
                EmptyStateView(
                    title: "Livre des Recettes vide",
                    message: "Enregistrez une vente rapide ou importez depuis Vinted.",
                    systemImage: "book.pages"
                )
            } else {
                List {
                    Group {
                    ForEach(filtered) { sale in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(sale.receiptNumber)
                                        .font(KardsFont.micro)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                    StatusBadge(text: sale.channel.label, color: sale.channel.badgeColor)
                                }
                                Text(sale.itemName).font(KardsFont.cardTitle)
                                Text("\(sale.date.formattedShortFR())\(sale.buyerName.isEmpty ? "" : " • \(sale.buyerName)")")
                                    .font(KardsFont.micro)
                                    .foregroundStyle(KardsTokens.textSecondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(sale.grossAmountEUR.formattedEUR())
                                    .font(.subheadline.bold())
                                    .currencyStyle()
                                let net = sale.netProfitAfterURSSAF(ratePercent: container.urssafRatePercent)
                                Text("Net \(net.formattedSignedEUR())")
                                    .font(KardsFont.micro)
                                    .foregroundStyle(net >= 0 ? KardsTokens.gain : KardsTokens.loss)
                                    .currencyStyle()
                            }
                        }
                    }
                    .onDelete { idx in
                        for i in idx { modelContext.delete(filtered[i]) }
                        try? modelContext.save()
                    }
                }
                    .listRowBackground(KardsTokens.surface)
                }
                .kardsListStyle()
                .listStyle(.plain)
            }
        }
        .sheet(item: Binding(
            get: { exportURL.map { ShareableURL(url: $0) } },
            set: { if $0 == nil { exportURL = nil } }
        )) { ShareSheet(activityItems: [$0.url]) }
    }
}
