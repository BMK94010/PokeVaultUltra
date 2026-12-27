import SwiftUI
import SwiftData

struct ParcelsListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @State private var hiddenIDs: Set<UUID> = []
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
    @State private var parcelToDelete: Parcel?
    @State var proofParcel: Parcel?
    @State private var isPrintingDay = false
    @State private var bulkTarget: ParcelStatus?

    enum ParcelFilter: String, CaseIterable, Identifiable {
        case toShip = "À envoyer", inTransit = "En route", delivered = "Livrés", all = "Tous"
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

    private var filteredParcels: [Parcel] { parcels.filter { filter.matches($0.status) && !hiddenIDs.contains($0.id) } }

    private func filterTitle(_ f: ParcelFilter) -> String {
        let n = parcels.filter { f.matches($0.status) }.count
        return f == .all || n == 0 ? f.rawValue : "\(f.rawValue) · \(n)"
    }

    var body: some View {
        VStack {
            if parcels.isEmpty {
                KardsEmptyState(title: "Aucun colis", message: "Crée un colis ici ou depuis une vente rapide.",
                                actionTitle: "Nouveau colis") { showAdd = true }
                    .padding(.horizontal, KardsMetrics.s5)
                Spacer(minLength: 0)
            } else {
                KardsSegmented(items: ParcelFilter.allCases, selection: $filter, title: { filterTitle($0) })
                    .padding(.horizontal, KardsMetrics.s4)
                    .padding(.top, KardsMetrics.s2)
                if filteredParcels.isEmpty {
                    KardsEmptyState(title: "Rien dans « \(filter.rawValue) »",
                                    message: "\(parcels.count) colis dans les autres statuts.",
                                    actionTitle: "Tout afficher") { filter = .all }
                        .padding(.horizontal, KardsMetrics.s5)
                    Spacer(minLength: 0)
                }
                List {
                    Group {
                    ForEach(filteredParcels) { parcel in
                        ParcelCard(parcel: parcel,
                                   onStatus: { advanceStatus(parcel: parcel, to: $0) },
                                   onCopy: { copy($0, toast: $1) },
                                   onDelete: { parcelToDelete = parcel },
                                   onProof: { proofParcel = parcel }) { printMenu(parcel) }
                        .kardsCard(padding: KardsMetrics.s3)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .padding(.vertical, 4)
                        .kardsRowActions(primary: nextStepAction(parcel), secondary: reprintAction(parcel), menu: parcelMenu(parcel))
                    }
                }
                    .listRowBackground(KardsListRowBackground())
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

            HStack(spacing: KardsMetrics.s2) {
                KardsButton(isPrintingDay ? "Recherche des bordereaux…" : "Imprimer les bordereaux du jour", icon: "printer.fill", compact: true) {
                    Haptics.selection()
                    Task { await printDay() }
                }
                .disabled(isPrintingDay)
                .accessibilityHint("Récupère les bordereaux Vinted reçus par e-mail, les découpe en 100 × 150 et les envoie à l'imprimante")
                Menu {
                    Button { showAdd = true } label: { Label("Nouveau colis", systemImage: "plus") }
                    Button { showThermalCropper = true } label: { Label("Choisir des bordereaux PDF", systemImage: "doc.badge.plus") }
                    let toPack = parcels.filter { $0.status == .toPrepare }.count
                    let toShip = parcels.filter { $0.status == .packed }.count
                    if toPack > 0 {
                        Button { bulkTarget = .packed } label: { Label("Marquer emballés (\(toPack))", systemImage: ParcelStatus.packed.icon) }
                    }
                    if toShip > 0 {
                        Button { bulkTarget = .shipped } label: { Label("Marquer expédiés (\(toShip))", systemImage: ParcelStatus.shipped.icon) }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(KardsTokens.text)
                        .frame(width: 48, height: 48)
                        .background(KardsTokens.surfaceRaised, in: Circle())
                }
                .accessibilityLabel("Nouveau colis, bordereaux PDF, marquer plusieurs colis")
            }
            .padding(.horizontal, KardsMetrics.s5)
            .padding(.bottom, KardsMetrics.dockClearance)
        }
        .sheet(isPresented: $showThermalCropper) { ThermalLabelCropperView() }
        .confirmationDialog(bulkTitle, isPresented: Binding(get: { bulkTarget != nil }, set: { if !$0 { bulkTarget = nil } }),
                            titleVisibility: .visible) {
            Button("Confirmer") { advanceAll() }
            Button("Annuler", role: .cancel) { bulkTarget = nil }
        }
        .sheet(item: $proofParcel) { parcel in
            ParcelProofHashView(buyer: parcel.recipientName, tracking: parcel.trackingNumber)
        }
        .confirmationDialog("Supprimer ce colis ?", isPresented: Binding(get: { parcelToDelete != nil }, set: { if !$0 { parcelToDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Supprimer le colis", role: .destructive) {
                if let parcel = parcelToDelete {
                    let name = parcel.recipientName.isEmpty ? "Colis" : "Colis \(parcel.recipientName)"
                    KardsUndoableDelete.run(id: parcel.id, hidden: $hiddenIDs, message: "\(name) supprimé", container: container) {
                        modelContext.delete(parcel)
                        KardsPersistence.save(modelContext)
                    }
                }
                parcelToDelete = nil
            }
            .accessibilityLabel("Confirmer la suppression du colis")
            Button("Annuler", role: .cancel) { parcelToDelete = nil }
                .accessibilityLabel("Annuler la suppression")
        } message: {
            Text("La vente liée et le bordereau ne sont pas supprimés.")
        }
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
                    .listRowBackground(KardsListRowBackground())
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
                            container.proposeNextStep(after: .parcelCreated(parcelID: newParcel.id))
                            tracking = ""; recipient = ""; summary = ""
                            showAdd = false
                        }
                    }
                }
            }
        }
    }

    private var bulkSource: [Parcel] {
        switch bulkTarget {
        case .packed: return parcels.filter { $0.status == .toPrepare }
        case .shipped: return parcels.filter { $0.status == .packed }
        default: return []
        }
    }

    private var bulkTitle: String {
        let n = bulkSource.count
        return "Marquer \(n) colis \(bulkTarget == .shipped ? "expédié" : "emballé")\(n > 1 ? "s" : "") ?"
    }

    private func advanceAll() {
        guard let target = bulkTarget else { return }
        let batch = bulkSource
        batch.forEach { advanceStatus(parcel: $0, to: target) }
        bulkTarget = nil
        copiedToast = "\(batch.count) colis mis à jour"
    }

    /// Prints what is already waiting; otherwise asks Gmail for today's labels first.
    private func printDay() async {
        isPrintingDay = true
        defer { isPrintingDay = false }
        let queue = KardsPrintQueue.shared
        if queue.pending.isEmpty {
            await GmailSalesSyncService.shared.syncNow(context: modelContext)
        }
        let sent = queue.printPending()
        if sent > 0 {
            copiedToast = "\(sent) bordereau\(sent > 1 ? "x" : "") envoyé\(sent > 1 ? "s" : "") à l'imprimante"
        } else if queue.pending.isEmpty {
            copiedToast = GmailSalesSyncService.shared.status
                ?? "Aucun bordereau à imprimer aujourd'hui. Tu peux en choisir en PDF dans le menu."
        } else {
            copiedToast = "Imprimante indisponible : \(queue.pending.count) bordereau\(queue.pending.count > 1 ? "x" : "") en attente."
        }
    }

    private func copy(_ message: String, toast: String) {
        UIPasteboard.general.string = message
        copiedToast = toast
        Haptics.notification(.success)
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
    func nextStepAction(_ parcel: Parcel) -> KardsRowAction? {
        let next: (ParcelStatus, String)? = switch parcel.status {
        case .toPrepare: (.packed, "Emballé")
        case .packed: (.shipped, "Expédié")
        case .shipped, .issue: (.delivered, "Livré")
        case .delivered: nil
        }
        guard let next else { return nil }
        return .init(next.1, icon: next.0.icon, tint: KardsTokens.gain) { advanceStatus(parcel: parcel, to: next.0) }
    }

    func reprintAction(_ parcel: Parcel) -> KardsRowAction? {
        guard let url = ParcelLabelLinker.labelURL(for: parcel) else { return nil }
        return .init("Réimprimer", icon: "printer.fill", tint: KardsTokens.info) {
            KardsPrintQueue.shared.reprint(fileAt: url, title: "Bordereau \(parcel.recipientName)")
        }
    }

    func parcelMenu(_ parcel: Parcel) -> [KardsRowAction] {
        var actions: [KardsRowAction] = []
        if !parcel.trackingNumber.isEmpty {
            actions.append(.init("Copier le n° de suivi", icon: "doc.on.doc") {
                copy(parcel.trackingNumber, toast: "N° de suivi copié")
            })
        }
        actions.append(.init("Preuve d'emballage", icon: "checkmark.seal") { proofParcel = parcel })
        if parcel.status != .issue {
            actions.append(.init("Signaler un litige", icon: ParcelStatus.issue.icon) { advanceStatus(parcel: parcel, to: .issue) })
        }
        actions.append(.init("Supprimer le colis", icon: "trash", isDestructive: true) { parcelToDelete = parcel })
        return actions
    }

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
            ParcelCard<EmptyView>.menuLabel("Imprimer", icon: "printer.fill")
        }
        .accessibilityLabel("Imprimer pour ce colis")
    }
}
