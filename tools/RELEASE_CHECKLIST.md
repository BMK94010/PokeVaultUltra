# Checklist de release KARDS

À cocher avant chaque nouvelle version (`MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` dans `project.yml`).

## Avant le build
- [ ] `python3 tools/audit_swift_and_a11y.py` → 0 erreur
- [ ] `python3 tools/sync_extensions.py --check` → copies `kards_overlay.js` identiques
- [ ] `cd devin-bridge && PYTHONPATH=. pytest -q` → 100 % vert (dont IDs de sessions Swift = Python)
- [ ] Version incrémentée dans `project.yml`

## Build
- [ ] Workflow « Build iOS IPA » vert sur `main` (tests Swift + build Release) — garder le lien du run
- [ ] IPA téléchargée depuis l'artefact `PokeVaultUltra-iOS-IPA`

## Sauvegarde
- [ ] Export de sauvegarde fait depuis l'app (Réglages → Sauvegarde) avant d'installer la nouvelle IPA
- [ ] Copie de la sauvegarde hors de l'iPhone (Fichiers / iCloud Drive)

## Test sur iPhone réel
- [ ] L'app s'ouvre et la collection est intacte (nombre de cartes identique)
- [ ] Scan d'une carte FR et d'une carte JP → ajout auto au stock
- [ ] Bouton « File Devin » : 2 photos → 2 cartes ajoutées dans l'ordre
- [ ] Bouton « Retirer » retire la dernière carte
- [ ] Vinted : photos injectées, clic « Publier » fait à la main

## Notes de version
- [ ] Nouveautés, corrections, limites connues (ce qui n'a pas été testé)
