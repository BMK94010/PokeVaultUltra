import SwiftUI

/// Tools that used to be separate entries and now open as one screen with tabs.
struct KardsToolGroup {
    struct Member: Identifiable, Hashable {
        let destination: KardsPortalDestination
        let label: String
        var id: String { destination.rawValue }
    }

    let lead: KardsPortalDestination
    let members: [Member]

    static let all: [KardsToolGroup] = [
        .init(lead: .wishlist, members: [.init(destination: .wishlist, label: "Envies"), .init(destination: .wishlistRadar, label: "Alertes de prix")]),
        .init(lead: .photoStudio, members: [.init(destination: .photoStudio, label: "Prise de vue"), .init(destination: .vintedPhotos, label: "Recadrage")]),
        .init(lead: .lotBuyout, members: [
            .init(destination: .lotScan, label: "Scanner"), .init(destination: .lotBuyout, label: "Racheter"),
            .init(destination: .lotSplit, label: "Dégrouper"), .init(destination: .offerSimulator, label: "Offres"),
            .init(destination: .sealedEV, label: "Scellé")
        ]),
        .init(lead: .fiscal, members: [.init(destination: .fiscal, label: "Seuils"), .init(destination: .urssafInvoice, label: "Factures")]),
        .init(lead: .repricing, members: [.init(destination: .repricing, label: "Selon la cote"), .init(destination: .smartRepricing, label: "Baisses sûres")]),
        .init(lead: .thermalCropper, members: [
            .init(destination: .thermalCropper, label: "Bordereaux"), .init(destination: .qrLabels, label: "Étiquettes"),
            .init(destination: .bluetoothPrinter, label: "Imprimante"), .init(destination: .labelScanner, label: "Scanner")
        ]),
        .init(lead: .pdfBackup, members: [.init(destination: .pdfBackup, label: "Bilan"), .init(destination: .digitalTwin, label: "Export complet")]),
        .init(lead: .settings, members: [.init(destination: .settings, label: "Réglages"), .init(destination: .systemControl, label: "Apparence")])
    ]

    /// The group a destination opens, whether it is the lead or a merged member.
    static func group(containing destination: KardsPortalDestination) -> KardsToolGroup? {
        all.first { $0.lead == destination || $0.members.contains { $0.destination == destination } }
    }

    /// Destinations that no longer have their own entry in the catalog.
    static let absorbed: Set<KardsPortalDestination> = Set(
        all.flatMap { group in group.members.map(\.destination).filter { $0 != group.lead } }
    )

    /// The catalog entry that now opens `destination`.
    static func lead(for destination: KardsPortalDestination) -> KardsPortalDestination {
        group(containing: destination)?.lead ?? destination
    }
}

/// One screen for a group of merged tools: tabs on top, the selected tool below.
struct KardsToolGroupScreen: View {
    let group: KardsToolGroup
    @State private var selection: KardsToolGroup.Member

    init(group: KardsToolGroup, opening destination: KardsPortalDestination) {
        self.group = group
        _selection = State(initialValue: group.members.first { $0.destination == destination } ?? group.members[0])
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if group.members.count > 3 {
                    ScrollViewReader { reader in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: KardsMetrics.s2) {
                                ForEach(group.members) { member in
                                    KardsChip(member.label, isSelected: member == selection) { selection = member }
                                        .id(member.id)
                                }
                            }
                        }
                        .onChange(of: selection, initial: true) { _, current in
                            reader.scrollTo(current.id, anchor: .center)
                        }
                    }
                } else {
                    KardsSegmented(items: group.members, selection: $selection) { $0.label }
                }
            }
            .padding(.horizontal, KardsMetrics.s4)
            .padding(.top, KardsMetrics.s4).padding(.bottom, KardsMetrics.s2)
            KardsFeatureScreen(destination: selection.destination, standalone: true)
                .id(selection.id)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(KardsBackdrop())
    }
}
