import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct PokePokaSyncSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container

    @State private var panelURL: String = PokePokaCloudSyncClient.defaultBaseURL
    @State private var apiToken: String = ""
    @State private var selectedMode: PokePokaImportMode = .merge
    @State private var previewPayload: PokePokaSyncPayloadDTO?
    @State private var showFileImporter = false
    @State private var isBusy = false
    @State private var statusMessage: String?
    @State private var errorMessage: String?

    private let syncService = PokePokaSyncService()

    var body: some View {
        NavigationStack {
            Form {
                Section("Compte Google lié") {
                    LabeledContent("Compte autorisé", value: PokePokaCloudSyncClient.linkedGoogleEmail)
                    TextField("URL du panel", text: $panelURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    SecureField("Clé d'appairage (ppk_…)", text: $apiToken)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        Task { await saveAndVerify() }
                    } label: {
                        Label("Enregistrer et tester la connexion", systemImage: "checkmark.shield.fill")
                    }
                    .disabled(isBusy || apiToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                Section("Synchronisation Live pokepoka.com") {
                    Button {
                        Task { await pullFromPanel() }
                    } label: {
                        Label("Importer depuis pokepoka.com (Pull)", systemImage: "arrow.down.circle.fill")
                    }
                    .disabled(isBusy)

                    Button {
                        Task { await pushToPanel() }
                    } label: {
                        Label("Envoyer mon stock vers pokepoka.com (Push)", systemImage: "arrow.up.circle.fill")
                    }
                    .disabled(isBusy)

                    Button {
                        showFileImporter = true
                    } label: {
                        Label("Importer un fichier JSON manuel", systemImage: "doc.badge.plus")
                    }
                    .disabled(isBusy)
                }

                if let statusMessage {
                    Section {
                        Text(statusMessage)
                            .font(.subheadline)
                            .foregroundStyle(KardsTokens.gain)
                    }
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundStyle(KardsTokens.loss)
                    }
                }

                if let payload = previewPayload {
                    Section("Aperçu des données reçues") {
                        LabeledContent("Articles en stock", value: "\(payload.stockItems.count)")
                        LabeledContent("Ventes / Recettes", value: "\(payload.sales.count)")
                        LabeledContent("Achats", value: "\(payload.purchases.count)")
                        LabeledContent("Colis", value: "\(payload.parcels.count)")
                        LabeledContent("Fournitures", value: "\(payload.supplies.count)")
                        LabeledContent("Clients", value: "\(payload.clients.count)")

                        Picker("Mode", selection: $selectedMode) {
                            ForEach(PokePokaImportMode.allCases) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        Button {
                            applyImport(payload)
                        } label: {
                            Text("Confirmer l'import (\(selectedMode.rawValue))")
                                .frame(maxWidth: .infinity)
                                .fontWeight(.semibold)
                        }
                        .buttonStyle(KardsProminentStyle())
                        .tint(KardsTokens.accent())
                    }
                }
            }
            .navigationTitle("Synchro pokepoka.com")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .task {
                if let creds = await PokePokaCloudSyncClient.shared.loadCredentials() {
                    panelURL = creds.baseURL
                    apiToken = creds.token
                }
            }
            .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.json]) { result in
                switch result {
                case .success(let url):
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    do {
                        let data = try Data(contentsOf: url)
                        previewPayload = try syncService.parsePayload(from: data)
                        errorMessage = nil
                    } catch {
                        errorMessage = "JSON invalide : \(error.localizedDescription)"
                    }
                case .failure(let error):
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func saveAndVerify() async {
        isBusy = true
        defer { isBusy = false }
        errorMessage = nil
        do {
            try await PokePokaCloudSyncClient.shared.savePairing(baseURL: panelURL, token: apiToken)
            let status = try await PokePokaCloudSyncClient.shared.checkStatus()
            statusMessage = "Connecté à \(status.shop ?? "PokéPoka") (\(status.accountEmail)) · \(status.stockCount) cartes, \(status.salesCount) ventes."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func pullFromPanel() async {
        isBusy = true
        defer { isBusy = false }
        errorMessage = nil
        do {
            let payload = try await PokePokaCloudSyncClient.shared.pullSnapshot()
            previewPayload = payload
            statusMessage = "Snapshot téléchargé (\(payload.stockItems.count) articles)."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func pushToPanel() async {
        isBusy = true
        defer { isBusy = false }
        errorMessage = nil
        do {
            let res = try await PokePokaCloudSyncClient.shared.pushStockItems(from: modelContext)
            statusMessage = "Synchro Push OK (\(res.accountEmail)) : \(res.inserted) ajoutés, \(res.updated) mis à jour."
            container.showKardsToast("Stock envoyé vers pokepoka.com")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func applyImport(_ payload: PokePokaSyncPayloadDTO) {
        do {
            let count = try syncService.applyPayload(payload, mode: selectedMode, context: modelContext)
            statusMessage = "\(count) éléments synchronisés depuis pokepoka.com."
            container.showKardsToast("Import PokéPoka réussi (\(count) éléments)")
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
