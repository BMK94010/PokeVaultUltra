import SwiftUI
import SwiftData

@main
struct PokeVaultUltraApp: App {
    @State private var container = AppContainer()
    @Environment(\.scenePhase) private var scenePhase

    private let modelContainer: ModelContainer

    init() {
        KardsAppearance.install()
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
        } catch {
            // Fallback to in-memory store rather than crashing if migration fails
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
                if container.authManager.mode == .unauthenticated {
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
                }
            }
        }
        .modelContainer(modelContainer)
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
