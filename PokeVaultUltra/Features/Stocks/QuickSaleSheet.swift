import SwiftUI
import SwiftData
import OSLog

struct QuickSaleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container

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
    @State private var saleRecorded = false
    @State private var showCosts = false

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
                                Text("Vente enregistrée · stock épuisé")
                                    .font(.subheadline.bold())
                                Text("Pense à retirer l'annonce sur \(doubleSaleWarningPlatforms.map(\.label).joined(separator: ", ")).")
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

                Section("Vente") {
                    Picker("Canal", selection: $channel) {
                        ForEach(SaleChannel.allCases) { ch in Text(ch.label).tag(ch) }
                    }
                    .onChange(of: channel) { _, newChannel in
                        platformFees = Self.defaultFees(gross: grossAmount, channel: newChannel)
                        createParcel = newChannel != .mainPropre
                    }
                    .onChange(of: grossAmount) { old, new in
                        if platformFees == Self.defaultFees(gross: old, channel: channel) {
                            platformFees = Self.defaultFees(gross: new, channel: channel)
                        }
                    }

                    HStack {
                        Text("Prix de vente (€)")
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Spacer()
                        TextField("0,00", value: $grossAmount, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    TextField("Acheteur (nom ou pseudo)", text: $buyerName)
                    Toggle("Créer le colis à emballer", isOn: $createParcel)
                    TextField("Notes", text: $notes)
                    DisclosureGroup("Frais, port et fournitures", isExpanded: $showCosts) {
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
                    }
                }

                Section("Bénéfice estimé") {
                    let pruTotal = (item?.purchasePriceUnit ?? 0) * Double(quantitySold)
                    let urssaf = grossAmount * (container.effectiveTaxRatePercent / 100.0)
                    let net = grossAmount - platformFees - shippingCost - supplyCost - pruTotal - urssaf
                    LabeledContent("PRU total", value: pruTotal.formattedEUR())
                    LabeledContent("URSSAF (\(container.effectiveTaxRatePercent.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "fr_FR")))) %)", value: urssaf.formattedEUR())
                    LabeledContent("Bénéfice net estimé", value: net.formattedSignedEUR())
                        .foregroundStyle(net >= 0 ? KardsTokens.gain : KardsTokens.loss)
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Vendre")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                if saleRecorded {
                    KardsActionBar(primary: .init("Fermer", icon: "checkmark") { dismiss() })
                } else {
                    KardsActionBar(primary: .init("Vendre", icon: "eurosign",
                                                  isEnabled: !itemName.trimmingCharacters(in: .whitespaces).isEmpty && grossAmount > 0) {
                        recordSale()
                    })
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(saleRecorded ? "Fermer" : "Annuler") { dismiss() }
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
                platformFees = Self.defaultFees(gross: grossAmount, channel: channel)
            }
        }
    }

    static func defaultFees(gross: Double, channel: SaleChannel) -> Double {
        (gross * channel.defaultFeePercent).rounded() / 100
    }

    private static let logger = Logger(subsystem: "com.pokevault.ultra", category: "quick-sale")

    private func recordSale() {
        guard !saleRecorded else { return }
        let year = Calendar.current.component(.year, from: Date())
        let existingSalesCount: Int
        do {
            existingSalesCount = try modelContext.fetchCount(FetchDescriptor<SaleRecord>())
        } catch {
            Self.logger.error("Comptage des ventes impossible, vente non enregistrée : \(error.localizedDescription, privacy: .public)")
            Haptics.notification(.error)
            return
        }
        let nextNum = existingSalesCount + 1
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
                    saleRecorded = true
                    KardsPersistence.save(modelContext)
                    Haptics.notification(.warning)
                    return
                }
            }
        }

        KardsPersistence.save(modelContext)
        Haptics.notification(.success)
        container.proposeNextStep(after: .saleRecorded(saleID: sale.id, parcelID: parcelId))
        dismiss()
    }
}
