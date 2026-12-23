---
name: refonte-app
description: Règles obligatoires pour toute refonte de KARDS (PokeVaultUltra) — stack exacte, architecture, interdits et définition de « terminé ». À lire avant toute modification de code iOS, devin-bridge, extensions ou site docs/.
---

# Refonte KARDS (PokeVaultUltra) — Règles du jeu

Lire intégralement avant d'écrire du code. En cas de conflit, ce fichier prime sur toute autre consigne technique (hors instruction explicite du propriétaire du dépôt).

## 1. Stack cible exacte

### Application iOS (`PokeVaultUltra/`)
| Élément | Version / valeur | Source |
|---|---|---|
| Générateur de projet | XcodeGen (`project.yml`, `xcodeVersion: "15.4"`) | `project.yml` |
| Cible minimale | iOS `17.0` | `project.yml` |
| Langage | Swift `5.10` (`SWIFT_VERSION`) | `project.yml` |
| UI | SwiftUI (`NavigationStack`, jamais `NavigationView`) | — |
| Persistance / ORM | SwiftData (`@Model`, `ModelContainer`) ; migrations via `VersionedSchema` + `SchemaMigrationPlan` | — |
| Gestion d'état | Observation (`@Observable`) + `@MainActor` pour l'UI, `actor` pour les services concurrents | — |
| Frameworks Apple | AVFoundation, Vision, CoreImage, PhotosUI, WebKit, CoreHaptics, ActivityKit, AppIntents | — |
| Design system | `Core/DesignSystem/` : `KardsTokens`, `KardsMetrics`, `KardsMotion`, `KardsPalette`, `.kardsCard(...)` | code |
| Dépendances tierces | Aucune (SPM vide). Toute nouvelle dépendance doit être justifiée, maintenue et sans CVE connue. | — |
| Bundle / scheme | `com.pokevault.ultra` / `PokeVaultUltra` / URL scheme `pokevault://` | `project.yml` |
| Versions courantes | `MARKETING_VERSION` 20.0.0, `CURRENT_PROJECT_VERSION` 66 (à incrémenter à chaque release) | `project.yml` |
| Build CI | Codemagic `mac_mini_m2` (`codemagic.yaml`, IPA non signée) + `.github/workflows/build-ios.yml` | — |

### Backend `devin-bridge/`
| Élément | Version |
|---|---|
| Runtime | Python `3.12` (`Dockerfile: python:3.12-slim`) |
| Framework | `fastapi>=0.115.0,<1.0.0`, `uvicorn[standard]>=0.30.0,<1.0.0` |
| Validation | `pydantic>=2.9.0,<3.0.0`, `pydantic-settings>=2.5.0,<3.0.0` |
| HTTP / temps réel | `httpx[http2]>=0.27.0,<1.0.0`, `websockets>=13.0,<15.0` |
| Cache / push | `redis>=5.1.0,<6.0.0`, `aioapns>=3.3,<4.0` |
| Tests | `pytest>=8.3.0,<9.0.0`, `pytest-asyncio>=0.24.0,<1.0.0` |

### Web
- Extensions : `KardsSafariExtension/` (Safari Web Extension) et `Tools/ChromeExtension/` (Manifest V3), JavaScript ES2022 sans dépendance.
- Site : `docs/` (GitHub Pages), HTML5 / CSS3 / JS ES2022 sans framework ni bundler.

## 2. Architecture attendue

```text
PokeVaultUltra/
├── App/            # point d'entrée, AppContainer, navigation racine, dock
├── Core/           # DesignSystem, Storage, Diagnostics, Extensions, Security, Utilities
├── Models/         # SwiftData (@Model), Enums, DTOs
├── Features/       # 1 dossier par pôle : Scanner, Stocks, Vinted, Tools (Studio), Business, Settings…
├── Services/       # logique métier sans UI (Scanner, Catalog, Network, Vinted, Finance, Backup…)
├── Extensions/     # Widgets, AppIntents
└── Resources/      # assets, SharedWebScripts/kards_overlay.js (source canonique JS)
```

### Conventions de nommage
- Types : `UpperCamelCase` ; préfixe `Kards` pour le design system et les services transverses (`KardsTokens`, `KardsPhotoStore`).
- Vues : suffixe `View` ; feuilles modales `Sheet` ; extensions de vue découpées par sens (`ScannerHubView+HUD.swift`), jamais de nouveau `+PartN`.
- Services : suffixe `Service`, `Store`, `Engine` ou `Repository`.
- Clés `UserDefaults` : `pv.<domaine>.<clé>.v<N>` (ex. `pv.devin.unifiedBotID.v1`).
- Python : `snake_case`, modules sous `devin-bridge/app/<domaine>/`.
- Fichiers : ≤ 350 lignes pour tout nouveau fichier ; découper un fichier existant dès qu'il est modifié en profondeur.

