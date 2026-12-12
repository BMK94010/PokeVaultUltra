import SwiftUI
import SwiftData

struct BrocanteHunterView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var items: [StockItem]

    @State private var query: String = ""
    @State private var customQuoteEUR: Double = 50
    @State private var maxBuyPercent: Double = 65

    private var maxBuyPrice: Double {
        customQuoteEUR * (maxBuyPercent / 100.0)
    }

    private var localMatches: [StockItem] {
        let q = query.normalizedForSearch
        guard !q.isEmpty else { return [] }
        return items.filter {
            $0.name.normalizedForSearch.contains(q) || $0.setName.normalizedForSearch.contains(q)
        }.prefix(5).map { $0 }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                VStack(spacing: 8) {
                    Text("MODE BROCANTE (100 % HORS-LIGNE)")
                        .font(PVTypography.micro)
                        .foregroundStyle(PVTheme.warning)
                    Text("Prix d'achat max conseillé (\(Int(maxBuyPercent))%)")
                        .font(PVTypography.caption)
                        .foregroundStyle(PVTheme.textSecondary)
                    Text(maxBuyPrice.formattedEUR())
                        .font(.system(size: 46, weight: .black, design: .rounded))
                        .foregroundStyle(PVTheme.positive)
                        .currencyStyle()
                    Text("Pour une cote marché de \(customQuoteEUR.formattedEUR())")
                        .font(PVTypography.caption)
                        .foregroundStyle(PVTheme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .pvCardSurface()

                VStack(spacing: 12) {
                    HStack {
                        Text("Cote marché (€)")
                        Spacer()
                        TextField("50", value: $customQuoteEUR, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 110)
                    }

                    VStack(alignment: .leading) {
                        Text("Marge cible achat : \(Int(maxBuyPercent)) % de la cote")
                            .font(PVTypography.caption)
                        Slider(value: $maxBuyPercent, in: 40...85, step: 5)
                    }
                }
                .pvCardSurface()

                if !localMatches.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Cotes déjà en base locale")
                            .font(PVTypography.caption)
                            .foregroundStyle(PVTheme.textSecondary)
                        ForEach(localMatches) { item in
                            Button {
                                customQuoteEUR = item.effectiveValuationUnit
                                Haptics.selection()
                            } label: {
                                HStack {
                                    Text("\(item.name) (\(item.setName))").font(PVTypography.caption)
                                    Spacer()
                                    Text(item.effectiveValuationUnit.formattedEUR())
                                        .font(PVTypography.caption)
                                        .foregroundStyle(PVTheme.accentPrimary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .pvCardSurface()
                }

                Spacer()
            }
            .padding()
            .background(PVTheme.bgPrimary)
            .searchable(text: $query, prompt: "Chercher une carte dans la base locale…")
            .navigationTitle("Chasseur Brocante")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
        }
    }
}
