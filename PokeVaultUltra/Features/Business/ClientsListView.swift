import SwiftUI
import SwiftData

struct ClientsListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ClientContact.totalSpentEUR, order: .reverse) private var clients: [ClientContact]

    @State private var showAdd = false
    @State private var name = ""
    @State private var handle = ""
    @State private var platform: SaleChannel = .vinted
    @State private var notes = ""

    var body: some View {
        VStack {
            if clients.isEmpty {
                EmptyStateView(
                    title: "CRM Clients vide",
                    message: "Enregistrez vos acheteurs réguliers Vinted, Cardmarket et boutique.",
                    systemImage: "person.2",
                    actionTitle: "Ajouter un client"
                ) { showAdd = true }
            } else {
                List {
                    Group {
                    ForEach(clients) { client in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(client.name).font(KardsFont.cardTitle)
                                Text("\(client.handle) • \(client.platform.label) • \(client.orderCount) cmd")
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
                    }
                    .onDelete { idx in
                        for i in idx { modelContext.delete(clients[i]) }
                        KardsPersistence.save(modelContext)
                    }
                }
                    .listRowBackground(KardsTokens.surface)
                }
                .kardsListStyle()
                .listStyle(.plain)
            }

            Button { showAdd = true } label: {
                Label("Nouveau client", systemImage: "person.badge.plus").frame(maxWidth: .infinity)
            }
            .buttonStyle(KardsProminentStyle())
            .tint(KardsTokens.accent())
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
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
                    .listRowBackground(KardsTokens.surface)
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
