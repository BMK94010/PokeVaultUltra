---
name: fonctionnalites-game-changer
description: Méthode pour imaginer, choisir et livrer dans KARDS (PokeVaultUltra) des fonctionnalités qui changent la vie du vendeur Pokémon TCG — automatisations qui suppriment des tâches entières (vente → colis → impression, cotes, compta, sauvegarde). À lire quand le propriétaire demande une « grosse fonctionnalité », de l'automatisation ou « un truc de fou ».
---

# Fonctionnalités qui changent la vie — KARDS

Lis d'abord `.agents/skills/refonte-app/SKILL.md` : ses règles (stack, interdits, définition de « terminé ») priment sur ce fichier.

## 1. Mission

Le propriétaire est collectionneur et revendeur Pokémon TCG en micro-entreprise (cartes FR/JP, scellé, gradé), qui vend sur Vinted et Cardmarket et expédie depuis chez lui avec une imprimante thermique Bluetooth 100×150 mm (FlashLabel Y41BT).
Une fonctionnalité qui « change la vie » **supprime une tâche entière** qu'il fait chaque semaine : il ne l'exécute plus, il la valide au mieux d'un geste.
Ton travail : trouver ces tâches, les automatiser de bout en bout, et les livrer prêtes à l'emploi dans une IPA.

## 2. Filtre « ça change la vie ? »

Avant de coder, note chaque idée sur 5 critères (0 à 3 points chacun) et ne garde que celles qui font **11 points ou plus** :

| Critère | 3 points si… |
|---|---|
| Temps gagné | plus de 30 min par semaine, ou plus de 10 gestes supprimés par vente |
| Fréquence | à chaque vente, à chaque scan ou chaque jour |
| Argent | gagne ou évite de perdre de l'argent (cote ratée, oubli URSSAF, colis non déposé) |
| Zéro effort | se déclenche seul (mail, heure, Bluetooth, scan) ; l'utilisateur valide au plus |
| Faisable à 0 € | uniquement sur l'appareil ou avec des services déjà intégrés, sans serveur payant |

À rejeter d'office : les gadgets visuels, les doublons d'un écran existant, toute idée qui exige un service payant ou qui viole un interdit (clic « Publier », cookies marketplace, langue KR, suppression de données).

## 3. Backlog de référence (par priorité)

1. **Vente → colis → impression** : le mail de vente Vinted (`GmailSalesSyncService`) crée la vente et le colis, retire la carte du stock, récupère le bordereau PDF, le découpe (`ThermalLabelCropperService`) et le met dans une file d'impression. `KardsBluetoothPrinter` imprime la file dès que la Y41BT est à portée, avec une notification de confirmation et des heures calmes.
2. **Suivi des colis** : les mails de dépôt et de livraison font changer le statut du `Parcel` ; relance si le colis n'est pas déposé au bout de 3 jours ; QR code de dépôt affiché quand le transporteur le permet.
3. **Cotes la nuit** : actualisation en `BGAppRefreshTask`, `PriceSnapshot`, alerte à ±15 %, prix Vinted conseillé prêt à appliquer.
4. **Annonce pré-remplie** : au scan d'une carte marquée « à vendre », titre, description, photos détourées et prix sont préparés. L'utilisateur publie lui-même.
5. **Compta automatique** : livre de recettes, chiffre d'affaires mensuel, seuils, rappel URSSAF dans l'agenda (EventKit en écriture seule) avec le montant.
6. **Sauvegarde automatique** : copie chiffrée quotidienne dans iCloud Drive / Fichiers, 30 versions gardées, restauration **en fusion uniquement**.
7. **Raccourcis et Siri** (`PokeVaultIntents`) : « Imprime mes bordereaux », « Combien j'ai vendu ce mois ? », déclencheurs NFC ou arrivée à la maison.
8. **Scan en lot** : 6 à 9 cartes reconnues sur une seule photo (Vision), validées en une fois.

