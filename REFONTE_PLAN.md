# Plan de Refonte Intégrale v2 — KARDS (`PokeVaultUltra`)

> **Branche** : `refonte-v2`  
> **Règles impératives** : `.agents/skills/refonte-v2/SKILL.md`  
> **Contrainte absolue** : **0 €** de frais annexes (zéro certificat payant, zéro serveur/API payant, build IPA non signé SideStore/AltStore/Codemagic).

---

## Audit du dépôt actuel (Baseline)

| Indicateur | Valeur constatée | Cible v2 |
|---|---|---|
| Fichiers de code audités | 300 fichiers (53 619 lignes) | Architecture modulaire par domaine |
| Fichiers > 250 lignes | **84 fichiers** (max : 942 L `OBSBridgeServerAndVideoHUD.swift`) | **0 fichier > 250 lignes** |
| Occurrences `Any` / `[String: Any]` | **74** dans 27 fichiers | **0** (hors frontière `NSExtensionContext` typée) |
| `ObservableObject` legacy | **17** dans 16 fichiers | **0** (100 % `@Observable @MainActor`) |
| Code legacy Gemini | **33** occurrences dans 3 fichiers | **0** (sessions Devin dédiées uniquement) |
| Code legacy KR / Coréen | **92** occurrences dans 18 fichiers | **0** (FR + JP uniquement) |
| Couverture Skeletons UI | 2 fichiers UI (`AsyncCachedImage`, `KardsEmptyState`) | **100 %** des états de chargement |
| Tests existants | 5 fichiers XCTest (899 L) + 2 fichiers pytest (308 L) | Couverture complète des parcours critiques |

### Principaux points de dette identifiés
- **Monolithes & découpages artificiels (`+Part1/+Part2/+Part3`)** : `Services/Tools/` (4 fichiers entre 785 et 942 L), `Features/Tools/` (20 fichiers > 250 L), `Features/Scanner/` (12 fichiers > 250 L), `Features/Vinted/` (9 fichiers > 250 L), `Features/Stocks/` (5 fichiers > 250 L), `Core/DesignSystem/` (5 fichiers > 250 L).
- **Design System fragmenté** : composants d'état vide dupliqués (`EmptyStateView.swift` et `KardsData+KardsEmptyState.swift`), peu de skeletons, contrastes Light mode et accessibilité à harmoniser.
- **Tests iOS** : `VintedManagerTests.testReplyRenderSubstitutesAndCleans` nécessite `@MainActor` pour compiler sous Xcode 26 ; absence de tests d'intégration sur SwiftData, deep links, backup/restore et calculs financiers.

---

## Phase 0 : Tests E2E / intégration sur les parcours critiques actuels (filet de sécurité)

Objectif : verrouiller 100 % du comportement métier existant avant tout refactoring.

- [x] Corriger la compilation des tests existants sous Xcode 26 (`@MainActor` sur `VintedManagerTests.testReplyRenderSubstitutesAndCleans`) et valider une exécution 100 % verte de `PokeVaultUltraTests` et `devin-bridge` (`pytest`).
- [x] Ajouter une suite de tests d'intégration **SwiftData & Migrations** en mémoire couvrant les 10 `@Model` (`StockItem`, `Binder`, `SaleRecord`, `PurchaseRecord`, `Parcel`, `SupplyItem`, `ClientContact`, `WishlistItem`, `OpeningSession`, `PriceSnapshot`) et le filtrage `WorkspaceScope` (`perso` / `pro` / `all`).
- [x] Ajouter les tests d'intégration **Parcours critiques métier** :
  - [x] Scan → `ValidationQueueStore` → ajout en stock (`StockItem`).
  - [x] Création de vente (`SaleRecord`) → décrémentation stock → calcul marge nette & URSSAF (`MicroEnterpriseCalculator`).
  - [x] Cycle complet Backup JSON / Restore (`JSONBackupManager` / `KardsBackupService`) sans perte de données.
  - [x] Routage des deep links (`pokevault://scanner`, `vinted`, `bridge`, `item/{uuid}`) et import PDF (`com.adobe.pdf`).
- [x] Ajouter les tests de contrat **Bridge & API** :
  - [x] Contrat App Group `KardsBridge` (`kards_bridge_outgoing.json` / `kards_bridge_incoming.json`, actions `fetchOutgoing` / `incomingEvent`).
  - [x] Non-régression complète des 9 routes HTTP/WS de `devin-bridge` + format d'erreur standardisé.
