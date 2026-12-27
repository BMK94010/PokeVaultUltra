import SwiftUI

struct StockFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: StocksViewModel

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section("Tri") {
                    Picker("Trier par", selection: $viewModel.sortOption) {
                        ForEach(StockSortOption.allCases) { opt in
                            Text(opt.rawValue).tag(opt)
                        }
                    }
                }

                Section("Attributs") {
                    Picker("Langue", selection: $viewModel.selectedLanguage) {
                        Text("Toutes").tag(CardLanguage?.none)
                        ForEach(CardLanguage.activeCases) { lang in
                            Text(lang.label).tag(CardLanguage?.some(lang))
                        }
                    }

                    Picker("Variante", selection: $viewModel.selectedVariant) {
                        Text("Toutes").tag(CardVariant?.none)
                        ForEach(CardVariant.allCases) { v in
                            Text(v.label).tag(CardVariant?.some(v))
                        }
                    }

                    TextField("Rareté (ex: SAR, Holo, Secrète…)", text: $viewModel.selectedRarity)
                }

                Section("Visibilité") {
                    Toggle("Uniquement listées sur Vinted", isOn: $viewModel.onlyListedOnVinted)
                    Toggle("Afficher les cartes épuisées (qté = 0)", isOn: $viewModel.showOutOfStock)
                }

                Section {
                    Button("Réinitialiser les filtres", role: .destructive) {
                        viewModel.selectedCondition = nil
                        viewModel.selectedLanguage = nil
                        viewModel.selectedVariant = nil
                        viewModel.selectedRarity = ""
                        viewModel.onlyListedOnVinted = false
                        viewModel.showOutOfStock = false
                    }
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Filtres")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Appliquer") { dismiss() }
                }
            }
        }
    }
}
