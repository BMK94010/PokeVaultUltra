import SwiftUI

struct TradeCalculatorView: View {
    @Environment(\.dismiss) private var dismiss

    struct TradeLine: Identifiable {
        let id = UUID()
        var name: String
        var valueEUR: Double
    }

    @State private var giving: [TradeLine] = [TradeLine(name: "Carte A", valueEUR: 35)]
    @State private var receiving: [TradeLine] = [TradeLine(name: "Carte B", valueEUR: 42)]
    @State private var newGiveName = ""
    @State private var newGiveValue: Double = 0
    @State private var newRecvName = ""
    @State private var newRecvValue: Double = 0

    private var giveTotal: Double { giving.reduce(0) { $0 + $1.valueEUR } }
    private var recvTotal: Double { receiving.reduce(0) { $0 + $1.valueEUR } }
    private var diff: Double { recvTotal - giveTotal }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 6) {
                        Text(diff == 0 ? "Échange parfaitement équilibré" : (diff > 0 ? "Soulte à donner : \(diff.formattedEUR())" : "Soulte à recevoir : \(abs(diff).formattedEUR())"))
                            .font(.headline)
                            .foregroundStyle(diff >= 0 ? PVTheme.positive : PVTheme.warning)
                        Text("Je donne \(giveTotal.formattedEUR())  ⇄  Je reçois \(recvTotal.formattedEUR())")
                            .font(PVTypography.caption)
                            .foregroundStyle(PVTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .pvCardSurface()

                    HStack(alignment: .top, spacing: 10) {
                        tradeColumn(
                            title: "Je donne",
                            color: PVTheme.negative,
                            lines: $giving,
                            newName: $newGiveName,
                            newValue: $newGiveValue
                        )
                        tradeColumn(
                            title: "Je reçois",
                            color: PVTheme.positive,
                            lines: $receiving,
                            newName: $newRecvName,
                            newValue: $newRecvValue
                        )
                    }
                }
                .padding()
            }
            .background(PVTheme.bgPrimary)
            .navigationTitle("Trade Calculator")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
        }
    }

    private func tradeColumn(
        title: String,
        color: Color,
        lines: Binding<[TradeLine]>,
        newName: Binding<String>,
        newValue: Binding<Double>
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(PVTypography.cardTitle).foregroundStyle(color)

            ForEach(lines.wrappedValue) { line in
                HStack {
                    Text(line.name).font(PVTypography.caption).lineLimit(1)
                    Spacer()
                    Text(line.valueEUR.formattedEUR()).font(PVTypography.micro)
                }
            }

            Divider()
            TextField("Carte", text: newName).textFieldStyle(.roundedBorder).font(.caption)
            TextField("Cote €", value: newValue, format: .number)
                .keyboardType(.decimalPad)
                .textFieldStyle(.roundedBorder)
                .font(.caption)
            Button("+ Ajouter") {
                guard !newName.wrappedValue.isEmpty else { return }
                lines.wrappedValue.append(TradeLine(name: newName.wrappedValue, valueEUR: newValue.wrappedValue))
                newName.wrappedValue = ""
                newValue.wrappedValue = 0
                Haptics.selection()
            }
            .font(.caption.bold())
            .buttonStyle(.borderedProminent)
            .tint(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pvCardSurface(padding: 10)
    }
}