- [x] Valider le build Release iOS (`xcodegen generate` + `xcodebuild build`) comme baseline verte sur `refonte-v2`.

---

## Phase 1 : Socle technique, configuration, design system et composants UI de base

Objectif : poser des fondations propres, modulaires, accessibles et 100 % conformes ≤ 250 lignes/fichier.

- [x] Mettre en place l'outillage de qualité gratuit (0 €) :
  - [x] Script local de garde-fou qualité (`scripts/quality_check.sh` : vérification fichiers ≤ 250 L sur fichiers modifiés, détection `Any`/`try!`, `xcodegen generate`, build, tests).
  - [x] Vérifier/nettoyer `project.yml` et `.gitignore` (exclure artefacts locaux `build/`, `build-sim/`, `Payload/`, `*.ipa`, `.xcodeproj` généré si pertinent).
- [x] Refondre `Core/DesignSystem/Foundations/` (chaque fichier ≤ 250 L) :
  - [x] Découper `KardsFoundations.swift` (378 L) et `KardsDesignSystem.swift` (307 L) en tokens atomiques : couleurs Dark/Light mode vérifiées WCAG AA, typographie Dynamic Type, espacements, rayons, élévations, animations `spring`.
  - [x] Auditer et polir `KardsSurfaceTheme` (`obsidianPro`, `titaneBrut`) en **Dark Mode** et **Light Mode**.
- [x] Refondre et unifier `Core/DesignSystem/Components/` (chaque fichier ≤ 250 L) :
  - [x] Découper `KardsData.swift` (371 L), `KardsControls.swift` (352 L), `KardsStructure.swift` (311 L) en composants unitaires réutilisables.
  - [x] Créer `KardsSkeleton` (bloc, carte, ligne, grille, respect de `accessibilityReduceMotion`).
  - [x] Unifier `EmptyStateView.swift` + `KardsData+KardsEmptyState.swift` en un seul `KardsEmptyState`.
  - [x] Standardiser `KardsErrorFallback` et `KardsToastOverlay` (succès, erreur, avertissement, action `Annuler`/`Réessayer`).
  - [x] Vérifier les retours haptiques (`Haptics.swift`) et l'accessibilité (labels VoiceOver, tailles tactiles ≥ 44 pt, support mode gaucher iPhone 18 Pro).

---

## Phase 2 : Couche données, API et authentification

Objectif : fiabiliser la persistance, le typage strict (0 `Any`), la validation des entrées et les services réseau.

- [x] **Validation des entrées & typage strict** :
  - [x] Introduire une couche `Core/Validation/` (validateurs typés pour prix, quantités, URLs, taux URSSAF, numéros de suivi, payloads JSON/PDF).
  - [ ] Éliminer les `Any` / `[String: Any]` restants dans les services Swift (`Services/Scanner/`, `Services/Tools/`, `Services/Business/`, `Services/PDF/`, `Services/Network/`) en les remplaçant par des DTOs `Codable` + `Sendable` (poursuivi par module en Phase 3 & Phase 4).
  - [ ] Migrer les `ObservableObject` restants dans `Services/` et `Core/` vers `@Observable @MainActor` (poursuivi par module en Phase 3).
- [x] **Persistance SwiftData & Backup** :
  - [x] Découper `StockItem.swift` (319 L → 142 L + `StockItem+Computed.swift` 161 L) en conservant le `@Model` intact et rétrocompatible.
  - [x] Découper `JSONBackupManager.swift` (412 L → 226 L + `JSONBackupDTOs.swift` 159 L) et `KardsBackupService.swift` (329 L → 224 L + `KardsBackupModels.swift` 109 L) avec validation stricte `KardsInputValidator.validateBackupJSON` avant écriture.
- [x] **Services Réseau, Catalogue & Pont `devin-bridge`** :
  - [x] Découper `DevinBridgeManager.swift` (300 L → 199 L + `DevinBridgeManager+REST.swift` + `DevinBridgeRequestSigner.swift`).
  - [x] Découper `KardsCatalogEngine.swift` (586 L → `KardsCatalogEngine.swift` 204 L + `KardsCatalogEngine+Queries.swift` 157 L + `KardsCatalogModels.swift` 212 L).
  - [x] Auditer `devin-bridge` : **0 `Any`** dans tout `devin-bridge/app/` (`cache_service.py`, `rate_limit.py`, `orchestrator.py`, `models.py`, `ws_manager.py`), 9/9 tests pytest verts.
