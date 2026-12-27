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
            Group {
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
                            Text(s.productName).font(KardsFont.cardTitle)
                            Spacer()
                            StatusBadge(
                                text: s.roiPercent.formattedSignedPercent(),
                                color: s.netResultEUR >= 0 ? KardsTokens.gain : KardsTokens.loss
                            )
                        }
                        Text("\(s.date.formattedShortFR()) • \(s.packsOpened) boosters • Coût \(s.sealedCostEUR.formattedEUR()) → Hits \(s.hitsTotalValueEUR.formattedEUR())")
                            .font(KardsFont.caption)
                            .foregroundStyle(KardsTokens.textSecondary)
                        if !s.hitsSummary.isEmpty {
                            Text(s.hitsSummary).font(KardsFont.micro).foregroundStyle(KardsTokens.textSecondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .onDelete { idx in
                    for i in idx { modelContext.delete(sessions[i]) }
                    KardsPersistence.save(modelContext)
                }
            }
        }
            .listRowBackground(KardsListRowBackground())
        }
        .kardsListStyle()
        .navigationTitle("Journal d'ouvertures")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showAdd = true } label: { Image(systemName: "plus") }
                .accessibilityLabel("Ajouter")
            }
        }
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    Group {
                    TextField("Produit ouvert (ex: ETB 151)", text: $productName)
                    TextField("Extension", text: $setName)
                    Stepper("Boosters ouverts : \(packs)", value: $packs, in: 1...100)
                    TextField("Coût du scellé (€)", value: $sealedCost, format: .number).keyboardType(.decimalPad)
                    TextField("Hits tirés (ex: Dracaufeu SAR, Mew ex)", text: $hitsSummary)
                    TextField("Valeur totale des hits (€)", value: $hitsValue, format: .number).keyboardType(.decimalPad)
                }
                    .listRowBackground(KardsListRowBackground())
                }
                .kardsListStyle()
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
                            KardsPersistence.save(modelContext)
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
