import SwiftUI
import SwiftData

struct ClientsListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ClientContact.totalSpentEUR, order: .reverse) private var clients: [ClientContact]

    @Environment(AppContainer.self) private var container
    @State private var hiddenIDs: Set<UUID> = []
    @State private var showAdd = false
    @State private var name = ""
    @State private var handle = ""
    @State private var platform: SaleChannel = .vinted
    @State private var notes = ""

    var body: some View {
        VStack {
            if clients.isEmpty {
                EmptyStateView(
                    title: "Aucun client",
                    message: "Note ici tes acheteurs réguliers.",
                    systemImage: "person.2"
                )
            } else {
                List {
                    Group {
                    ForEach(clients.filter { !hiddenIDs.contains($0.id) }) { client in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(client.name).font(KardsFont.cardTitle)
                                Text("\(client.handle) • \(client.platform.label) • \(client.orderCount) commande\(client.orderCount > 1 ? "s" : "")")
                                    .font(KardsFont.caption)
                                    .foregroundStyle(KardsTokens.textSecondary)
                            }
                            Spacer()
                            Text(client.totalSpentEUR.formattedEUR())
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                                .font(.subheadline.bold())
                                .currencyStyle()
                        }
                        .kardsCard(padding: KardsMetrics.s4)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .kardsRowActions(
                            primary: .init("Copier le pseudo", icon: "doc.on.doc") {
                                UIPasteboard.general.string = client.handle.isEmpty ? client.name : client.handle
                                container.showKardsToast("Pseudo copié")
                            },
                            secondary: .init(client.isBlocked ? "Débloquer" : "Bloquer", icon: "hand.raised", tint: KardsTokens.warning) {
                                client.isBlocked.toggle()
                                KardsPersistence.save(modelContext)
                            },
                            menu: [.init("Supprimer", icon: "trash", isDestructive: true) {
                                KardsUndoableDelete.run(id: client.id, hidden: $hiddenIDs, message: "\(client.name) supprimé",
                                                        container: container) {
                                    modelContext.delete(client)
                                    KardsPersistence.save(modelContext)
                                }
                            }]
                        )
                    }
                }
                    .listRowBackground(Color.clear)
                }
                .kardsListStyle()
                .listStyle(.plain)
            }

            Button { showAdd = true } label: {
                Label("Nouveau client", systemImage: "person.badge.plus").frame(maxWidth: .infinity)
            }
            .buttonStyle(KardsProminentStyle())
            .tint(KardsTokens.accent())
            .padding(.horizontal, KardsMetrics.s5)
            .padding(.bottom, KardsMetrics.dockClearance)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .sheet(isPresented: $showAdd) {
            NavigationStack {
                Form {
                    Group {
                    TextField("Nom", text: $name)
                    TextField("Pseudo (@vinted / Cardmarket)", text: $handle)
                    Picker("Plateforme", selection: $platform) {
                        ForEach(SaleChannel.allCases) { p in Text(p.label).tag(p) }
                    }
                    TextField("Notes", text: $notes)
                }
                    .listRowBackground(KardsListRowBackground())
                }
                .kardsListStyle()
                .navigationTitle("Nouveau client")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annuler") { showAdd = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Créer") {
                            modelContext.insert(ClientContact(name: name, handle: handle, platform: platform, notes: notes))
                            KardsPersistence.save(modelContext)
                            name = ""; handle = ""; notes = ""
                            showAdd = false
                        }
                        .disabled(name.isEmpty)
                    }
                }
            }
        }
    }
}