- [ ] **Authentification & Sécurité** :
  - [ ] Auditer `AuthManager.swift`, `PrivacyManager.swift` et `PokePokaSyncService.swift` : gestion propre de Face ID, verrouillage background, floutage au secouement et restauration de session.

---

## Phase 3 : Refonte complète page par page et module par module (lots indépendants)

Chaque lot ci-dessous est livrable indépendamment et soumis à la boucle de qualité obligatoire (build + tests + vérification visuelle Dark/Light sur simulateur + 0 fichier > 250 L).

### Lot 3.1 — Shell applicatif, Navigation, QuickCommand & Portail Universel
- [x] Refondre `RootNavigationView.swift` (303 L → 145 L + `KardsMagneticDock.swift` 156 L), `UniversalPortalMenuView.swift` (389 L → 160 L + `KardsPortalCatalog.swift` 187 L).
- [x] Garantir une ergonomie mobile-first iPhone 18 Pro (zone pouce, mode gaucher, transitions fluides, SplitView iPad).

### Lot 3.2 — Auth, Réglages & Hub Plus
- [ ] Refondre `Features/Auth/`, `Features/Settings/` et `Features/More/` : écrans épurés, réglages Dark/Light/Thèmes, Face ID, URSSAF, Backup/Restore avec feedback toast et confirmation sécurisée.

### Lot 3.3 — QG Dashboard (`Features/Dashboard/`)
- [x] Refondre et découper `QGDashboardView.swift` (437 L → 163 L + `QGDashboardChartView.swift` 165 L + `QGDashboardWidgets.swift` 168 L) : KPIs portefeuille, courbe interactive, `KardsMetricSkeleton` / `KardsListRowSkeleton`, état vide guidé, switch `WorkspaceScope` instantané.

### Lot 3.4 — Stocks, Classeurs & Détail Item (`Features/Stocks/`)
- [x] Refondre et découper `ItemDetailView.swift` (482 L → 222 L + `ItemDetailPhotosSection.swift` 111 L + `ItemDetailAnalyticsAndExport.swift` 159 L) et `StocksContainerView.swift` (302 L → 209 L + `StocksContainerView+GridContent.swift` 95 L).
- [x] Ajouter `KardsGridSkeleton`, filtres rapides fluides et `KardsEmptyState` unifié.

### Lot 3.5 — Catalogue Offline FR+JP (`Features/Catalog/`)
- [x] Refondre et découper les 3 fichiers > 250 L (`KardsCatalogViews.swift` 296 L → 165 L, `KardsCatalogViews+KardsCatalogExplorerView.swift` 276 L → 209 L, `KardsCatalogViews+KardsCatalogCardDetailView.swift` 340 L → 191 L) en sous-vues ≤ 250 L (`KardsSealedDetailView.swift`, `KardsCatalogManualPriceView.swift`, `KardsCatalogSetView.swift`) avec `KardsListRowSkeleton` et `KardsEmptyState`.

### Lot 3.6 — Scanner, OCR, Étiquettes & MiniDeck (`Features/Scanner/` & `Services/Scanner/`)
- [ ] Refondre et découper les 12 fichiers UI > 250 L (`ScannerHubView*`, `LabelScannerTabView*`, `ScannerViewModel.swift`, `ValidationQueueStore.swift`, `BinderPageScannerView.swift`, `ScanConfirmationSheet.swift`).
- [ ] Découper les 7 services > 250 L (`ScannerIntelligenceEngine.swift`, `PriorityBlocksCatalog.swift`, `MetalVisionPipeline.swift`, `DevinCardExpertService.swift`, `VisionOCRService.swift`, `AIPreGradingEngine.swift`).
- [ ] Vérifier que l'IA scanner passe exclusivement par les sessions Devin dédiées (zéro Gemini).

### Lot 3.7 — Ventes, Micro-Entreprise URSSAF, Colis & PDF (`Features/Business/`, `Services/Business/`, `Services/PDF/`)
- [ ] Refondre `Features/Business/` (8 fichiers) et découper `LegalInvoiceAndLedgerService.swift` (307 L → ≤ 250 L) + générateurs PDF (`InsuranceReportGenerator`, bordereaux thermiques 100×150 mm).
- [ ] Garantir zéro régression sur les calculs URSSAF, marges nettes, factures et suivi de colis.

