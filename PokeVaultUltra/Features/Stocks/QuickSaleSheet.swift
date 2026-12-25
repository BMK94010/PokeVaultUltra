import SwiftUI
import SwiftData

struct QuickSaleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Query private var existingSales: [SaleRecord]

    let item: StockItem?

    @State private var itemName: String = ""
    @State private var setName: String = ""
    @State private var quantitySold: Int = 1
    @State private var grossAmount: Double = 0
    @State private var channel: SaleChannel = .vinted
    @State private var platformFees: Double = 0
    @State private var shippingCost: Double = 0
    @State private var supplyCost: Double = 0.35
    @State private var buyerName: String = ""
    @State private var createParcel: Bool = true
    @State private var isPersonalSale: Bool = false
    @State private var notes: String = ""
    @State private var doubleSaleWarningPlatforms: [SaleChannel] = []

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section("Univers") {
                    Picker("Type de vente", selection: $isPersonalSale) {
                        Text("Pro").tag(false)
                        Text("Perso").tag(true)
                    }
                    .pickerStyle(.segmented)
                }

                if !doubleSaleWarningPlatforms.isEmpty {
                    Section {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(KardsTokens.warning)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Alerte Anti-Double Vente")
                                    .font(.subheadline.bold())
                                Text("Stock épuisé — pensez à retirer l'annonce de : \(doubleSaleWarningPlatforms.map(\.label).joined(separator: ", ")).")
                                    .font(KardsFont.caption)
                            }
                        }
                    }
                }

                Section("Article vendu") {
                    TextField("Nom de l'article", text: $itemName)
                    TextField("Extension", text: $setName)
                    Stepper("Quantité vendue : \(quantitySold)", value: $quantitySold, in: 1...max(1, item?.quantity ?? 99))
                }

                Section("Détails de la vente") {
                    Picker("Canal", selection: $channel) {
                        ForEach(SaleChannel.allCases) { ch in Text(ch.label).tag(ch) }
                    }
                    .onChange(of: channel) { _, newChannel in
                        platformFees = (grossAmount * newChannel.defaultFeePercent / 100.0 * 100).rounded() / 100
                    }

                    HStack {
                        Text("Montant brut (€)")
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Spacer()
                        TextField("0,00", value: $grossAmount, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("Frais plateforme (€)")
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Spacer()
                        TextField("0,00", value: $platformFees, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("Port vendeur (€)")
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Spacer()
                        TextField("0,00", value: $shippingCost, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("Fournitures (€)")
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Spacer()
                        TextField("0,35", value: $supplyCost, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    TextField("Nom / pseudo acheteur", text: $buyerName)
                    Toggle("Créer un colis 'À préparer'", isOn: $createParcel)
                    TextField("Notes", text: $notes)
                }

                Section("Simulation bénéfice net") {
                    let pruTotal = (item?.purchasePriceUnit ?? 0) * Double(quantitySold)
                    let urssaf = grossAmount * (container.effectiveTaxRatePercent / 100.0)
                    let net = grossAmount - platformFees - shippingCost - supplyCost - pruTotal - urssaf
                    LabeledContent("PRU total", value: pruTotal.formattedEUR())
                    LabeledContent("URSSAF (\(String(format: "%.1f", container.effectiveTaxRatePercent))%)", value: urssaf.formattedEUR())
                    LabeledContent("Bénéfice net estimé", value: net.formattedSignedEUR())
                        .foregroundStyle(net >= 0 ? KardsTokens.gain : KardsTokens.loss)
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Vendre")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                KardsActionBar(primary: .init("Vendre", icon: "eurosign",
                                              isEnabled: !itemName.trimmingCharacters(in: .whitespaces).isEmpty && grossAmount > 0) {
                    recordSale()
                })
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Vendre") { recordSale() }
                        .disabled(itemName.trimmingCharacters(in: .whitespaces).isEmpty || grossAmount <= 0)
                }
            }
            .onAppear {
                if let item {
                    itemName = item.name
                    setName = item.setName
                    grossAmount = item.effectiveSalePriceUnit
                    isPersonalSale = item.isPersonal
                } else {
                    isPersonalSale = (container.activeWorkspace == .perso)
                }
            }
        }
    }

    private func recordSale() {
        let year = Calendar.current.component(.year, from: Date())
        let nextNum = existingSales.count + 1
        let receiptNo = String(format: "REC-%d-%04d", year, nextNum)

        var parcelId: UUID? = nil
        if createParcel {
            let parcel = Parcel(
                trackingNumber: "",
                carrier: channel == .vinted ? "Vinted Go / Mondial Relay" : "La Poste",
                status: .toPrepare,
                recipientName: buyerName.isEmpty ? "Client \(channel.label)" : buyerName,
                saleSummary: "\(itemName) ×\(quantitySold)"
            )
            modelContext.insert(parcel)
            parcelId = parcel.id
        }

        let sale = SaleRecord(
            receiptNumber: receiptNo,
            date: Date(),
            itemId: item?.id,
            itemName: itemName,
            setName: setName,
            quantitySold: quantitySold,
            grossAmountEUR: grossAmount,
            platformFeesEUR: platformFees,
            shippingCostEUR: shippingCost,
            supplyCostEUR: supplyCost,
            unitPurchaseCostEUR: item?.purchasePriceUnit ?? 0,
            channel: channel,
            buyerName: buyerName,
            parcelId: parcelId,
            notes: notes
        )
        sale.isPersonal = isPersonalSale
        modelContext.insert(sale)

        if let item {
            item.quantity = max(0, item.quantity - quantitySold)
            item.updatedAt = Date()
            if item.quantity == 0 {
                let otherPlatforms = item.activeListedPlatforms.filter { $0 != channel }
                if !otherPlatforms.isEmpty {
                    doubleSaleWarningPlatforms = otherPlatforms
                    KardsPersistence.save(modelContext)
                    Haptics.notification(.warning)
                    return
                }
            }
        }

        KardsPersistence.save(modelContext)
        Haptics.notification(.success)
        dismiss()
    }
}
