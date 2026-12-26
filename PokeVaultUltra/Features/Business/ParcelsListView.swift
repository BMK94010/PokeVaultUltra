import SwiftUI
import SwiftData

struct ParcelsListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Parcel.createdAt, order: .reverse) private var parcels: [Parcel]
    @Query private var supplies: [SupplyItem]

    @State private var showAdd = false
    @State private var showThermalCropper = false
    @State private var deductSuppliesOnCreate = true
    @State private var copiedToast: String?
    @State private var tracking = ""
    @State private var carrier = "Mondial Relay"
    @State private var recipient = ""
    @State private var summary = ""
    @State private var filter: ParcelFilter = .toShip

    enum ParcelFilter: String, CaseIterable, Identifiable {
        case toShip = "À préparer", inTransit = "En route", delivered = "Livrés", all = "Tous"
        var id: String { rawValue }

        func matches(_ status: ParcelStatus) -> Bool {
            switch self {
            case .toShip: return status == .toPrepare || status == .packed
            case .inTransit: return status == .shipped
            case .delivered: return status == .delivered
            case .all: return true
            }
        }
    }

    private var filteredParcels: [Parcel] { parcels.filter { filter.matches($0.status) } }

    private func filterTitle(_ f: ParcelFilter) -> String {
        let n = parcels.filter { f.matches($0.status) }.count
        return f == .all || n == 0 ? f.rawValue : "\(f.rawValue) · \(n)"
    }

    var body: some View {
        VStack {
            if parcels.isEmpty {
                EmptyStateView(
                    title: "Aucun colis",
                    message: "Créez un colis manuellement ou depuis une vente rapide.",
                    systemImage: "shippingbox",
                    actionTitle: "Nouveau colis"
                ) { showAdd = true }
            } else {
                KardsSegmented(items: ParcelFilter.allCases, selection: $filter, title: { filterTitle($0) })
                    .padding(.horizontal, KardsMetrics.s4)
                    .padding(.top, KardsMetrics.s2)
                List {
                    Group {
                    ForEach(filteredParcels) { parcel in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(parcel.recipientName.isEmpty ? "Destinataire" : parcel.recipientName)
                                    .font(KardsFont.cardTitle)
                                Spacer()
                                StatusBadge(text: parcel.status.label, color: parcel.status.color, icon: parcel.status.icon)
                            }
                            Text("\(parcel.carrier) • \(parcel.trackingNumber.isEmpty ? "Sans n° suivi" : parcel.trackingNumber)")
                                .font(KardsFont.caption)
                                .foregroundStyle(KardsTokens.textSecondary)
                            if !parcel.saleSummary.isEmpty {
                                Text(parcel.saleSummary).font(KardsFont.micro).foregroundStyle(KardsTokens.textSecondary)
                            }
                            if parcel.status == .delivered {
                                Label("Mails Vinted archivés à la prochaine lecture Gmail", systemImage: "archivebox")
                                    .font(KardsFont.micro)
                                    .foregroundStyle(KardsTokens.gain)
                            }
                            HStack(spacing: 6) {
                                ForEach([ParcelStatus.toPrepare, .packed, .shipped, .delivered], id: \.self) { st in
                                    Button(st.label) {
                                        advanceStatus(parcel: parcel, to: st)
                                    }
                                    .kardsFont(10, weight: .semibold)
                                    .buttonStyle(KardsQuietStyle())
                                    .tint(parcel.status == st ? st.color : .secondary)
                                }
                            }

                            HStack(spacing: 8) {
                                Button {
                                    let msg = "Bonjour ! Ta commande (\(parcel.saleSummary.isEmpty ? "carte Pokémon" : parcel.saleSummary)) est bien protégée sous sleeve + toploader + carton rigide. Envoi très rapide !"
                                    UIPasteboard.general.string = msg
                                    copiedToast = "Message « Protégé » copié !"
                                    Haptics.notification(.success)
                                } label: {
                                    Label("Msg Protégé", systemImage: "doc.on.doc")
                                        .kardsFont(10, weight: .semibold)
                                }
                                .buttonStyle(KardsQuietStyle())
                                .tint(KardsTokens.info)

                                Button {
                                    let trackPart = parcel.trackingNumber.isEmpty ? "" : " (suivi : \(parcel.trackingNumber))"
                                    let msg = "Bonjour ! Ton colis est déposé chez \(parcel.carrier)\(trackPart). Bonne réception et merci pour ta confiance !"
                                    UIPasteboard.general.string = msg
                                    copiedToast = "Message « Déposé » copié !"
                                    Haptics.notification(.success)
                                } label: {
                                    Label("Msg Déposé", systemImage: "paperplane.fill")
                                        .kardsFont(10, weight: .semibold)
                                }
                                .buttonStyle(KardsQuietStyle())
                                .tint(KardsTokens.accent())

                                printMenu(parcel)
                            }
                        }
                        .kardsCard(padding: 12, radius: 16)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .padding(.vertical, 4)
                    }
                    .onDelete { idx in
                        let visible = filteredParcels
                        for i in idx { modelContext.delete(visible[i]) }
                        KardsPersistence.save(modelContext)
                    }
                }
                    .listRowBackground(KardsTokens.surface)
                }
                .kardsListStyle()
                .listStyle(.plain)
            }

            if let copiedToast {
                Text(copiedToast)
                    .font(KardsFont.caption)
                    .foregroundStyle(KardsTokens.gain)
                    .padding(.vertical, 2)
            }

            HStack(spacing: 8) {
                Button { showAdd = true } label: {
                    Label("Nouveau colis", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(KardsProminentStyle())
                .tint(KardsTokens.accent())

                Button { showThermalCropper = true; Haptics.selection() } label: {
                    Label("Thermique 100×150", systemImage: "printer.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(KardsProminentStyle())
                .tint(KardsTokens.info)
            }
            .font(.footnote.weight(.semibold))
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .sheet(isPresented: $showThermalCropper) { ThermalLabelCropperView() }
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    Group {
                    TextField("Destinataire", text: $recipient)
                    TextField("Transporteur (Mondial Relay, La Poste…)", text: $carrier)
                    TextField("Numéro de suivi", text: $tracking)
                    TextField("Contenu (ex: Dracaufeu 151)", text: $summary)
                    Toggle("Déduire auto 1 sleeve + 1 toploader + 1 enveloppe", isOn: $deductSuppliesOnCreate)
                }
                    .listRowBackground(KardsTokens.surface)
                }
                .kardsListStyle()
                .navigationTitle("Nouveau colis")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annuler") { showAdd = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Créer") {
                            let newParcel = Parcel(
                                trackingNumber: tracking,
                                carrier: carrier,
                                status: .toPrepare,
                                recipientName: recipient,
                                saleSummary: summary
                            )
                            if deductSuppliesOnCreate {
                                newParcel.suppliesDeducted = true
                                for cat in [SupplyCategory.sleeves, .toploaders, .enveloppes] {
                                    if let sup = supplies.first(where: { $0.category == cat && $0.quantity > 0 }) {
                                        sup.quantity = max(0, sup.quantity - 1)
                                        sup.updatedAt = Date()
                                    }
                                }
                            }
                            modelContext.insert(newParcel)
                            KardsPersistence.save(modelContext)
                            tracking = ""; recipient = ""; summary = ""
                            showAdd = false
                        }
                    }
                }
            }
        }
    }

    private func advanceStatus(parcel: Parcel, to newStatus: ParcelStatus) {
        parcel.status = newStatus
        if newStatus == .packed && !parcel.suppliesDeducted {
            parcel.suppliesDeducted = true
            for cat in [SupplyCategory.sleeves, .toploaders, .enveloppes] {
                if let sup = supplies.first(where: { $0.category == cat && $0.quantity > 0 }) {
                    sup.quantity = max(0, sup.quantity - 1)
                    sup.updatedAt = Date()
                }
            }
        }
        if newStatus == .shipped { parcel.shippedAt = Date() }
        if newStatus == .delivered { parcel.deliveredAt = Date() }
        KardsPersistence.save(modelContext)
        Haptics.selection()
    }
}

extension ParcelsListView {
    func printMenu(_ parcel: Parcel) -> some View {
        Menu {
            if let url = ParcelLabelLinker.labelURL(for: parcel) {
                Button {
                    KardsPrintQueue.shared.reprint(fileAt: url, title: "Bordereau \(parcel.recipientName)")
                } label: { Label("Réimprimer le bordereau 100×150", systemImage: "arrow.clockwise") }
            }
            Button {
                let slip = ThermalLabelTemplates.packingSlip(recipient: parcel.recipientName, summary: parcel.saleSummary,
                                                             carrier: parcel.carrier, tracking: parcel.trackingNumber,
                                                             message: KardsPrintQueue.shared.thankYouMessage)
                KardsPrintQueue.shared.printImages([slip], label: "Bon de colis")
            } label: { Label("Imprimer le bon de colis", systemImage: "list.bullet.rectangle") }
        } label: {
            Label("Imprimer", systemImage: "printer.fill").kardsFont(10, weight: .semibold)
        }
        .buttonStyle(KardsQuietStyle())
        .tint(KardsTokens.gain)
        .accessibilityLabel("Imprimer pour ce colis")
    }
}
