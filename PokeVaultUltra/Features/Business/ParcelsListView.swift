import SwiftUI
import SwiftData

struct ParcelsListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Parcel.createdAt, order: .reverse) private var parcels: [Parcel]
    @Query private var supplies: [SupplyItem]

    @State private var showAdd = false
    @State private var showThermalCropper = false
    @State private var tracking = ""
    @State private var carrier = "Mondial Relay"
    @State private var recipient = ""
    @State private var summary = ""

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
                List {
                    ForEach(parcels) { parcel in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(parcel.recipientName.isEmpty ? "Destinataire" : parcel.recipientName)
                                    .font(PVTypography.cardTitle)
                                Spacer()
                                StatusBadge(text: parcel.status.label, color: parcel.status.color, icon: parcel.status.icon)
                            }
                            Text("\(parcel.carrier) • \(parcel.trackingNumber.isEmpty ? "Sans n° suivi" : parcel.trackingNumber)")
                                .font(PVTypography.caption)
                                .foregroundStyle(PVTheme.textSecondary)
                            if !parcel.saleSummary.isEmpty {
                                Text(parcel.saleSummary).font(PVTypography.micro).foregroundStyle(PVTheme.textSecondary)
                            }
                            HStack(spacing: 6) {
                                ForEach([ParcelStatus.toPrepare, .packed, .shipped, .delivered], id: \.self) { st in
                                    Button(st.label) {
                                        advanceStatus(parcel: parcel, to: st)
                                    }
                                    .font(.system(size: 10, weight: .semibold))
                                    .buttonStyle(.bordered)
                                    .tint(parcel.status == st ? st.color : .secondary)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .onDelete { idx in
                        for i in idx { modelContext.delete(parcels[i]) }
                        try? modelContext.save()
                    }
                }
                .listStyle(.plain)
            }

            HStack(spacing: 8) {
                Button { showAdd = true } label: {
                    Label("Nouveau colis", systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(PVTheme.accentPrimary)

                Button { showThermalCropper = true; Haptics.selection() } label: {
                    Label("Thermique 100×150", systemImage: "printer.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.teal)
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .sheet(isPresented: $showThermalCropper) { ThermalLabelCropperView() }
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    TextField("Destinataire", text: $recipient)
                    TextField("Transporteur (Mondial Relay, La Poste…)", text: $carrier)
                    TextField("Numéro de suivi", text: $tracking)
                    TextField("Contenu (ex: Dracaufeu 151)", text: $summary)
                }
                .navigationTitle("Nouveau colis")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annuler") { showAdd = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Créer") {
                            modelContext.insert(Parcel(
                                trackingNumber: tracking,
                                carrier: carrier,
                                status: .toPrepare,
                                recipientName: recipient,
                                saleSummary: summary
                            ))
                            try? modelContext.save()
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
        try? modelContext.save()
        Haptics.selection()
    }
}
