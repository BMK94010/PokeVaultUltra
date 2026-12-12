import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Environment(PrivacyManager.self) private var privacyManager

    @State private var cacheSizeMB: Double = 0
    @State private var showPokepokaSheet = false
    @State private var backupShareURL: URL?
    @State private var showBackupImporter = false
    @State private var importMode: BackupImportMode = .merge
    @State private var statusBanner: String?

    var body: some View {
        @Bindable var bindableContainer = container
        @Bindable var bindablePrivacy = privacyManager
        @Bindable var bindableAuth = container.authManager

        Form {
            Section("Sécurité & Discrétion") {
                Toggle("Verrouillage Face ID / Touch ID", isOn: $bindableAuth.isFaceIDEnabled)
                Toggle("Mode Discrétion (flouter les prix)", isOn: $bindablePrivacy.isBlurred)
                Toggle("Secouer l'iPhone pour flouter", isOn: $bindablePrivacy.shakeToToggleEnabled)
            }

            Section("Apparence") {
                Picker("Thème", selection: $bindableContainer.preferredColorSchemeRaw) {
                    Text("Sombre (Défaut)").tag("dark")
                    Text("Clair").tag("light")
                    Text("Système").tag("system")
                }
            }

            Section("Fiscalité Micro-Entreprise") {
                HStack {
                    Text("Taux URSSAF (%)")
                    Spacer()
                    TextField("12.3", value: $bindableContainer.urssafRatePercent, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 70)
                }
            }

            Section("Synchronisation & Sauvegardes (0 €)") {
                Button("Synchroniser depuis PokéPoka") { showPokepokaSheet = true }

                Button("Exporter sauvegarde complète JSON") {
                    do {
                        let data = try JSONBackupManager.exportBackupData(context: modelContext)
                        let url = FileManager.default.temporaryDirectory.appendingPathComponent("PokeVault_Backup.json")
                        try data.write(to: url, options: .atomic)
                        backupShareURL = url
                        Haptics.notification(.success)
                    } catch {
                        statusBanner = error.localizedDescription
                    }
                }

                Picker("Mode d'import JSON", selection: $importMode) {
                    ForEach(BackupImportMode.allCases) { m in Text(m.rawValue).tag(m) }
                }
                .pickerStyle(.segmented)

                Button("Importer une sauvegarde JSON") { showBackupImporter = true }
            }

            Section("Stockage & Cache") {
                LabeledContent("Cache images disque", value: String(format: "%.1f Mo", cacheSizeMB))
                Button("Vider le cache images", role: .destructive) {
                    Task {
                        await ImageCacheManager.shared.clearCache()
                        cacheSizeMB = await ImageCacheManager.shared.cacheSizeMB()
                        Haptics.notification(.success)
                    }
                }
                Button("Charger jeu de données démo FR") {
                    MockData.seedDemoData(into: modelContext)
                    statusBanner = "Données démo FR ajoutées."
                    Haptics.notification(.success)
                }
            }

            if let statusBanner {
                Section {
                    Text(statusBanner)
                        .font(PVTypography.caption)
                        .foregroundStyle(PVTheme.positive)
                }
            }
        }
        .navigationTitle("Réglages")
        .task { cacheSizeMB = await ImageCacheManager.shared.cacheSizeMB() }
        .sheet(isPresented: $showPokepokaSheet) { PokePokaSyncSheet() }
        .sheet(item: Binding(
            get: { backupShareURL.map { ShareableURL(url: $0) } },
            set: { if $0 == nil { backupShareURL = nil } }
        )) { ShareSheet(activityItems: [$0.url]) }
        .fileImporter(isPresented: $showBackupImporter, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    let count = try JSONBackupManager.importBackupData(data, mode: importMode, context: modelContext)
                    statusBanner = "\(count) éléments restaurés (\(importMode.rawValue))."
                    Haptics.notification(.success)
                } catch {
                    statusBanner = error.localizedDescription
                }
            }
        }
    }
}
