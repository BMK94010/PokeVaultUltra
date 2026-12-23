---
name: refonte-v2
description: Règles strictes pour la refonte intégrale v2 de KARDS (PokeVaultUltra) sur la branche refonte-v2 — zéro régression, UI/UX flagship, architecture modulaire ≤ 250 lignes, boucle de qualité obligatoire et coût strict de 0 €.
---

# Refonte Intégrale v2 — KARDS (`PokeVaultUltra`)

Ce skill s'applique à **toute** modification effectuée sur la branche `refonte-v2`. Aucune règle ne peut être contournée sans validation explicite de l'utilisateur.

---

## 0. Contrainte économique absolue : 0 €

- **Coût total d'exécution et d'exploitation = 0 €** (hors temps de dev).
- **Interdit** : certificat Apple Developer payant, serveur/VPS/cloud payant, base de données hébergée payante, API payante (pas de Gemini payant, pas de services SaaS payants), minutes CI payantes.
- **Autorisé uniquement** : frameworks Apple natifs (SwiftUI, SwiftData, Vision, AVFoundation, Speech, PDFKit, LocalAuthentication, SafariServices), build IPA non signé (`CODE_SIGNING_ALLOWED=NO`, sideloading SideStore / AltStore / Codemagic free tier), catalogues offline SQLite/JSON, `devin-bridge` local gratuit, sessions Devin dédiées.

---

## 1. Zéro régression (100 % préservé)

- **100 % des fonctionnalités métier existantes** doivent être conservées (Auth/Face ID, QG Dashboard, Stocks & Classeurs, Scanner cartes/scellés/étiquettes + MiniDeck ValidationQueue, Ventes & Micro-Entreprise URSSAF, Colis & Bordereaux thermiques PDF, Suite Vinted & Bridge Safari/Chrome, Studio Social 9:16 & Éditeur vidéo, Catalogue offline FR+JP, Backup/Restore, QuickCommand & Portail Universel, Workspace `perso` / `pro` / `all`).
- **Base de données SwiftData intouchée de façon destructive** :
  - Préserver les 10 `@Model` : `StockItem`, `Binder`, `SaleRecord`, `PurchaseRecord`, `Parcel`, `SupplyItem`, `ClientContact`, `WishlistItem`, `OpeningSession`, `PriceSnapshot`.
  - Toute évolution de modèle doit être rétrocompatible (propriétés optionnelles ou valeurs par défaut, jamais de suppression/renommage destructif).
  - Préserver les clés `UserDefaults` (`pv.*`, `kards.*`) et le format de backup JSON existant.
- **Contrats d'API, routes et intégrations préservés** :
  - Deep links `pokevault://` (`scanner`, `vinted`, `bridge`, `item/{uuid}`), callback OAuth, import PDF (`com.adobe.pdf`), Quick Actions (`com.pokevault.shortcut.*`).
  - App Group `group.com.pokevault.ultra`, dossier `KardsBridge/`, fichiers `kards_bridge_outgoing.json` & `kards_bridge_incoming.json`, actions `fetchOutgoing` / `incomingEvent`.
  - Endpoints `devin-bridge` : `GET /health`, `GET /ping`, `POST /devices/register`, `WS /stream`, `GET /events`, `POST /search/turbo`, `POST /queue`, `POST /queue/requeue`, `POST /push/card`, `POST /webhooks/devin-result` + format d'erreur `{"error": {"code": "...", "message": "..."}}`.
  - Périmètre cartes : **FR + JP uniquement** (aucune réintroduction du KR ni de Gemini).

---

## 2. UI/UX niveau produit flagship

- **Design ultra-moderne et cohérent** : s'appuyer exclusivement sur un Design System unifié (`Core/DesignSystem/` : `KardsTokens`, `KardsSurfaceTheme`, composants atomiques partagés). Zéro couleur/police/espacement codé en dur hors tokens.
- **Responsive (mobile-first)** : optimisé en priorité pour **iPhone 18 Pro** (ergonomie pouce, mode gaucher supporté, Safe Area / Dynamic Island), avec adaptation propre iPad / tailles d'écran compactes.
- **Dark & Light mode propres** : chaque surface, bordure, ombre, badge et contraste doit être lisible et soigné dans les deux modes (`dark`, `light`, `system`).
- **Skeletons sur tous les chargements** : remplacer les spinners bruts ou écrans blancs par des composants `KardsSkeleton` (shimmer discret, respectant `accessibilityReduceMotion`).
- **États vides & erreurs propres** :
  - Un seul composant `KardsEmptyState` unifié avec icône, titre, sous-titre et CTA clair.
  - Gestion des erreurs non bloquante via **toasts** (`KardsToast` avec action `Annuler` / `Réessayer`) + **fallbacks** propres sur chaque vue/donnée dégradée.
