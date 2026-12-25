import SwiftUI

// MARK: - Paramètres > Connexion Devin (X-API-Key Keychain + Live LED + Ping Latence ms)

struct DevinConnectionView: View {
    @Environment(\.kards) private var k

    @State private var baseURLInput: String = ""
    @State private var apiKeyInput: String = ""
    @State private var hmacSecretInput: String = ""
    @State private var useUnifiedBot: Bool = DevinCardExpertService.shared.useUnifiedBot
    @State private var unifiedBotInput: String = DevinCardExpertService.shared.unifiedBotID
    @State private var connectionState: BridgeConnectionState = .disconnected
    @State private var pingResultText: String? = nil
    @State private var isPinging: Bool = false
    @State private var statusBanner: String? = nil
    @State private var observerId: UUID? = nil
    @State private var devinKeyInput: String = ""
    @State private var hasDevinKey: Bool = DevinCardExpertService.shared.hasSavedDevinKey
    @State private var sessionReport: [String] = []
    @State private var isTestingSessions: Bool = false
    @State private var recreatingChannel: DevinCardChannel? = nil
    @AppStorage("pv.devin.timeoutSeconds.v1") private var devinTimeout: Double = 150
    @ObservedObject private var devinService = DevinCardExpertService.shared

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
                            .foregroundStyle(KardsTokens.gain)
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