### Lot 3.8 — Suite Vinted, Bridge & Extensions Web (`Features/Vinted/`, `Services/Vinted/`, `KardsSafariExtension/`, `Tools/ChromeExtension/`)
- [ ] Refondre et découper les 9 vues Vinted > 250 L (`VintedHubView*`, `VintedBridgeView.swift`, `KardsSuiteViewsPart1/2/3`, `StudioPhotoView.swift`) et les 5 services > 250 L (`VintedOperations.swift`, `KardsSuiteModelsAndStore.swift`, `VintedEngines.swift`, `KardsSuiteEngines.swift`, `VintedTemplatesAndReplies.swift`).
- [ ] Auditer et valider les scripts web (`KardsSafariExtension/Resources/*`, `Tools/ChromeExtension/*`, `PokeVaultUltra/Resources/SharedWebScripts/*`) dans le navigateur (0 erreur console, contrat `KardsBridge` intact).

### Lot 3.9 — Studio Social 9:16, Éditeur Vidéo, OBS & Outils Pro (`Features/Tools/` & `Services/Tools/`)
- [ ] Découper les 4 plus gros services du dépôt (`OBSBridgeServerAndVideoHUD.swift` 942 L, `SocialAPIOAuthAndUploadService.swift` 864 L, `InteractiveGaugeVideoExporter.swift` 857 L, `SocialAutoEditAndCloudService.swift` 785 L, `UltraOptimizationServices.swift` 359 L) en modules ≤ 250 L.
- [ ] Refondre et découper les 20 vues > 250 L de `Features/Tools/` (`SocialStudioHubView*`, `InteractiveVideoEditorView*`, `LiveVideoRecorderAndOBSView*`, `SocialCreatorCopilotSuiteView*`, `KardsWave2*`, `ProIntelligenceSuiteView`, `ThermalLabelCropperView`, `LotBuyoutEstimatorView`, `LiveBuyerCartView`, `LiveCardPhotoStudioView`).

---

## Phase 4 : Suppression du code mort/legacy, optimisation des performances et audit final complet

Objectif : livrer une v2 irréprochable, légère, rapide et 100 % vérifiée.

- [ ] **Suppression du code mort & legacy** :
  - [ ] Supprimer définitivement tout résidu **KR / Coréen** (`Tools/kr_shop_prices.py`, `PokeVaultUltra/Services/Catalog/KardsKoreanPriceBook.swift`, `PokeVaultUltra/Features/Stocks/KRSourcingHubView.swift` et toutes les références dans le catalogue/matcher).
  - [ ] Supprimer définitivement tout résidu **Gemini** (`AIScannerVisionService.swift`, `SuperVisionAIService.swift`, `ScannerHubView+Part2.swift`).
  - [ ] Supprimer les doublons (`EmptyStateView.swift` obsolète, vues/extensions non référencées, fichiers `+Part*` résiduels) et supprimer les `ObservableObject` restants.
- [ ] **Optimisation des performances** :
  - [ ] Profiler le démarrage à froid, le scroll des grilles de stock (lazy loading + cache image `AsyncCachedImage`), la recherche SQLite offline et la mémoire caméra/vidéo.
  - [ ] Vérifier l'absence de fuites mémoire (cycles de rétention closures/tasks) et de blocages sur le `MainActor`.
- [ ] **Audit final complet (Definition of Done)** :
  - [ ] Vérifier : **0 fichier > 250 lignes**, **0 `Any` non justifié**, **0 `try!`**, **0 frais payant**.
  - [ ] Exécuter `xcodegen generate`, build Release iOS (`CODE_SIGNING_ALLOWED=NO`), packaging `.ipa` non signé, 100 % des tests `PokeVaultUltraTests` et `devin-bridge` `pytest`.
  - [ ] Parcours de vérification visuelle complet sur iOS Simulator (Dark + Light mode, iPhone 18 Pro) et navigateur sur les extensions web / `docs/` (**0 erreur console**, **0 crash**).
  - [ ] Mettre à jour `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` dans `project.yml` et préparer le résumé de livraison pour merge vers `main`.
