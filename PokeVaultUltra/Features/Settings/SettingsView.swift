import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(AppContainer.self) private var container
    @Environment(PrivacyManager.self) private var privacyManager

    /// Section to scroll to when the screen is opened from the search.
    var focus: KardsSettingsSection? = nil

    @State private var cacheSizeMB: Double = 0
    @State private var photosSizeMB: Double = 0
    @AppStorage("qol.haptics.v1") private var hapticsEnabled = true
    @State private var riseAlertsEnabled = KardsRiseAlerts.isEnabled
    @State private var riseThreshold = KardsRiseAlerts.thresholdPercent
    @State private var catalogManifest: KardsCatalogManifest?
    @State private var catalogUpdating = false
    @State private var showPokepokaSheet = false
    @State private var backupShareURL: URL?
    @State private var showBackupImporter = false
    @State private var showReplaceWarning = false
    @State private var showDemoWarning = false
    @State private var showReplaceFinalWarning = false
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

        ScrollViewReader { proxy in
        Form {
            Group {
            Section(header: Text("Devin").id(KardsSettingsSection.devin)) {
                NavigationLink {
                    DevinConnectionView()
                } label: {
                    Label("Connexion à Devin", systemImage: "bolt.horizontal.circle.fill")
                }
            }

            Section(header: Text("Sécurité").id(KardsSettingsSection.security)) {
                Toggle("Verrouillage Face ID / Touch ID", isOn: $bindableAuth.isFaceIDEnabled)
                Toggle("Flouter les prix", isOn: $bindablePrivacy.isBlurred)
                Toggle("Secouer l'iPhone pour flouter", isOn: $bindablePrivacy.shakeToToggleEnabled)
            }

            Section(header: Text("Apparence").id(KardsSettingsSection.appearance)) {
                KardsSurfacePicker()
                    .listRowInsets(EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12))
                Toggle("Mode gaucher (barre du bas en miroir)", isOn: $bindableContainer.leftHandedMode)
                Toggle("Proposer l'étape suivante", isOn: $bindableContainer.nextStepEnabled)
            }

            Section {
                Toggle("Alerte quand une carte monte", isOn: $riseAlertsEnabled)
                    .onChange(of: riseAlertsEnabled) { _, enabled in
                        KardsRiseAlerts.isEnabled = enabled
                        guard enabled else { return }
                        Task {
                            if await KardsRiseAlerts.requestAuthorization() == false {
                                riseAlertsEnabled = false
                                KardsRiseAlerts.isEnabled = false
                                statusBanner = "Autorise les notifications de KARDS dans Réglages pour recevoir les alertes."
                            }
                        }
                    }
                if riseAlertsEnabled {
                    Stepper("À partir de +\(Int(riseThreshold)) %", value: $riseThreshold, in: 5...100, step: 5)
                        .onChange(of: riseThreshold) { _, value in KardsRiseAlerts.thresholdPercent = value }
                }
            } header: {
                Text("Alertes de hausse")
            } footer: {
                Text("La comparaison se fait à chaque mise à jour des cotes, donc quand tu ouvres l'app. Pas d'alerte si l'app reste fermée.")
            }

            Section(header: Text("Fiscalité").id(KardsSettingsSection.fiscal)) {
                HStack {
                    Text("Taux URSSAF (%)")
                    Spacer()
                    TextField("12.3", value: $bindableContainer.urssafRatePercent, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 70)
                }
            }

            Section(header: Text("Confort").id(KardsSettingsSection.comfort)) {
                Toggle("Prix cible automatique au scan (+5 %, arrondi à ,90 €)", isOn: $autoTargetPrice)
                    .onChange(of: autoTargetPrice) { _, v in QoLPreferences.autoTargetPriceEnabled = v }
                Toggle("Recadrage automatique 63×88 des photos", isOn: $autoCrop63x88)
                    .onChange(of: autoCrop63x88) { _, v in QoLPreferences.autoCrop63x88Enabled = v }
                Toggle("Filigrane discret sur les photos Vinted", isOn: $watermarkEnabled)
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
                    Label("Aucune sauvegarde depuis plus de 7 jours.", systemImage: "exclamationmark.shield.fill")
                        .font(KardsFont.caption)
                        .foregroundStyle(KardsTokens.warning)
                }
            }

            Section(header: Text("Base cartes, scellés et cotes").id(KardsSettingsSection.catalog)) {
                if let manifest = catalogManifest {
                    LabeledContent("Cartes FR", value: manifest.cardsFR.formatted())
                    LabeledContent("Dernière base", value: String(manifest.generatedAt.prefix(10)))
                } else {
                    Text("Base non installée.").foregroundStyle(KardsTokens.textSecondary)
                }
                Button(catalogUpdating ? "Mise à jour…" : "Mettre à jour maintenant") {
                    Task {
                        catalogUpdating = true
                        let outcome = await KardsCatalogEngine.shared.updateIfNeeded()
                        catalogManifest = await KardsCatalogEngine.shared.installedManifest
                        catalogUpdating = false
                        switch outcome {
                        case .upToDate: statusBanner = "Base déjà à jour."
                        case .updated: statusBanner = "Base mise à jour."
                        case .failed(let reason): statusBanner = "Mise à jour impossible : \(reason)"
                        }
                    }
                }
                .disabled(catalogUpdating)
            }
            .task { catalogManifest = await KardsCatalogEngine.shared.installedManifest }

            Section(header: Text("Sauvegardes").id(KardsSettingsSection.backups)) {
                Button("Synchroniser depuis PokéPoka") { showPokepokaSheet = true }

                Button("Exporter une sauvegarde complète") {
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

                LabeledContent("Dernière sauvegarde auto",
                               value: KardsAutoBackup.lastBackupDate?.formatted(date: .abbreviated, time: .shortened) ?? "Jamais")

                Button("Restaurer une sauvegarde (fusion)") {
                    importMode = .merge
                    showBackupImporter = true
                }
                .accessibilityLabel("Restaurer une sauvegarde en fusion")
                .accessibilityHint("Ajoute le contenu du fichier sans rien supprimer")

                DisclosureGroup("Options avancées") {
                    Button("Remplacer toute la collection…", role: .destructive) { showReplaceWarning = true }
                        .accessibilityLabel("Remplacer toute la collection par une sauvegarde")
                        .frame(minHeight: 44)
                }
            }

            Section(header: Text("Agenda iPhone").id(KardsSettingsSection.calendar)) {
                NavigationLink {
                    KardsCalendarView()
                } label: {
                    Label("URSSAF, colis et relances Vinted", systemImage: "calendar.badge.plus")
                        .frame(minHeight: 44)
                }
            }

            Section(header: Text("Retours").id(KardsSettingsSection.feedback)) {
                Toggle("Vibrations", isOn: $hapticsEnabled)
                    .frame(minHeight: 44)
            }

            Section(header: Text("Stockage").id(KardsSettingsSection.storage)) {
                LabeledContent("Mes photos (gardées)", value: String(format: "%.1f Mo", photosSizeMB))
                LabeledContent("Cache d'images", value: String(format: "%.1f Mo", cacheSizeMB))
                Button("Vider le cache images", role: .destructive) {
                    Task {
                        await ImageCacheManager.shared.clearCache()
                        cacheSizeMB = await ImageCacheManager.shared.cacheSizeMB()
                        Haptics.notification(.success)
                    }
                }
                Button("Ajouter des données de démonstration…") { showDemoWarning = true }
            }

            if let statusBanner {
                Section {
                    Text(statusBanner)
                        .font(KardsFont.caption)
                        .foregroundStyle(KardsTokens.gain)
                }
            }
        }
            .listRowBackground(KardsListRowBackground())
        }
        .kardsListStyle()
        .task(id: focus) {
            guard let focus else { return }
            try? await Task.sleep(for: .milliseconds(350))
            proxy.scrollTo(focus, anchor: .top)
        }
        }
        .navigationTitle("Réglages")
        .confirmationDialog("Ajouter des données de démonstration ?", isPresented: $showDemoWarning, titleVisibility: .visible) {
            Button("Ajouter les exemples") {
                MockData.seedDemoData(into: modelContext)
                statusBanner = "Données de démonstration ajoutées."
                Haptics.notification(.success)
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("De fausses cartes, ventes et colis seront mélangés à ta vraie collection. Rien n'est supprimé.")
        }
        .task {
            cacheSizeMB = await ImageCacheManager.shared.cacheSizeMB()
            photosSizeMB = await ImageCacheManager.shared.localPhotosSizeMB()
            sqliteCounts = await SQLiteCatalogService.shared.countsByLanguage()
        }
        .sheet(isPresented: $showPokepokaSheet) { PokePokaSyncSheet() }
        .sheet(item: Binding(
            get: { backupShareURL.map { ShareableURL(url: $0) } },
            set: { if $0 == nil { backupShareURL = nil } }
        )) { ShareSheet(activityItems: [$0.url]) }
        .confirmationDialog("Remplacer toute ta collection ?", isPresented: $showReplaceWarning, titleVisibility: .visible) {
            Button("Continuer", role: .destructive) { showReplaceFinalWarning = true }
                .accessibilityLabel("Continuer vers la dernière confirmation")
            Button("Annuler", role: .cancel) {}
                .accessibilityLabel("Annuler le remplacement")
        } message: {
            Text("Tout ce qui est dans KARDS sera remplacé par le contenu du fichier.")
        }
        .alert("Dernière confirmation", isPresented: $showReplaceFinalWarning) {
            Button("Annuler", role: .cancel) {}
                .accessibilityLabel("Annuler le remplacement")
            Button("Remplacer", role: .destructive) {
                importMode = .replace
                showBackupImporter = true
            }
            .accessibilityLabel("Remplacer toute la collection")
        } message: {
            Text("Une sauvegarde de sécurité de ta collection actuelle sera créée juste avant dans Fichiers > KARDS > KardsBackups.")
        }
        .fileImporter(isPresented: $showBackupImporter, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    let outcome = try JSONBackupManager.importBackupData(data, mode: importMode, context: modelContext)
                    if let safety = outcome.safetyBackupURL {
                        statusBanner = "\(outcome.importedCount) éléments restaurés. Sauvegarde de sécurité : \(safety.lastPathComponent)."
                    } else {
                        statusBanner = "\(outcome.importedCount) éléments ajoutés, rien n'a été supprimé."
                    }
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