- **Micro-interactions fluides** : transitions `spring` calibrées, retours haptiques cohérents (`Haptics`), états pressés/sélectionnés explicites.
- **Accessibilité** : contrastes conformes WCAG AA, support `Dynamic Type`, labels/hints VoiceOver sur les contrôles icônes, navigation clavier/focus propre (iPad & pages web/extensions).

---

## 3. Architecture propre et modulaire

- **Découpage par domaine métier (`Features/`)** : chaque feature possède sa vue racine, ses sous-vues, son ViewModel/Store `@Observable @MainActor`, et ses composants locaux si non partagés.
- **Composants réutilisables** : tout composant partagé entre ≥ 2 features vit dans `Core/DesignSystem/Components/`.
- **Typage strict (zéro `Any`)** :
  - Interdit d'introduire `Any`, `[String: Any]`, `try!`, ou des force-unwraps (`!`) sur données utilisateur/réseau/fichiers (seule frontière tolérée : bridge `NSExtensionContext` Apple isolé dans un adaptateur typé).
  - Migrer les `ObservableObject` legacy vers `@Observable` + `@MainActor`.
  - Tous les DTOs réseau/bridge doivent être `struct` immuables `Codable` et `Sendable`.
- **Validation stricte des entrées** :
  - **Swift** : validateurs dédiés sur tous les formulaires, montants, prix, URLs, payloads JSON et imports PDF/CSV avant persistance ou appel réseau.
  - **Python (`devin-bridge`)** : validation stricte via schémas `Pydantic v2` (`model_validate`) et annotations de types complètes (`from __future__ import annotations`).
  - **JS (`KardsSafariExtension` / `Tools/ChromeExtension`)** : validation explicite des schémas de messages avant traitement DOM/storage.
- **Limite stricte de taille : ≤ 250 lignes par fichier** :
  - **Aucun fichier fourre-tout > 250 lignes** sur tout nouveau fichier ou fichier refondu.
  - Découper par responsabilité métier claire (pas de fichiers artificiels `+Part1/+Part2/+Part3`).
- **Source de vérité projet** : ne jamais éditer `PokeVaultUltra.xcodeproj` à la main ; passer par `project.yml` + `xcodegen generate`.

---

## 4. Boucle de qualité obligatoire

Avant de cocher la moindre case dans `REFONTE_PLAN.md` ou de valider un lot :

1. **Génération projet** (si ajout/suppression/renommage de fichiers) :
   ```bash
   xcodegen generate
   ```
2. **Lint & Typecheck** :
   - Vérifier 0 erreur de typage Swift (warnings traités), 0 `Any` ajouté, 0 fichier touché > 250 lignes.
   - Si linter configuré (`swiftlint` / `ruff`), exécuter et passer à 0 erreur.
3. **Build complet sans erreur** :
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
4. **Tests passants** :
   - iOS :
     ```bash
     SIM_ID=$(xcrun simctl list devices available iPhone | grep -m1 -oE '[0-9A-F-]{36}')
     xcodebuild test \
       -project PokeVaultUltra.xcodeproj \
       -scheme PokeVaultUltra \
       -destination "platform=iOS Simulator,id=$SIM_ID" \
       -derivedDataPath build-sim \
       CODE_SIGNING_ALLOWED=NO
     ```
   - Backend `devin-bridge` :
     ```bash
     cd devin-bridge && .venv/bin/python -m pytest -q tests/
     ```
5. **Vérification runtime & visuelle** :
   - Vérifier chaque écran refondu sur **iOS Simulator** (dark + light mode, états vide/chargement/erreur, 0 crash, 0 log d'erreur critique).
   - Vérifier toute page/script web (`KardsSafariExtension`, `Tools/ChromeExtension`, `docs/`) dans le **navigateur** avec **0 erreur console**.
