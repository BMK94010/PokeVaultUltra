import SwiftUI

// MARK: - Paramètres > Connexion Devin (X-API-Key Keychain + Live LED + Ping Latence ms)

struct DevinConnectionView: View {
    @Environment(\.kards) private var k

    @State private var baseURLInput: String = ""
    @State private var apiKeyInput: String = ""
    @State private var hmacSecretInput: String = ""
    @State private var connectionState: BridgeConnectionState = .disconnected
    @State private var pingResultText: String? = nil
    @State private var isPinging: Bool = false
    @State private var statusBanner: String? = nil
    @State private var observerId: UUID? = nil

    private var ledColor: Color {
        switch connectionState {
        case .connected: return .green
        case .connecting, .reconnecting: return .orange
        case .disconnected: return .red
        }
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    Circle()
                        .fill(ledColor)
                        .frame(width: 12, height: 12)
                        .shadow(color: ledColor.opacity(0.6), radius: 4)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Statut Bridge Temps Réel")
                            .font(.subheadline.bold())
                        Text(connectionState.label)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let pingResultText {
                        Text(pingResultText)
                            .font(.caption.bold().monospacedDigit())
                            .foregroundStyle(.green)
                    }
                }
            } header: {
                Text("Connexion Devin-iPhone Bridge")
            }

            Section {
                TextField("https://bridge.ton-domaine.fr", text: $baseURLInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)

                SecureField("X-API-Key (pk_live_…)", text: $apiKeyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                SecureField("Secret HMAC-SHA256 (optionnel)", text: $hmacSecretInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text("Identifiants (Stockés dans le Keychain iOS)")
            } footer: {
                Text("Aucune clé n'est jamais enregistrée dans UserDefaults ni dans le code. Seul le Keychain iOS est utilisé.")
            }

            Section("Actions") {
                Button {
                    saveCredentials()
                } label: {
                    Label("Enregistrer dans le Keychain", systemImage: "lock.shield.fill")
                }

                Button {
                    runPing()
                } label: {
                    HStack {
                        Label("Ping Devin", systemImage: "bolt.horizontal.circle.fill")
                        Spacer()
                        if isPinging { ProgressView() }
                    }
                }
                .disabled(isPinging)

                Button {
                    Task { await DevinBridgeManager.shared.connectStream() }
                } label: {
                    Label("Connecter le flux WebSocket (Mini-Deck)", systemImage: "antenna.radiowaves.left.and.right")
                }

                Button(role: .destructive) {
                    Task { await DevinBridgeManager.shared.disconnectStream() }
                } label: {
                    Label("Déconnecter le flux", systemImage: "xmark.circle")
                }
            }

            if let statusBanner {
                Section {
                    Text(statusBanner)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Connexion Devin")
        .task {
            let creds = await DevinBridgeManager.shared.loadCredentials()
            baseURLInput = creds.baseURL
            apiKeyInput = creds.apiKey
            hmacSecretInput = creds.hmacSecret
            observerId = await DevinBridgeManager.shared.onStateChange { newState in
                Task { @MainActor in
                    connectionState = newState
                }
            }
        }
        .onDisappear {
            if let id = observerId {
                Task { await DevinBridgeManager.shared.removeObservers(ids: [id]) }
            }
        }
    }

    private func saveCredentials() {
        Task {
            do {
                try await DevinBridgeManager.shared.saveCredentials(
                    baseURL: baseURLInput,
                    apiKey: apiKeyInput,
                    hmacSecret: hmacSecretInput
                )
                Haptics.success()
                statusBanner = "Identifiants sauvegardés de façon chiffrée dans le Keychain iOS."
            } catch {
                statusBanner = error.localizedDescription
            }
        }
    }

    private func runPing() {
        isPinging = true
        pingResultText = nil
        Task {
            defer { isPinging = false }
            do {
                try await DevinBridgeManager.shared.saveCredentials(
                    baseURL: baseURLInput,
                    apiKey: apiKeyInput,
                    hmacSecret: hmacSecretInput
                )
                let ms = try await DevinBridgeManager.shared.ping()
                pingResultText = "\(ms) ms"
                statusBanner = "Ping réussi : latence réelle \(ms) ms."
                Haptics.success()
            } catch {
                statusBanner = "Échec Ping : \(error.localizedDescription)"
                Haptics.notification(.warning)
            }
        }
    }
}
