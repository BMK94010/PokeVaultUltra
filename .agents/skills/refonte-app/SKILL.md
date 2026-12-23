---
name: refonte-app
description: Règles de référence pour la refonte de KARDS (PokeVaultUltra) — stack cible, architecture, interdits et définition de terminé.
---

# Refonte KARDS (`PokeVaultUltra`) — Règles du jeu

Ce skill définit le cadre technique non négociable pour toute refonte de l'application iOS **KARDS** (`BMK94010/PokeVaultUltra`), de son extension Safari (`KardsSafariExtension`) et de son pont local (`devin-bridge`).

---

## 1. Stack cible précise

### Application iOS (`PokeVaultUltra`)
- **Langage** : Swift `5.10` (`SWIFT_VERSION: "5.10"`).
- **Plateforme & cible** : iOS `17.0+` (optimisé pour iPhone 18 Pro, `TARGETED_DEVICE_FAMILY: "1,2"`, mode portrait principal).
- **UI** : SwiftUI natif (iOS 17+) + Design System interne `KardsTokens` / `KardsSurfaceTheme` (`obsidianPro`, `titaneBrut`). Aucune librairie UI tierce.
- **Gestion d'état** : Framework Apple `Observation` (`@Observable`, `@MainActor`, injection via `.environment(...)` depuis `AppContainer`). Ne pas introduire Combine / `ObservableObject` sur du nouveau code sauf bridge système nécessaire.
- **ORM / Persistance** : `SwiftData` natif (`ModelContainer` persisté dans Application Support, fallback mémoire en cas d'erreur de migration) + `UserDefaults` pour les préférences (`pv.*`, `kards.*`) + SQLite compressé offline (`kards_catalog.sqlite.zz` + `PriorityBlocksCatalog.json`).
- **Frameworks Apple natifs** : `AVFoundation`, `Vision`, `Speech`, `LocalAuthentication` (Face ID), `PDFKit`, `SafariServices`, `AppIntents`.
- **Génération projet & Build** : `XcodeGen` (`2.49+`, source de vérité = `project.yml`), `Xcode` (`>= 15.4`, compilé sur Xcode 26 / macOS CI & Codemagic), packaging IPA non signé (`CODE_SIGNING_ALLOWED=NO`, compatible SideStore / AltStore).
- **Dépendances tierces iOS** : **0** (zéro SPM/CocoaPods/Carthage ; uniquement les frameworks Apple natifs).

### Extension Web (`KardsSafariExtension` & `Tools/ChromeExtension`)
- **Extension Safari iOS** : `SafariWebExtensionHandler` (Swift 5.10, `com.apple.Safari.web-extension`) + scripts JS vanilla ES2022 (`manifest.json`, `background.js`, `content.js`, `kards_overlay.js`, `popup.html`).

### Pont backend (`devin-bridge`)
- **Runtime** : Python `3.10+` (venv `.venv`).
- **Framework API** : `FastAPI >= 0.115.0,<1.0.0`, `Uvicorn[standard] >= 0.30.0,<1.0.0`.
- **Validation & typage** : `Pydantic >= 2.9.0,<3.0.0`, `pydantic-settings >= 2.5.0,<3.0.0`.
- **HTTP / Temps réel / Cache** : `httpx[http2] >= 0.27.0,<1.0.0`, `websockets >= 13.0,<15.0`, `redis >= 5.1.0,<6.0.0` (optionnel, fallback mémoire obligatoire), `aioapns >= 3.3,<4.0`.
- **Tests** : `pytest >= 8.3.0,<9.0.0`, `pytest-asyncio >= 0.24.0,<1.0.0`.

---

## 2. Architecture attendue

### Arborescence des dossiers
```text
project.yml                                # Source de vérité XcodeGen (ne pas éditer .xcodeproj à la main)
codemagic.yaml                             # Pipeline IPA non signé (0€)
.github/workflows/                         # CI GitHub Actions (build-ios.yml, build-catalog.yml)
PokeVaultUltra/
  App/                                     # Point d'entrée, AppContainer, RootNavigationView, overlays globaux
  Core/
    DesignSystem/                          # KardsTokens, KardsSurfaceTheme, composants réutilisables
    Extensions/                            # Extensions Swift/SwiftUI génériques
    Security/                              # Face ID, PrivacyManager, floutage
    Utilities/                             # Helpers purs et calculateurs
  Features/                                # Modules métier isolés (Auth, Business, Catalog, Dashboard, More, QuickCommand, Scanner, Settings, Stocks, Tools, Vinted)
  Models/
    DTOs/                                  # Structs Codable/Sendable pour API et bridges
    Enums/                                 # Enums métier (WorkspaceScope, MainTab, etc.)
    SwiftData/                             # Les 10 @Model SwiftData
  Services/                                # Couche logique/IO (Auth, Backup, Business, Catalog, Ecosystem, Finance, Network, PDF, Scanner, System, Tools, Vinted)
  Extensions/                              # App Intents (Widgets/Share exclus du build principal dans project.yml)
  Resources/                               # Assets, Info.plist généré, catalogues offline, SharedWebScripts
  PreviewContent/                          # MockData pour SwiftUI Previews
PokeVaultUltraTests/                       # Tests unitaires XCTest
KardsSafariExtension/                      # Safari Web Extension iOS
Tools/                                     # Extension Chrome + scripts catalogue Python (stdlib uniquement)
devin-bridge/                              # Service FastAPI optionnel + tests pytest
```

### Conventions de nommage
- **Vues SwiftUI** : suffixe `View` (`DashboardView`, `StockGridView`), composants Design System préfixés `Kards` (`KardsTokens`, `KardsProminentStyle`, `KardsSurfaceTheme`).
- **Services & Stores** : suffixe `Service`, `Manager`, `Store`, `Repository`, `Calculator` ou `Parser`.
- **Modèles SwiftData** : noms au singulier (`StockItem`, `SaleRecord`, `Binder`…), un fichier par `@Model`.
- **Clés `UserDefaults`** : préfixe `pv.` (préférences historiques) ou `kards.` (UX/DA).
- **Fichiers & dossiers** : `PascalCase` pour Swift, `snake_case` pour Python et scripts web.

### Règles de typage strict
- **Swift** :
  - Tout état UI et manager observé est annoté `@Observable` et `@MainActor`.
  - Pas de `Any` / `[String: Any]` en dehors des frontières strictement nécessaires (`NSExtensionContext`, JSON dynamique non typé).
  - Pas de force-unwrap (`!`) ni `try!` sur des données utilisateur, réseau ou fichier ; gérer les erreurs explicitement via `Result` / `throws` / `AppError`.
  - DTOs réseau et payloads inter-processus en `struct` immuables conformes à `Codable` et `Sendable`.
  - Toujours respecter la séparation `WorkspaceScope` (`perso` / `pro` / `all`) dans les vues et calculs financiers.
- **Python (`devin-bridge`)** :
  - `from __future__ import annotations` en tête de fichier, annotations de types complètes sur les fonctions et schémas `Pydantic v2`.

---

## 3. Les interdits

### Base de données & persistance
- **Interdit de supprimer ou réinitialiser la base SwiftData** ou d'altérer de façon destructive les 10 modèles existants :
  `StockItem`, `Binder`, `SaleRecord`, `PurchaseRecord`, `Parcel`, `SupplyItem`, `ClientContact`, `WishlistItem`, `OpeningSession`, `PriceSnapshot`.
- Toute évolution de schéma SwiftData doit rester **rétrocompatible** (nouvelles propriétés optionnelles ou avec valeur par défaut, pas de renommage destructif sans migration vérifiée).
- **Interdit de supprimer ou renommer** les clés `UserDefaults` existantes (`pv.workspaceScope`, `pv.urssafRate`, `pv.colorScheme`, `kards.surfaceTheme`, `kards.leftHanded`, `kards.pinnedPortalTools`) sans migration silencieuse.

### Contrats d'API & d'intégration à ne pas casser
- **Deep links & fichiers** :
  - URL scheme `pokevault://` : `scanner`, `vinted`, `bridge`, `item/{uuid}` (et callback OAuth Google configuré dans `project.yml`).
  - Import de bordereaux PDF (`com.adobe.pdf`, `LSSupportsOpeningDocumentsInPlace: true`).
  - Quick Actions (`com.pokevault.shortcut.scanner`, `.photo`, `.brocante`, `.studio`).
- **App Group & Bridge Extension Safari/Chrome** :
  - Identifiant App Group : `group.com.pokevault.ultra`, dossier `KardsBridge/`.
  - Fichiers JSON : `kards_bridge_outgoing.json` et `kards_bridge_incoming.json`.
  - Actions `SafariWebExtensionHandler` : `fetchOutgoing`, `incomingEvent`.
- **Contrats HTTP / WS `devin-bridge`** :
  - `GET /health`, `GET /ping`, `POST /devices/register`, `WS /stream`, `GET /events`
  - `POST /search/turbo`, `POST /queue`, `POST /queue/requeue`
  - `POST /push/card`, `POST /webhooks/devin-result`
  - Format d'erreur standardisé : `{"error": {"code": "...", "message": "..."}}`.
- **Périmètre métier** :
  - Cartes **FR + JP uniquement** (ne pas réintroduire le coréen / KR).
  - Scanner IA : utiliser les sessions Devin dédiées, **ne pas réintroduire Gemini**.

### Dépendances, coûts & outillage
- **Zéro frais annexe** : pas de certificat Apple Developer payant, pas de serveur/VPS/hébergement payant, pas d'API payante, pas de CI payante.
- **Pas de dépendances obsolètes ou externes superflues** : aucune librairie tierce iOS ajoutée sans validation explicite ; en Python, rester dans les bornes de `devin-bridge/requirements.txt`.
- **Ne pas modifier `PokeVaultUltra.xcodeproj` à la main** : éditer `project.yml` et exécuter `xcodegen generate`.
- **Ne jamais commiter** de secrets, de clés API, ni d'artefacts de build (`build/`, `build-sim/`, `Payload/`, `*.ipa`).

---

## 4. Définition de « terminé » (DoD)

Une tâche ou un lot de refonte n'est considéré comme **terminé** que lorsque tous les critères suivants sont au vert :

1. **Génération projet propre** :
   ```bash
   xcodegen generate
   ```
2. **Build iOS Release sans erreur** (identique à Codemagic & GitHub Actions) :
   ```bash
   xcodebuild build \
     -project PokeVaultUltra.xcodeproj \
     -scheme PokeVaultUltra \
     -configuration Release \
     -sdk iphoneos \
     -derivedDataPath build \
     CODE_SIGNING_ALLOWED=NO \
     CODE_SIGNING_REQUIRED=NO \
     CODE_SIGN_IDENTITY=""
   ```
3. **Tests unitaires iOS passants** sur simulateur :
   ```bash
   SIM_ID=$(xcrun simctl list devices available iPhone | grep -m1 -oE '[0-9A-F-]{36}')
   xcodebuild test \
     -project PokeVaultUltra.xcodeproj \
     -scheme PokeVaultUltra \
     -destination "platform=iOS Simulator,id=$SIM_ID" \
     -derivedDataPath build-sim \
     CODE_SIGNING_ALLOWED=NO
   ```
4. **Tests backend `devin-bridge` passants** (si le pont ou un contrat API est touché) :
   ```bash
   cd devin-bridge && .venv/bin/python -m pytest -q tests/
   ```
5. **Qualité & hygiène Git** :
   - Zéro erreur de compilation, zéro régression sur les contrats listés en section 3.
   - Si un linter (`swiftlint` / `ruff`) est ajouté au repo, il doit passer à 0 erreur.
   - Diff propre et ciblé, aucun fichier temporaire ou secret dans le commit.
