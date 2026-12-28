import SwiftUI
import UIKit

struct VintedListingGeneratorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.kards) private var k
    @Environment(AppContainer.self) private var container
    let item: StockItem

    @State private var showAssistant = false
    @State private var templateKind: VintedTemplateKind = .auto
    @State private var selectedPriceEUR: Double = 0
    @State private var titleText: String = ""
    @State private var descriptionText: String = ""
    @State private var copiedBanner: String?
    @State private var hasLoadedDraft = false

    private var clipboardText: String {
        "\(titleText)\n\nPrix : \(selectedPriceEUR.formattedEUR())\n\n\(descriptionText)"
    }

    private var priceOptions: [VintedPriceOption] {
        let base = max(item.marketQuoteUnit, item.effectiveVintedPriceEUR)
        return VintedPricing.options(
            quickEUR: base * 0.88,
            marketEUR: base,
            mintEUR: base * 1.20,
            purchaseEUR: item.purchasePriceUnit,
            urssafRatePercent: container.effectiveTaxRatePercent,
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
                        TextField("Titre", text: $titleText, axis: .vertical)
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
                            .accessibilityLabel("Description de l’annonce")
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
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .sheet(isPresented: $showAssistant) { VintedBridgeView(item: item) }
            .navigationTitle("Annonce")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Assistant Vinted", systemImage: "wand.and.stars") { showAssistant = true }
                        Button("Copier et ouvrir Vinted", systemImage: "arrow.up.forward.app") {
                            QoLClipboardHelper.launchDirectInVintedApp(item: item, editedText: clipboardText)
                        }
                    } label: {
                        Image(systemName: "ellipsis").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Assistant et ouverture de Vinted")
                }
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                KardsActionBar(
                    primary: .init("Ouvrir Vinted", icon: "arrow.up.forward.app") {
                        VintedPublishFlow.shared.launchSingle(item: item, kind: templateKind, priceEUR: selectedPriceEUR, editedText: clipboardText)
                        KardsPersistence.save(modelContext)
                        dismiss()
                    },
                    secondary: .init("Copier tout", icon: "doc.on.doc") {
                        UIPasteboard.general.string = clipboardText
                        copiedBanner = "Annonce complète copiée !"
                        Haptics.success()
                    }
                )
            }
            .onAppear {
                guard !hasLoadedDraft else { return }
                hasLoadedDraft = true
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
