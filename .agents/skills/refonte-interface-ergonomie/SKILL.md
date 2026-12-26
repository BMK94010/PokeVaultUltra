---
name: refonte-interface-ergonomie
description: Méthode pour refondre l'interface et l'ergonomie de KARDS (PokeVaultUltra) écran par écran — ordre de passage, grille d'audit ergonomique, règles visuelles Prisme, pièges connus et définition de « écran terminé ». À lire avant toute retouche d'UI, de navigation ou de mise en page.
---

# Refonte interface & ergonomie — un écran à la fois

Lis d'abord `.agents/skills/refonte-app/SKILL.md` : ses règles (stack, interdits, définition de « terminé ») priment sur ce fichier.

## 1. Principe

- **Un écran par passe** : audit → correction → vérification → un commit ciblé (`UI <Écran> : …`), puis l'écran suivant. Ne jamais refondre plusieurs écrans dans le même commit.
- **Écran de référence** : les vues Nexus (`Features/Nexus/` : Portefeuille, Classeur, Fil, Ordres) ont 0 dette visuelle. Tout écran refondu doit leur ressembler (structure `KardsScreen`, composants `Kards*`).
- **On ne retire aucune fonctionnalité** et on ne touche ni aux modèles SwiftData ni aux données sans accord du propriétaire. Une refonte change la présentation et le parcours, pas le métier.
- Si la refonte change fortement le parcours d'un écran (déplacement d'onglet, suppression d'un bouton visible), propose d'abord le plan au propriétaire en 5 lignes maximum.

## 2. Ordre de passage (du plus utilisé au moins utilisé)

| # | Écran | Fichiers principaux |
|---|---|---|
| 1 | Ordres > Ventes & colis | `Business/SalesHubView`, `ParcelsListView`, `ReceiptsBookView`, `ReListingAndPickListView`, `PurchasesListView`, `SuppliesListView`, `ClientsListView` |
| 2 | Caméra / scanner + confirmation | `Scanner/ScannerHubView*`, `ScanConfirmationSheet`, `DevinQueueCard` |
| 3 | Stock complet et fiche objet | `Stocks/StocksContainerView*`, `ItemDetailView`, `EditItemSheet`, `QuickSaleSheet`, `StockFilterSheet` |
| 4 | Ordres > Annonces (Vinted) | `Vinted/VintedHubView*`, `VintedListingGeneratorSheet`, `KardsSuiteViews*` |
| 5 | Ordres > Fiscalité | `V21/FiscalDashboardView`, `FiscalSettingsCard`, `Business/URSSAFAndInvoiceView` |
| 6 | Studio | `Tools/SocialStudioHubView*`, `LiveVideoRecorderAndOBSView*`, `InteractiveVideoEditorView*` |
| 7 | Réglages et outils | `Settings/MoreHubView`, `SettingsView`, `DevinConnectionView`, `KardsCalendarView` |
| 8 | Étiquettes et impression | `Tools/ThermalLabelCropperView`, `BluetoothPrinterView`, `BluetoothPrinterSections`, `LabelPrinterView` |
| 9 | Outils secondaires | le reste de `Tools/`, `V21/`, `Catalog/`, `Dashboard/QGDashboardView`, `GlobalSearchView` |
| 10 | Portefeuille, Classeur, Fil, fiche carte | `Nexus/*` (déjà refondus : retouches seulement) |
| 11 | Accueil, connexion et onboarding | `Auth/AuthGateView`, `PokePokaSyncSheet`, onboarding |

Dette visuelle mesurée (polices figées, `kardsFont(10…)`, couleurs en dur, `cornerRadius`) : Tools 101, Scanner 44, Stocks 37, Vinted 16, Dashboard 12, Business 9, Settings 2, Auth 2. Chaque écran refondu doit faire baisser ces chiffres pour ses fichiers.

## 3. Audit d'un écran (avant de toucher au code)

1. Lance l'app dans le simulateur en mode 100 % local, sur un petit iPhone (taille SE / mini) **et** un grand (Pro Max), sous iOS 26 et le runtime le plus récent.
2. Fais une capture « avant » de chaque état : vide, rempli, chargement, erreur, et texte Dynamic Type XL.
3. Remplis la grille ci-dessous ; chaque « non » devient une correction.

