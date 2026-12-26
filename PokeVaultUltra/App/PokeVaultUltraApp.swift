import SwiftUI
import SwiftData

@main
struct PokeVaultUltraApp: App {
    @State private var container = AppContainer()
    @Environment(\.scenePhase) private var scenePhase

    private let modelContainer: ModelContainer
    /// Set when the on-disk store cannot be opened: the app shows an error instead of an empty collection.
    private let databaseError: String?

    init() {
        KardsAppearance.install()
        if KardsPrintQueue.shared.printWhenNearby { KardsBluetoothPrinter.shared.activateIfPaired() }
        // Devin is the only AI: drop the legacy Gemini/OpenAI key if it is still in the Keychain.
        Task { await KeychainManager.shared.delete(for: .aiVisionAPIKey) }
        if let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
        }
        let schema = Schema([
            StockItem.self,
            Binder.self,
            SaleRecord.self,
            PurchaseRecord.self,
            Parcel.self,
            SupplyItem.self,
            ClientContact.self,
            WishlistItem.self,
            OpeningSession.self,
            PriceSnapshot.self
        ])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            self.modelContainer = try ModelContainer(for: schema, configurations: [config])
            self.databaseError = nil
        } catch {
            // Never touch the real store: keep it on disk and show the error instead of an empty collection.
            self.databaseError = String(describing: error)
            let fallbackConfig = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
            do {
                self.modelContainer = try ModelContainer(for: schema, configurations: [fallbackConfig])
            } catch {
                preconditionFailure("Impossible d'initialiser SwiftData : \(error)")
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let databaseError {
                    KardsDatabaseErrorView(detail: databaseError)
                } else if container.authManager.mode == .unauthenticated {
                    AuthGateView()
                } else if container.authManager.isFaceIDEnabled && !container.authManager.isUnlocked {
                    faceIDLockScreen
                } else {
                    RootNavigationView()
                }
            }
            .environment(container)
            .environment(container.privacyManager)
            .environment(\.kards, container.surfaceTheme.palette)
            .tint(container.surfaceTheme.palette.accent(container.activeWorkspace))
            .preferredColorScheme(resolvedColorScheme)
            .onOpenURL { url in
                container.handleDeepLink(url)
            }
            .onShake {
                if container.privacyManager.shakeToToggleEnabled {
                    container.privacyManager.toggleBlur()
                }
            }
            .task {
                await container.authManager.restoreSession()
                await container.currencyService.refreshIfNeeded()
                if container.authManager.isFaceIDEnabled && !container.authManager.isUnlocked {
                    _ = await container.authManager.authenticateBiometrics()
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase == .background {
                    container.authManager.lockIfNeeded()
                    GmailSalesSyncService.shared.scheduleBackgroundRefresh()
                }
            }
        }
        .modelContainer(modelContainer)
        .backgroundTask(.appRefresh(GmailSalesSyncService.backgroundTaskID)) { [modelContainer] in
            await Self.refreshGmailSales(modelContainer)
        }
    }

    @MainActor
    private static func refreshGmailSales(_ modelContainer: ModelContainer) async {
        let sync = GmailSalesSyncService.shared
        sync.scheduleBackgroundRefresh()
        await sync.runCycle(context: ModelContext(modelContainer))
    }

    private var resolvedColorScheme: ColorScheme? {
        switch container.preferredColorSchemeRaw {
        case "dark": return .dark
        case "light": return .light
        default: return nil
        }
    }

    private var faceIDLockScreen: some View {
        ZStack {
            KardsTokens.canvas.ignoresSafeArea()
            VStack(spacing: 20) {
                Image(systemName: "faceid")
                    .kardsFont(56)
                    .foregroundStyle(KardsTokens.accent())
                Text("Coffre verrouillé")
                    .font(.title2.bold())
                    .foregroundStyle(KardsTokens.text)
                Button("Déverrouiller avec Face ID") {
                    Task { _ = await container.authManager.authenticateBiometrics() }
                }
                .buttonStyle(KardsProminentStyle())
                .tint(KardsTokens.accent())
            }
        }
    }
}

private struct KardsDatabaseErrorView: View {
    let detail: String
    @State private var copied = false

    var body: some View {
        ZStack {
            KardsTokens.canvas.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    Image(systemName: "externaldrive.badge.exclamationmark")
                        .font(.largeTitle)
                        .foregroundStyle(KardsTokens.loss)
                        .accessibilityHidden(true)
                    Text("Ta collection n'a pas pu s'ouvrir")
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                        .foregroundStyle(KardsTokens.text)
                    Text("Rien n'a été supprimé : la base reste sur l'iPhone. Ferme KARDS et relance-la. Si l'erreur revient, installe la version précédente ou restaure une sauvegarde .kards, puis envoie le détail ci-dessous.")
                        .font(.body)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(KardsTokens.textSecondary)
                    Text(detail)
                        .font(.caption.monospaced())
                        .foregroundStyle(KardsTokens.textSecondary)
                        .textSelection(.enabled)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Button(copied ? "Détail copié" : "Copier le détail de l'erreur") {
                        UIPasteboard.general.string = detail
                        copied = true
                    }
                    .buttonStyle(KardsProminentStyle())
                    .frame(minHeight: 44)
                    .accessibilityLabel("Copier le détail de l'erreur de base de données")
                }
                .padding(24)
            }
        }
    }
}