### Typage strict
- Swift : pas de `try!`, pas de force-unwrap `!` hors `IBOutlet`/tests ; pas de `Any` dans les contrats ; enums `String`/`Codable`/`Sendable` pour les valeurs persistées ; `try?` interdit sur sauvegarde, photo, vente, export et réseau critique (utiliser `do/catch` + log).
- Couleurs uniquement via `KardsTokens` / `KardsPalette` ; polices via styles sémantiques (Dynamic Type), pas de `.font(.system(size:))` dans le nouveau code.
- Python : annotations de type sur toutes les fonctions publiques, modèles Pydantic v2 pour toute entrée/sortie HTTP.
- JS : `"use strict"` implicite (modules) et aucune variable globale hors `window.__kardsVinted` / `window.__kards*`.

### Périmètre produit
- Langues actives : **FR et JP uniquement**. Le coréen (KR) ne doit apparaître dans aucune UI, route, template ou nouveau flux. Seule une valeur legacy de décodage est tolérée dans `CardLanguage.swift` / `StockBucket.swift` pour ne pas casser les données existantes.
- Marketplaces : **Vinted et Cardmarket uniquement**.
- Photos de produits scellés : rendu simple et plat, aucun mockup 3D.
- Coût d'exploitation : 0 € par défaut (traitement on-device, aucun service payant imposé).

## 3. Interdits

1. **Ne jamais supprimer, réinitialiser ou recréer la base SwiftData utilisateur** (pas de suppression du store, pas de `deleteAllData`, pas de changement de modèle sans `SchemaMigrationPlan` testé). Idem pour `Documents/pokevault_photo_gallery.json` et les photos.
2. **Ne jamais casser les contrats existants** sans migration coordonnée dans la même PR :
   - Swift ↔ Python : `Services/.../DevinBridgeModels.swift` ↔ `devin-bridge/app/models.py` (`SessionCategory` : `cards_fr`, `cards_jp`, `sealed_fr`, `sealed_jp`, `grading`).
   - Routage Devin : IDs de sessions identiques entre `DevinCardExpertService.swift` et `devin-bridge/app/search/session_router.py` ; clés `pv.devin.unifiedBotEnabled.v1` / `pv.devin.unifiedBotID.v1`.
   - JS : API `window.__kardsVinted` et `kards_overlay.js` identique dans `PokeVaultUltra/Resources/SharedWebScripts/`, `KardsSafariExtension/Resources/` et `Tools/ChromeExtension/`.
   - Web : `docs/tiktok-callback.html` (redirection OAuth vers `pokevault://`) et `docs/tiktok*.txt` (vérification de domaine) conservés tels quels.
   - Tout contrat modifié doit être listé dans la description de PR (section « Contrats changés »).
3. **Pas de dépendance obsolète ou abandonnée** ; respecter les bornes de `requirements.txt` ; aucune dépendance Swift tierce sans accord explicite.
4. **Aucune automatisation du clic final « Publier »** sur Vinted/Cardmarket, aucune lecture ni exfiltration de cookies, tokens ou sessions marketplace.
5. **Aucun secret commité** (clés API Devin, TikTok, YouTube, APNs) ; utiliser variables d'environnement / Keychain.
6. **Aucune affirmation non prouvée** : pas de « build vert » sans log Codemagic/GitHub, pas de « testé sur iPhone » sans test sur appareil réel.
7. Ne pas pousser en force sur `main`, ne pas réécrire l'historique.

## 4. Définition de « terminé »

Une tâche n'est terminée que si **tous** les points suivants sont vrais et prouvés par une sortie de commande ou un log :

1. **Build sans erreur** : build Release iOS (`xcodegen generate` puis `xcodebuild ... -sdk iphoneos CODE_SIGNING_ALLOWED=NO build`) vert sur Codemagic ou `build-ios.yml`, 0 ligne `error:`.
2. **Linter au vert** :
   - Swift : audit statique `python3 tools/audit_swift_and_a11y.py` (à créer en premier si absent, spec dans le prompt maître Partie 13.1) sans erreur sur les fichiers modifiés : pas de police figée, pas de couleur en dur, pas de KR actif, pas d'onglet `MainTab` inexistant.
   - JS : `node --check` sur chaque fichier `.js` modifié + fichiers `kards_overlay.js` identiques (`diff -q`).
   - Python : `python -m compileall -q devin-bridge/app` sans erreur.
3. **Tests passants** :
   - `cd devin-bridge && PYTHONPATH=. pytest -q` → 100 % vert.
   - `PokeVaultUltraTests` verts dans le build CI (dont tests de migration SwiftData pour tout changement de modèle).
4. Version incrémentée dans `project.yml` pour toute release (`MARKETING_VERSION` + `CURRENT_PROJECT_VERSION`).
5. Accessibilité : chaque bouton ajouté/modifié a un `accessibilityLabel` FR, une cible ≥ 44×44 pt, et respecte Reduce Motion / Reduce Transparency.
6. Les limites non vérifiables (appareil physique, rendu Vinted réel) sont explicitement signalées dans le compte rendu.