| Critère | Attendu |
|---|---|
| Tâche principale | réalisable en 2 gestes maximum depuis l'onglet |
| Action principale | une seule par écran, visible, dans la zone du pouce (bas de l'écran ou barre d'action) |
| Défilement | tout le contenu défile jusqu'en bas ; un en-tête fixe ne prend jamais plus de 35 % de la hauteur d'un petit iPhone |
| Barre du bas | rien n'est caché dessous (`KardsMetrics.dockClearance`) |
| Textes | aucun texte coupé ni « … » sur un libellé important ; libellés courts plutôt que réduits |
| Cibles tactiles | ≥ 44 × 44 pt, espacées |
| Filtres | filtre actif visible, bouton « Tout afficher » quand un filtre masque des éléments ; l'espace Tout / Pro / Perso est visible partout où il filtre |
| États | état vide avec action, chargement, erreur en français clair |
| Actions destructives | confirmation, puis annulation possible quand c'est faisable |
| Montants | masquables (mode confidentialité), format `formattedEUR()` |
| Accessibilité | `accessibilityLabel` FR sur chaque bouton icône, ordre VoiceOver logique, Reduce Motion et Reduce Transparency respectés |
| Langue | FR, tutoiement, ton direct ; JP seulement pour les données de cartes ; aucune trace de KR |

## 4. Règles visuelles Prisme

- **Structure** : `KardsScreen` (titre, contenu défilant, barre d'action optionnelle) ; sections avec `KardsSection` ; listes avec `KardsRow` / `.kardsListStyle()`.
- **Composants à réutiliser avant d'en créer** : `KardsButton`, `KardsIconButton`, `KardsChip`, `KardsSegmented`, `KardsSearchField`, `KardsField`, `KardsToggleRow`, `KardsStepper`, `KardsStatTile`, `KardsHeroNumber`, `KardsDelta`, `KardsPill`, `KardsEmptyState`, `KardsSkeleton`, `KardsProgress`, `KardsWorkspaceSwitch`, `KardsUndoToastPill`, `KardsActionBar`, `.kardsCard()`.
- **Couleurs** : uniquement `KardsTokens` / `KardsPalette`. **Typo** : `.kardsText(.display / .title / .callout / .caption / .micro …)` ou `KardsFont`, jamais `.font(.system(size:))` ni `kardsFont(10…)` dans le code neuf. **Espacements** : `KardsMetrics.s1…s6`. **Rayons** : tokens `KardsMetrics.r*`, jamais `.cornerRadius(`.
- **Mouvement** : `KardsMotion` (respecte Reduce Motion) ; retour haptique via `Haptics` sur les actions importantes uniquement.
- Les fichiers modifiés en profondeur sont découpés **par sens** (`Vue+Section.swift`), jamais en `+PartN` ; 350 lignes maximum pour tout nouveau fichier.

## 5. Pièges déjà rencontrés dans ce code

- Un `safeAreaInset` vide sur un `ScrollView` réduit sa hauteur à 0 sous iOS 27 : écran vide. N'ajoute une barre d'action que si elle existe vraiment (`KardsScreen` le gère).
- Un hub embarqué dans un autre écran (`SalesHubView` dans Ordres) avec un `VStack` non défilant et un en-tête chargé bloque le défilement sur petit iPhone. Un seul `ScrollView` vertical par écran, et pas de `NavigationStack` imbriqué dans un écran déjà dans une pile.
- `.clipped()` ne rend rien défilable : il coupe.
- Un filtre global (Tout / Pro / Perso) invisible sur l'écran qu'il filtre donne l'impression que des données ont été supprimées.
- Les titres longs (« Portefeuille ») passent sur deux lignes : `lineLimit(1)` + `minimumScaleFactor(0.7)` ou un libellé plus court.
- Le simulateur en anglais affiche les dates relatives en anglais : vérifie aussi avec la langue du simulateur en français.

## 6. Vérification et livraison d'un écran

1. `xcodegen generate`, build simulateur, `PokeVaultUltraTests` verts, `python3 tools/audit_swift_and_a11y.py` à 0 erreur et dette en baisse sur les fichiers touchés.
2. Captures « après » dans les mêmes états et sur les mêmes appareils que l'audit.
3. Un commit ciblé par écran ; `git pull --rebase origin main` avant chaque push, jamais de force-push.
4. Compte rendu au propriétaire, en français et court : l'écran traité, 3 à 5 changements visibles, les captures avant/après, ce qui n'a pas pu être vérifié (vrai iPhone, caméra, Bluetooth), et l'écran suivant de la liste.

## 7. Un écran est terminé quand

- toutes les lignes de la grille du §3 sont à « oui » ;
- il n'utilise que des tokens et composants `Kards*` ;
- il défile entièrement sur petit et grand iPhone, sans rien sous la barre du bas ;
- build, tests et audit sont verts, et les captures avant/après sont jointes ;
- aucune donnée ni fonctionnalité n'a disparu.
