# KARDS Devin-iPhone-Bridge

Backend FastAPI + Redis basse latence reliant les sessions IA Devin de **KARDS** à l'app iOS via WebSocket temps réel (`CARD_READY`), rattrapage `SYNC_MISSED`, Cache L2 (OCR + pHash Hamming <= 4), Orchestrateur parallèle First-Valid-Wins et Push Notifications APNs.

## 1. Générer / renouveler la clé API

```bash
cp .env.example .env
python3 -c "import secrets; print('BRIDGE_API_KEY=pk_live_' + secrets.token_hex(32))"
```

Copie la clé générée dans `.env` (`BRIDGE_API_KEY=...`) puis colle la même clé dans l'app iOS : **Réglages → Connexion Devin**.

Pour activer la signature **HMAC-SHA256** (optionnelle), génère un secret supplémentaire :

```bash
python3 -c "import secrets; print('BRIDGE_HMAC_SECRET=' + secrets.token_hex(32))"
```

## 2. Lancer avec Docker Compose (API + Redis)

```bash
docker compose up -d --build
curl http://localhost:8080/health
```

## 3. Tester un push temps réel vers le Mini-Deck

```bash
# Sans clé -> 401 Unauthorized
curl -i -X POST http://localhost:8080/v1/push/card -H "Content-Type: application/json" -d '{}'

# Avec clé -> pousse CARD_READY dans le WebSocket /v1/stream (ou APNs si app fermée)
curl -X POST http://localhost:8080/v1/push/card \
  -H "X-API-Key: $BRIDGE_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "job_id": "krd_demo_1",
    "session_category": "cards_jp",
    "confidence": 0.98,
    "card": {
      "id": "M1L-092",
      "name": "Méga-Lucario ex (JP)",
      "set_name": "Mega Brave (JP)",
      "number": "092/063",
      "rarity": "Mega Hyper Rare",
      "language": "JP",
      "market_prices": { "cardmarket_trend_eur": 225.0 }
    }
  }'
```

## 4. Configurer Apple Push Notifications (APNs `.p8`)

1. Crée une clé APNs `.p8` dans Apple Developer → Keys.
2. Monte le fichier `.p8` dans le conteneur et renseigne dans `.env` :
   - `APNS_KEY_PATH=/app/AuthKey_XXXX.p8`
   - `APNS_KEY_ID=XXXX`
   - `APNS_TEAM_ID=YYYY`
   - `APNS_BUNDLE_ID=com.pokevault.ultra`
   - `APNS_USE_SANDBOX=false`

## 5. Tests & Benchmark 50 cartes

```bash
python3 -m pytest -v tests/
```
