import SwiftUI
import SwiftData

struct ReceiptsBookView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Query(sort: \SaleRecord.date, order: .reverse) private var sales: [SaleRecord]

    @State private var hiddenIDs: Set<UUID> = []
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
                    let csv = CSVExportManager.exportReceiptsBookCSV(sales: filtered, urssafRatePercent: container.effectiveTaxRatePercent)
                    exportURL = try? CSVExportManager.writeTemporaryFile(content: csv, filename: "Livre_Recettes_PokeVault.csv")
                } label: {
                    Label("Export CSV", systemImage: "square.and.arrow.up")
                        .font(.footnote.weight(.semibold))
                }
            }
            .padding(.horizontal)

            if filtered.isEmpty {
                EmptyStateView(
                    title: "Aucune vente",
                    message: "Enregistre une vente avec le bouton +, ou importe-la depuis un e-mail Vinted.",
                    systemImage: "book.pages"
                )
            } else {
                List {
                    Group {
                    ForEach(filtered.filter { !hiddenIDs.contains($0.id) }) { sale in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(sale.receiptNumber)
                                        .kardsText(.mono).fontWeight(.bold)
                                        .foregroundStyle(KardsTokens.textSecondary)
                                    StatusBadge(text: sale.channel.label, color: sale.channel.badgeColor)
                                }
                                Text(sale.itemName)
                                    .kardsText(.callout).fontWeight(.semibold)
                                    .foregroundStyle(KardsTokens.text)
                                    .lineLimit(1)
                                Text("\(sale.date.formattedShortFR())\(sale.buyerName.isEmpty ? "" : " · \(sale.buyerName)")")
                                    .kardsText(.caption)
                                    .foregroundStyle(KardsTokens.textSecondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 3) {
                                Text(sale.grossAmountEUR.formattedEUR())
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .font(.system(.callout, design: .rounded, weight: .bold).monospacedDigit())
                                    .foregroundStyle(KardsTokens.text)
                                let net = sale.netProfitAfterURSSAF(ratePercent: container.effectiveTaxRatePercent)
                                Text("Net \(net.formattedSignedEUR())")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .font(.system(.caption2, design: .rounded, weight: .bold).monospacedDigit())
                                    .foregroundStyle(net >= 0 ? KardsTokens.gain : KardsTokens.loss)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background((net >= 0 ? KardsTokens.gain : KardsTokens.loss).opacity(0.12), in: Capsule())
                            }
                        }
                        .kardsCard(padding: 12, radius: 16)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .kardsRowActions(
                            primary: .init("Copier le reçu", icon: "doc.on.doc") {
                                UIPasteboard.general.string = "\(sale.receiptNumber) · \(sale.itemName) · \(sale.grossAmountEUR.formattedEUR())"
                                container.showKardsToast("Reçu copié")
                            },
                            secondary: .init("Copier l'acheteur", icon: "person.crop.circle", tint: KardsTokens.info) {
                                UIPasteboard.general.string = sale.buyerName
                                container.showKardsToast("Acheteur copié")
                            },
                            menu: [.init("Supprimer", icon: "trash", isDestructive: true) {
                                KardsUndoableDelete.run(id: sale.id, hidden: $hiddenIDs, message: "Vente \(sale.receiptNumber) supprimée",
                                                        container: container) {
                                    modelContext.delete(sale)
                                    KardsPersistence.save(modelContext)
                                }
                            }]
                        )
                    }
                }
                    .listRowBackground(KardsListRowBackground())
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
