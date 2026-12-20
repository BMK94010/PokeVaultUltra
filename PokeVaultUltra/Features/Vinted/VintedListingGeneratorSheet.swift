import SwiftUI
import UIKit

struct VintedListingGeneratorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.kards) private var k
    @Environment(AppContainer.self) private var container
    let item: StockItem

    @State private var templateKind: VintedTemplateKind = .auto
    @State private var selectedPriceEUR: Double = 0
    @State private var titleText: String = ""
    @State private var descriptionText: String = ""
    @State private var copiedBanner: String?

    private var priceOptions: [VintedPriceOption] {
        let base = max(item.marketQuoteUnit, item.effectiveVintedPriceEUR)
        return VintedPricing.options(
            quickEUR: base * 0.88,
            marketEUR: base,
            mintEUR: base * 1.20,
            purchaseEUR: item.purchasePriceUnit,
            urssafRatePercent: container.urssafRatePercent,
            isPersonal: item.isPersonal
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section("Modèle d'annonce") {
                        Picker("Modèle", selection: $templateKind) {
                            ForEach(VintedTemplateKind.allCases) { kind in
                                Text(kind.rawValue).tag(kind)
                            }
                        }
                        .onChange(of: templateKind) { _, _ in regenerate() }
                    }

                    if !priceOptions.isEmpty {
                        Section("Prix Vinted intelligent") {
                            ForEach(priceOptions) { opt in
                                Button {
                                    selectedPriceEUR = opt.priceEUR
                                    Haptics.selection()
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(opt.kind.rawValue).foregroundStyle(k.text)
                                            Text("Marge nette \(opt.netProfitEUR.formattedSignedEUR())\(opt.marginPercent.map { " (\(Int($0)) %)" } ?? "")")
                                                .font(.caption)
                                                .foregroundStyle(opt.netProfitEUR >= 0 ? k.gain : k.loss)
                                        }
                                        Spacer()
                                        Text(opt.priceEUR.formattedEUR())
                                            .font(.headline)
                                            .foregroundStyle(selectedPriceEUR == opt.priceEUR ? k.accent(container.activeWorkspace) : k.text)
                                        if selectedPriceEUR == opt.priceEUR {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(k.accent(container.activeWorkspace))
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Section {
                        TextField("Titre", text: $titleText)
                        HStack {
                            Text("\(titleText.count) / 100 caractères")
                                .font(.caption)
                                .foregroundStyle(titleText.count > 100 ? k.loss : k.textMuted)
                            Spacer()
                            Button("Copier le titre") {
                                UIPasteboard.general.string = titleText
                                copiedBanner = "Titre copié !"
                                Haptics.success()
                            }
                        }
                    } header: {
                        Text("Titre optimisé")
                    }

                    Section("Description + Hashtags") {
                        TextEditor(text: $descriptionText).frame(minHeight: 170)
                        Button("Copier la description") {
                            UIPasteboard.general.string = descriptionText
                            copiedBanner = "Description copiée !"
                            Haptics.success()
                        }
                    }

                    if let copiedBanner {
                        Section {
                            Text(copiedBanner).foregroundStyle(k.gain)
                        }
                    }
                }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Annonce Vinted")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                KardsActionBar(
                    primaryTitle: "Publier sur Vinted",
                    primaryIcon: "paperplane.fill",
                    secondaryTitle: "Copier tout",
                    secondaryIcon: "doc.on.doc",
                    secondaryAction: {
                        UIPasteboard.general.string = "\(titleText)\n\nPrix : \(selectedPriceEUR.formattedEUR())\n\n\(descriptionText)"
                        copiedBanner = "Annonce complète copiée !"
                        Haptics.success()
                    },
                    primaryAction: {
                        item.recordVintedPrice(selectedPriceEUR)
                        try? modelContext.save()
                        VintedPublishFlow.shared.launchSingle(item: item, kind: templateKind, priceEUR: selectedPriceEUR)
                        dismiss()
                    }
                )
            }
            .onAppear {
                selectedPriceEUR = priceOptions.first(where: { $0.kind == .market })?.priceEUR ?? item.effectiveVintedPriceEUR
                regenerate()
            }
        }
    }

    private func regenerate() {
        let rendered = VintedListingTemplates.render(item: item, kind: templateKind, priceEUR: selectedPriceEUR)
        titleText = rendered.title
        descriptionText = rendered.description
    }
}
