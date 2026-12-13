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
    @State private var sqliteCounts: [CatalogLanguage: Int] = [:]
    @State private var syncingLanguage: CatalogLanguage? = nil
    @State private var syncProgress: Double = 0
    @State private var syncDetailText: String = ""
    @State private var autoTargetPrice: Bool = QoLPreferences.autoTargetPriceEnabled
    @State private var autoCrop63x88: Bool = QoLPreferences.autoCrop63x88Enabled
    @State private var watermarkEnabled: Bool = QoLPreferences.watermarkEnabled
    @State private var watermarkHandle: String = QoLPreferences.watermarkHandle
    @State private var lastStorageLoc: String = QoLPreferences.lastStorageLocation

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

            Section("Confort & QoL (Scanner, Vinted & Studio Photo)") {
                Toggle("Auto-prix cible au scan (+5 % arrondi .90 €)", isOn: $autoTargetPrice)
                    .onChange(of: autoTargetPrice) { _, v in QoLPreferences.autoTargetPriceEnabled = v }
                Toggle("Recadrage auto 63×88 dans Studio Photo", isOn: $autoCrop63x88)
                    .onChange(of: autoCrop63x88) { _, v in QoLPreferences.autoCrop63x88Enabled = v }
                Toggle("Watermark discret sur photos Vinted", isOn: $watermarkEnabled)
                    .onChange(of: watermarkEnabled) { _, v in QoLPreferences.watermarkEnabled = v }
                if watermarkEnabled {
                    TextField("@TonPseudoVinted", text: $watermarkHandle)
                        .onChange(of: watermarkHandle) { _, v in QoLPreferences.watermarkHandle = v }
                }
                HStack {
                    Text("Emplacement par défaut")
                    Spacer()
                    TextField("Classeur B1", text: $lastStorageLoc)
                        .multilineTextAlignment(.trailing)
                        .onChange(of: lastStorageLoc) { _, v in QoLPreferences.lastStorageLocation = v }
                }
                if QoLPreferences.needsWeeklyBackupReminder {
                    Label("Rappel : aucune sauvegarde depuis > 7 jours.", systemImage: "exclamationmark.shield.fill")
                        .font(PVTypography.caption)
                        .foregroundStyle(PVTheme.warning)
                }
            }

            Section("Catalogue Local SQLite Multi-Langues (TCGdex 0 €)") {
                ForEach(CatalogLanguage.allCases) { lang in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lang.displayName).font(PVTypography.body)
                            Text("\(sqliteCounts[lang] ?? 0) cartes en cache SQLite")
                                .font(PVTypography.caption)
                                .foregroundStyle(PVTheme.textSecondary)
                        }
                        Spacer()
                        if syncingLanguage == lang {
                            ProgressView()
                        } else {
                            Button(sqliteCounts[lang, default: 0] > 0 ? "Mettre à jour" : "Télécharger") {
                                startCatalogSync(lang)
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .disabled(syncingLanguage != nil)
                        }
                    }
                }
                if syncingLanguage != nil {
                    VStack(alignment: .leading, spacing: 4) {
                        ProgressView(value: syncProgress)
                        Text(syncDetailText)
                            .font(PVTypography.caption)
                            .foregroundStyle(PVTheme.textSecondary)
                    }
                }
            }

            Section("Synchronisation & Sauvegardes (0 €)") {
                Button("Synchroniser depuis PokéPoka") { showPokepokaSheet = true }

                Button("Exporter sauvegarde complète JSON") {
                    do {
                        let data = try JSONBackupManager.exportBackupData(context: modelContext)
                        let url = FileManager.default.temporaryDirectory.appendingPathComponent("PokeVault_Backup.json")
                        try data.write(to: url, options: .atomic)
                        QoLPreferences.markBackupCompleted()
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
        .task {
            cacheSizeMB = await ImageCacheManager.shared.cacheSizeMB()
            sqliteCounts = await SQLiteCatalogService.shared.countsByLanguage()
        }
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

    private func startCatalogSync(_ lang: CatalogLanguage) {
        syncingLanguage = lang
        syncProgress = 0
        syncDetailText = "Connexion à TCGdex (\(lang.shortBadge))…"
        Task {
            do {
                let total = try await SQLiteCatalogService.shared.syncLanguage(lang) { pct, label in
                    Task { @MainActor in
                        self.syncProgress = pct
                        self.syncDetailText = label
                    }
                }
                sqliteCounts = await SQLiteCatalogService.shared.countsByLanguage()
                statusBanner = "Catalogue \(lang.shortBadge) synchronisé : \(total) cartes indexées en SQLite."
                Haptics.notification(.success)
            } catch {
                statusBanner = "Erreur sync \(lang.shortBadge) : \(error.localizedDescription)"
            }
            syncingLanguage = nil
        }
    }
}