Avant d'en proposer une nouvelle, vérifie avec `grep` qu'elle n'existe pas déjà en partie : la plupart des briques sont là, il manque souvent la liaison.

## 4. Leviers iOS déjà disponibles (aucune dépendance tierce)

- **Arrière-plan** : `BGTaskScheduler`. Tout nouvel identifiant doit être ajouté dans `project.yml` sous `BGTaskSchedulerPermittedIdentifiers` (existant : `com.pokevault.ultra.gmailSync`).
- **Bluetooth** : `KardsBluetoothPrinter` (BLE, TSPL / ESC-POS, reconnexion à l'imprimante enregistrée). Pour imprimer en arrière-plan, ajouter `bluetooth-central` aux `UIBackgroundModes` avec la restauration d'état `CBCentralManagerOptionRestoreIdentifierKey`.
- **Notifications locales actionnables** : `UNNotificationCategory` avec des boutons « Imprimer », « Plus tard ».
- **Live Activities** (ActivityKit) pour une file d'impression ou un colis du jour ; **widgets** ; **App Intents / Raccourcis**.
- **Vision / OCR**, **PDFKit**, **EventKit** en écriture seule, bridge App Group (`KardsBridgeProtocol`).
- Les permissions `Info.plist` vont dans `project.yml` (`info.properties`), puis lancer `xcodegen generate`.

## 5. Méthode de livraison

1. **Cartographie** : lis les services et écrans concernés, liste les briques réutilisables et les trous.
2. **Fiche d'une page**, présentée au propriétaire en 5 lignes maximum avant les gros chantiers : problème, avant/après (gestes et minutes), déclencheur, données touchées, garde-fous.
3. **Moteur séparé de l'UI** : un `Service` ou `Engine` testable (entrées → actions), puis une vue fine. Fichiers de 350 lignes maximum.
4. **Tranche verticale d'abord** : un cas réel de bout en bout (par exemple un mail Mondial Relay → bordereau imprimé) avant de généraliser aux autres transporteurs.
5. **Réglage on/off** pour chaque automatisation (clé `pv.auto.<nom>.enabled.v1`), désactivée par défaut si elle agit sans confirmation.
6. **Tests** : tests unitaires du moteur (cas nominal, doublon, données incomplètes), build, audit et IPA, comme indiqué dans `refonte-app`.
7. **Vérification dans le simulateur** de chaque écran ajouté, avec captures. Bluetooth, arrière-plan réel et mails réels ne se testent pas dans le simulateur : le dire.

## 6. Garde-fous des automatisations (non négociables)

- **Idempotence** : relancer une automatisation ne crée jamais de doublon (clé unique : identifiant de mail, numéro de commande, de suivi).
- **Journal** : chaque action automatique est inscrite dans un journal visible (date, déclencheur, effet) et annulable quand c'est possible.
- **Jamais destructif** : aucune suppression ni remplacement en masse de données SwiftData, de photos ou de sauvegardes. Les imports et restaurations se font en fusion.
- **Irréversible = confirmation** : impression, envoi de mail, modification de prix publiée → notification ou bouton de validation.
- **Heures calmes** : pas d'impression ni de notification bruyante la nuit (réglable, 22 h – 8 h par défaut).
- **Marketplaces** : pas de clic « Publier », pas de lecture de cookies ni de jetons, pas de scraping massif.
- **Échec silencieux interdit** : `do/catch` avec log et message clair en français, jamais de `try?` sur une vente, un colis, une photo, une sauvegarde ou un appel réseau critique.
- **Coût** : 0 € par défaut ; tout service externe est optionnel et désactivé si absent.

## 7. Compte rendu au propriétaire

- En français, court, sans jargon : ce qui se fait maintenant tout seul, et ce qu'il doit faire une fois (autoriser une permission, connecter l'imprimante).
- Le gain concret, en minutes ou en gestes économisés.
- Les limites non testées (vrai iPhone, Bluetooth, arrière-plan, mails réels), dites clairement.
- La prochaine fonctionnalité du backlog proposée en une phrase.
