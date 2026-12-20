import SwiftUI
import SwiftData
import WebKit
import UniformTypeIdentifiers

struct PokePokaSyncSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container

    @State private var webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
    @State private var selectedMode: PokePokaImportMode = .merge
    @State private var previewPayload: PokePokaSyncPayloadDTO?
    @State private var showFileImporter = false
    @State private var statusMessage: String?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let payload = previewPayload {
                    previewView(payload)
                } else {
                    VStack(spacing: 12) {
                        HStack(spacing: 10) {
                            Button {
                                extractFromWebView()
                            } label: {
                                Label("Extraire du panel", systemImage: "square.and.arrow.down")
                                    .font(.footnote.weight(.semibold))
                            }
                            .buttonStyle(KardsProminentStyle())
                            .tint(KardsTokens.accent())

                            Button {
                                showFileImporter = true
                            } label: {
                                Label("Importer JSON", systemImage: "doc.badge.plus")
                                    .font(.footnote.weight(.semibold))
                            }
                            .buttonStyle(KardsQuietStyle())
                        }
                        .padding(.horizontal)
                        .padding(.top, 8)

                        if let errorMessage {
                            Text(errorMessage)
                                .font(KardsFont.caption)
                                .foregroundStyle(KardsTokens.loss)
                                .padding(.horizontal)
                        }

                        PokePokaWebViewRepresentable(webView: webView)
                            .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rM, style: .continuous))
                            .padding(.horizontal)
                            .padding(.bottom)
                    }
                }
            }
            .background(KardsTokens.canvas)
            .navigationTitle("Synchronisation PokéPoka")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.json]
            ) { result in
                handleJSONImport(result)
            }
            .onAppear {
                if let url = URL(string: "https://pokepoka.com") {
                    webView.load(URLRequest(url: url))
                }
            }
        }
    }

    private func previewView(_ payload: PokePokaSyncPayloadDTO) -> some View {
        Form {
            Group {
            Section("Aperçu des données détectées") {
                LabeledContent("Articles en stock", value: "\(payload.stockItems.count)")
                LabeledContent("Ventes / Recettes", value: "\(payload.sales.count)")
                LabeledContent("Achats", value: "\(payload.purchases.count)")
                LabeledContent("Colis", value: "\(payload.parcels.count)")
                LabeledContent("Fournitures", value: "\(payload.supplies.count)")
                LabeledContent("Clients", value: "\(payload.clients.count)")
            }

            Section("Stratégie d'import") {
                Picker("Mode", selection: $selectedMode) {
                    ForEach(PokePokaImportMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            }

            if let statusMessage {
                Section {
                    Text(statusMessage)
                        .foregroundStyle(KardsTokens.gain)
                }
            }

            Section {
                Button {
                    applyImport(payload)
                } label: {
                    Text("Confirmer l'import (\(selectedMode.rawValue))")
                        .frame(maxWidth: .infinity)
                        .fontWeight(.semibold)
                }
                .buttonStyle(KardsProminentStyle())
                .tint(KardsTokens.accent())

                Button("Retour au navigateur", role: .cancel) {
                    previewPayload = nil
                }
            }
        }
            .listRowBackground(KardsTokens.surface)
        }
        .kardsListStyle()
    }

    private func extractFromWebView() {
        errorMessage = nil
        webView.evaluateJavaScript(PokePokaSyncService.extractionScript) { result, error in
            if let error {
                errorMessage = error.localizedDescription
                return
            }
            guard let jsonString = result as? String,
                  let data = jsonString.data(using: .utf8) else {
                errorMessage = "Aucune donnée PokéPoka détectée sur cette page. Connectez-vous d'abord ou importez un export JSON."
                return
            }
            do {
                let parsed = try container.pokepokaSyncService.parsePayload(from: data)
                if parsed.stockItems.isEmpty && parsed.sales.isEmpty {
                    errorMessage = "Session vide détectée. Ouvrez votre panel vendeur ou utilisez 'Importer JSON'."
                } else {
                    previewPayload = parsed
                }
            } catch {
                errorMessage = "Format PokéPoka non reconnu : \(error.localizedDescription)"
            }
        }
    }

    private func handleJSONImport(_ result: Result<URL, Error>) {
        errorMessage = nil
        switch result {
        case .success(let url):
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                previewPayload = try container.pokepokaSyncService.parsePayload(from: data)
            } catch {
                errorMessage = "Fichier JSON invalide : \(error.localizedDescription)"
            }
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }

    private func applyImport(_ payload: PokePokaSyncPayloadDTO) {
        do {
            let count = try container.pokepokaSyncService.applyPayload(
                payload,
                mode: selectedMode,
                context: modelContext
            )
            statusMessage = "\(count) éléments importés avec succès."
            Task {
                await container.authManager.markPokepokaConnected(email: "pokepoka-sync", sessionToken: nil)
            }
            Haptics.notification(.success)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            Haptics.notification(.error)
        }
    }
}

private struct PokePokaWebViewRepresentable: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
