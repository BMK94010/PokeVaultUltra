import SwiftUI
import SwiftData

struct OpeningTrackerView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \OpeningSession.date, order: .reverse) private var sessions: [OpeningSession]

    @State private var showAdd = false
    @State private var productName = ""
    @State private var setName = ""
    @State private var sealedCost: Double = 55
    @State private var packs = 9
    @State private var hitsSummary = ""
    @State private var hitsValue: Double = 0

    var body: some View {
        List {
            if sessions.isEmpty {
                EmptyStateView(
                    title: "Aucune ouverture enregistrée",
                    message: "Suivez la rentabilité (ROI) de vos ouvertures de displays, ETB et boosters.",
                    systemImage: "sparkles",
                    actionTitle: "Nouvelle ouverture"
                ) { showAdd = true }
            } else {
                ForEach(sessions) { s in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(s.productName).font(PVTypography.cardTitle)
                            Spacer()
                            StatusBadge(
                                text: s.roiPercent.formattedSignedPercent(),
                                color: s.netResultEUR >= 0 ? PVTheme.positive : PVTheme.negative
                            )
                        }
                        Text("\(s.date.formattedShortFR()) • \(s.packsOpened) boosters • Coût \(s.sealedCostEUR.formattedEUR()) → Hits \(s.hitsTotalValueEUR.formattedEUR())")
                            .font(PVTypography.caption)
                            .foregroundStyle(PVTheme.textSecondary)
                        if !s.hitsSummary.isEmpty {
                            Text(s.hitsSummary).font(PVTypography.micro).foregroundStyle(PVTheme.textSecondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .onDelete { idx in
                    for i in idx { modelContext.delete(sessions[i]) }
                    try? modelContext.save()
                }
            }
        }
        .navigationTitle("Journal d'Ouvertures")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    TextField("Produit ouvert (ex: ETB 151)", text: $productName)
                    TextField("Extension", text: $setName)
                    Stepper("Boosters ouverts : \(packs)", value: $packs, in: 1...100)
                    TextField("Coût du scellé (€)", value: $sealedCost, format: .number).keyboardType(.decimalPad)
                    TextField("Hits tirés (ex: Dracaufeu SAR, Mew ex)", text: $hitsSummary)
                    TextField("Valeur totale des hits (€)", value: $hitsValue, format: .number).keyboardType(.decimalPad)
                }
                .navigationTitle("Nouvelle ouverture")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annuler") { showAdd = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Enregistrer") {
                            modelContext.insert(OpeningSession(
                                productName: productName,
                                setName: setName,
                                sealedCostEUR: sealedCost,
                                packsOpened: packs,
                                hitsSummary: hitsSummary,
                                hitsTotalValueEUR: hitsValue
                            ))
                            try? modelContext.save()
                            productName = ""; setName = ""; hitsSummary = ""; hitsValue = 0
                            showAdd = false
                        }
                        .disabled(productName.isEmpty)
                    }
                }
            }
        }
    }
}