            Section {
                Toggle("Router les scans vers mon Bot Devin", isOn: $useUnifiedBot)
                    .onChange(of: useUnifiedBot) { _, val in
                        DevinCardExpertService.shared.saveUnifiedBot(enabled: val, rawIDOrURL: unifiedBotInput)
                    }
                if useUnifiedBot {
                    TextField("bot-xxxx ou lien https://app.devin.ai/…/bots/…", text: $unifiedBotInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        DevinCardExpertService.shared.saveUnifiedBot(enabled: true, rawIDOrURL: unifiedBotInput)
                        unifiedBotInput = DevinCardExpertService.shared.unifiedBotID
                        statusBanner = "Bot Devin enregistré : \(unifiedBotInput)"
                        Haptics.success()
                    } label: {
                        Label("Enregistrer le Bot Devin", systemImage: "cpu.fill")
                    }
                } else {
                    ForEach(DevinCardChannel.allCases) { ch in
                        HStack {
                            Label(ch.rawValue, systemImage: ch.icon)
                                .font(.footnote.weight(.semibold))
                            Spacer()
                            Text(String(ch.defaultSessionID.prefix(8)) + "…")
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Sessions Devin (FR + JP) ou Bot persistant")
            } footer: {
                Text("Active le Bot Devin si tu veux un agent unique à mémoire permanente, sinon KARDS répartit automatiquement entre tes 4 sessions Fast FR & JP.")
            }

            Section {
                HStack {
                    Label(hasDevinKey ? "Clé Devin enregistrée" : "Aucune clé Devin", systemImage: hasDevinKey ? "checkmark.seal.fill" : "key.slash")
                        .foregroundStyle(hasDevinKey ? KardsTokens.gain : KardsTokens.warning)
                    Spacer()
                }
                SecureField(hasDevinKey ? "Remplacer la clé (apk_user_…)" : "Clé API Devin (apk_user_…)", text: $devinKeyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button {
                    Task {
                        await DevinCardExpertService.shared.saveDevinAPIKey(devinKeyInput)
                        devinKeyInput = ""
                        hasDevinKey = DevinCardExpertService.shared.hasSavedDevinKey
                        Haptics.success()
                        sessionReport = await DevinCardExpertService.shared.testSessions()
                    }
                } label: {
                    Label("Enregistrer et connecter", systemImage: "link.badge.plus")
                }
                .disabled(devinKeyInput.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityLabel("Enregistrer la clé Devin et tester la connexion")
                Button {
                    isTestingSessions = true
                    Task {
                        sessionReport = await DevinCardExpertService.shared.testSessions()
                        isTestingSessions = false
                    }
                } label: {
                    HStack {
                        Label("Tester les sessions FR / JP", systemImage: "stethoscope")
                        Spacer()
                        if isTestingSessions { ProgressView() }
                    }
                }
                .disabled(isTestingSessions)
                .accessibilityLabel("Tester les sessions Devin")
                ForEach(sessionReport, id: \.self) { line in
                    Text(line)
                        .font(.footnote.monospaced())
                        .foregroundStyle(line.hasPrefix("✓") ? KardsTokens.gain : KardsTokens.loss)
                }
            } header: {
                Text("Clé API Devin (scan IA)")
            } footer: {
                Text("La clé reste dans le Keychain de l'iPhone. Une session en veille se réveille au premier scan (jusqu'à 1 min).")
            }

            if !devinService.failedChannels.isEmpty {
                Section {
                    ForEach(DevinCardChannel.allCases.filter { devinService.failedChannels.contains($0) }, id: \.self) { channel in
                        Button {
                            recreatingChannel = channel
                            Task {
                                do {
                                    try await devinService.recreateSession(for: channel)
                                    statusBanner = "Nouvelle session \(channel.rawValue) créée et enregistrée."
                                    Haptics.success()
                                } catch {
                                    statusBanner = error.localizedDescription
                                }
                                recreatingChannel = nil
                            }
                        } label: {
                            HStack {
                                Label("Recréer la session \(channel.rawValue)", systemImage: "arrow.triangle.2.circlepath")
                                Spacer()
                                if recreatingChannel == channel { ProgressView() }
                            }
                        }
                        .disabled(recreatingChannel != nil)
                        .accessibilityLabel("Recréer la session Devin \(channel.rawValue)")
                    }
                } header: {
                    Text("Sessions à recréer")
                } footer: {
                    Text("Crée une nouvelle session Devin et met à jour son ID dans l'app.")
                }
            }

            Section {
                Picker("Délai d'attente Devin", selection: $devinTimeout) {
                    Text("60 s").tag(60.0)
                    Text("150 s").tag(150.0)
                    Text("300 s").tag(300.0)
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Délai d'attente de la réponse Devin")
                LabeledContent("Aujourd'hui", value: "\(DevinUsageCounter.todaySent) envoi(s) Devin · \(DevinUsageCounter.todayCacheHits) en cache (0 crédit)")
                    .font(.footnote)
                    .accessibilityLabel("Aujourd'hui : \(DevinUsageCounter.todaySent) envois Devin et \(DevinUsageCounter.todayCacheHits) résultats en cache sans crédit")
                Button {
                    Task {
                        do {
                            try await devinService.wakeSession(.fr)
                            statusBanner = "Session Cartes FR en cours de réveil."
                        } catch {
                            statusBanner = error.localizedDescription
                        }
                    }
                } label: {
                    Label("Réveiller la session Cartes FR", systemImage: "alarm")
                }
                .accessibilityLabel("Réveiller la session Devin Cartes FR avant de scanner")
            } header: {
                Text("Réponse Devin")
            } footer: {
                Text("Lire l'état des sessions est gratuit. Réveiller une session envoie un court message et consomme un peu de crédits.")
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

            if !devinService.recentResults.isEmpty {
                Section("Dernières réponses Devin (\(devinService.recentResults.count))") {
                    ForEach(devinService.recentResults) { record in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(record.result.cardName) · \(record.result.cardNumber)")
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            Text("\(record.channel) · \(record.result.estimatedMarketEUR.formatted(.currency(code: "EUR")))\(record.result.priceSource.map { " · \($0)" } ?? "")\(record.fromCache ? " · cache 0 crédit" : "") · \(record.date.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(KardsTokens.textSecondary)
                                .lineLimit(2)
                        }
                        .accessibilityElement(children: .combine)
                    }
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
        .kardsListStyle()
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
